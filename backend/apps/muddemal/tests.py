from decimal import Decimal
from datetime import date, datetime, timedelta
from django.test import TestCase
from django.urls import reverse
from django.utils import timezone
from rest_framework.test import APIClient
from rest_framework import status

from apps.cases.models import CaseRecord
from apps.crimetab.case_access import scope_by_station
from apps.crimetab.models import CaseExtraFieldValue, FieldTemplate, FieldTemplateField, SeizureRecords
from apps.muddemal.models import (
    MuddemalRegister,
    MuddemalPropertyCategory,
    MuddemalFieldDefinition,
    MuddemalProperty,
    MuddemalPropertyMovement,
    MuddemalFSLRecord,
    MuddemalDisposal,
    MuddemalAuditLog,
    MuddemalConfig,
)
from apps.muddemal.services.id_generator import (
    generate_unique_register_number,
    generate_unique_property_uid,
)
from apps.muddemal.services.valuation_service import (
    compute_item_value,
    calculate_register_valuations,
)
from apps.muddemal.services.cross_module_service import (
    discover_case_source_properties,
    link_source_property_to_muddemal,
)
from apps.muddemal.services.fsl_alert_service import get_fsl_alerts
from apps.muddemal.services.stolen_recovered_service import get_statement_unit, get_stolen_recovered_statement
from apps.muddemal.services.dashboard_service import (
    get_stolen_property_dashboard,
    get_seized_property_dashboard,
    get_pending_muddemal_dashboard,
    get_month_year_reports,
)
from apps.stations.models import PoliceStation
from apps.users.models import OfficerProfile


class MuddemalBackendTests(TestCase):
    @classmethod
    def setUpClass(cls):
        from django.db import connection
        if connection.connection and hasattr(connection.connection, 'closed') and connection.connection.closed:
            connection.connect()
        from apps.core.tenancy import _get_schema_stack, set_tenant_schema
        stack = _get_schema_stack()
        if not stack or stack[-1] != 'maharashtra':
            stack.append('maharashtra')
        set_tenant_schema('maharashtra')
        super().setUpClass()

    @classmethod
    def tearDownClass(cls):
        try:
            from apps.core.tenancy import set_tenant_schema, _get_schema_stack
            _get_schema_stack().clear()
            set_tenant_schema('public')
        except Exception:
            pass
        super().tearDownClass()

    def _pre_setup(self):
        from django.db import connection
        if connection.connection and hasattr(connection.connection, 'closed') and connection.connection.closed:
            connection.connect()
        from apps.core.tenancy import _get_schema_stack, set_tenant_schema
        stack = _get_schema_stack()
        if not stack or stack[-1] != 'maharashtra':
            stack.append('maharashtra')
        set_tenant_schema('maharashtra')
        super()._pre_setup()

    def setUp(self):
        # Settings are cached in memory, and a test's rollback does not clear
        # them: start each test with none cached
        from apps.muddemal.services.settings_service import clear_cache
        clear_cache()
        self.addCleanup(clear_cache)
        from django.db import connection
        if connection.connection and hasattr(connection.connection, 'closed') and connection.connection.closed:
            connection.connect()
        from apps.core.tenancy import _get_schema_stack, set_tenant_schema
        stack = _get_schema_stack()
        if not stack or stack[-1] != 'maharashtra':
            stack.append('maharashtra')
        set_tenant_schema('maharashtra')

        self.client = APIClient()
        self.client.credentials(HTTP_X_TENANT_SCHEMA='maharashtra', HTTP_X_STATE_CODE='MH')
        # Muddemal needs a login; a state admin sees every station
        self.admin = OfficerProfile(uid='mud-state-admin', role_id='state_admin', name='Mud Admin')
        self.client.force_authenticate(user=self.admin)

        # Ensure seed data exists FIRST so category foreign keys are present
        self.ensure_seed_data()

        # Create a sample CaseRecord
        self.case = CaseRecord.objects.create(
            id='test-cr-case-125',
            module_key='crime',
            title='Theft of Car and Gold',
            case_number='CR-125/2026',
            complainant='Suresh Patil',
            accused='Ramesh Shinde',
            station_name='Khadak Police Station',
            assigned_officer='PI Jadhav',
            assigned_officer_uid='io-jadhav-01',
            created_by='mud-state-admin',  # the test admin owns its properties
            extra_fields={
                'stolenProperties': [
                    {
                        'property': 'Gold Chain 24K',
                        'description': '24 karat gold chain weighing 20g',
                        'quantity': '1',
                        'estValue': '120000',
                        'from': 'Complainant Residence',
                        'recovered': 'no',
                    }
                ]
            }
        )

    def tearDown(self):
        try:
            from apps.core.tenancy import _get_schema_stack, set_tenant_schema
            stack = _get_schema_stack()
            if not stack or stack[-1] != 'maharashtra':
                stack.append('maharashtra')
            set_tenant_schema('maharashtra')
        except Exception:
            pass
        super().tearDown()

    def ensure_seed_data(self):
        # 1. Configs. connected_modules as the real database (and CI) has it,
        # so module lookups behave here as there
        MuddemalConfig.objects.get_or_create(
            config_key='connected_modules',
            defaults={'config_value': [
                {'code': code, 'display_name': name, 'is_active': True} for code, name in [
                    ('all', 'All PMS Modules'), ('crime', 'Crime (Form I to V)'), ('prohibition', 'Prohibition'),
                    ('gambling', 'Gambling'), ('ndps', 'NDPS (Narcotics)'), ('theft', 'Theft / Burglary'),
                    ('two_four_wheeler', 'Two / Four Wheeler'), ('weapons', 'Arms Act / Weapons'),
                    ('form_6', 'Form VI (Special Acts)'), ('manual', 'Direct Muddemal Entry')]]}
        )
        MuddemalConfig.objects.get_or_create(
            config_key='fsl_alert_thresholds',
            defaults={'config_value': {'threshold_1_days': 7, 'threshold_2_days': 15, 'threshold_3_days': 30}}
        )
        MuddemalConfig.objects.get_or_create(
            config_key='property_statuses',
            defaults={'config_value': [
                'Stolen – Not Recovered', 'Recovered', 'Partially Recovered', 'Seized', 'Sent to FSL',
                'FSL Report Pending', 'Produced Before Court', 'Released on Supurdnama', 'Returned to Owner',
                'Pending Disposal', 'Disposed', 'Destroyed']}
        )
        MuddemalConfig.objects.get_or_create(
            config_key='measurement_units',
            defaults={'config_value': ['Numbers', 'Bottles', 'Litres', 'Grams', 'Kg']}
        )

        # 2. Categories
        cats = [
            ('VEHICLE', 'Vehicle', 1),
            ('ALCOHOL', 'Alcohol / Prohibition Property', 2),
            ('WEAPON', 'Weapon / Dangerous Article', 3),
            ('GAMBLING', 'Gambling Property', 4),
            ('CASH', 'Cash / Currency', 5),
            ('GOLD_SILVER', 'Gold / Silver / Jewellery', 6),
            ('ELECTRONIC', 'Electronic / Digital Device', 7),
            ('BIOLOGICAL_SAMPLE', 'Biological Sample', 8),
            ('STOLEN_PROPERTY', 'Stolen Property', 9),
            ('RECOVERED_STOLEN_PROPERTY', 'Recovered Stolen Property', 10),
            ('SEIZED_PROPERTY', 'Seized Property', 11),
        ]
        for code, name, order in cats:
            c, _ = MuddemalPropertyCategory.objects.get_or_create(
                category_code=code,
                defaults={'category_name': name, 'display_order': order, 'is_active': True}
            )
            # Add a field definition for testing
            MuddemalFieldDefinition.objects.get_or_create(
                category=c,
                field_key='registration_number' if code == 'VEHICLE' else 'description',
                defaults={'display_label': 'Test Field', 'field_type': 'text', 'is_required': True}
            )

    def test_01_categories_and_fields_api(self):
        """Verify dynamic property categories and category field definitions are fetched from backend."""
        res = self.client.get('/api/muddemal/categories/')
        self.assertEqual(res.status_code, status.HTTP_200_OK)
        self.assertGreaterEqual(len(res.data), 11)

        # Check vehicle category fields
        res_fields = self.client.get('/api/muddemal/categories/VEHICLE/fields/')
        self.assertEqual(res_fields.status_code, status.HTTP_200_OK)
        self.assertTrue(res_fields.data['success'])
        self.assertEqual(res_fields.data['category_code'], 'VEHICLE')
        self.assertGreaterEqual(len(res_fields.data['fields']), 1)

    def test_02_config_tokens_api(self):
        """Verify all config tokens (thresholds, units, statuses) come dynamically from backend."""
        res = self.client.get('/api/muddemal/configs/')
        self.assertEqual(res.status_code, status.HTTP_200_OK)
        self.assertTrue(res.data['success'])
        configs = res.data['configs']
        self.assertIn('fsl_alert_thresholds', configs)
        self.assertEqual(configs['fsl_alert_thresholds']['threshold_1_days'], 7)

    def test_03_create_register_linked_to_cr(self):
        """Verify creation of Muddemal Register linked to a valid CR."""
        payload = {
            'cr_case_id': self.case.id,
            'station_name': self.case.station_name,
            'cr_number_snapshot': self.case.case_number,
            'remarks': 'Testing Register Creation',
        }
        res = self.client.post('/api/muddemal/registers/', payload, format='json')
        self.assertEqual(res.status_code, status.HTTP_201_CREATED)
        self.assertIn('muddemal_register_no', res.data)
        self.assertTrue(res.data['muddemal_register_no'].startswith('MUDD/'))
        self.assertEqual(res.data['station_name'], self.case.station_name)

    def test_04_multiple_properties_unique_uids_under_single_cr(self):
        """Verify adding multiple distinct properties under a single CR generates unique IDs."""
        reg = MuddemalRegister.objects.create(
            muddemal_register_no='MUDD/KHADAK/2026/0001',
            police_station_id='KHADAK',
            station_name='Khadak Police Station',
            cr_case=self.case,
            cr_number_snapshot='CR-125/2026',
        )

        veh_cat = MuddemalPropertyCategory.objects.get(category_code='VEHICLE')
        alc_cat = MuddemalPropertyCategory.objects.get(category_code='ALCOHOL')
        weap_cat = MuddemalPropertyCategory.objects.get(category_code='WEAPON')
        gold_cat = MuddemalPropertyCategory.objects.get(category_code='GOLD_SILVER')

        # Property 1: Vehicle (Single Car with manual valuation)
        p1_res = self.client.post('/api/muddemal/properties/', {
            'muddemal_record': reg.id,
            'category_code': 'VEHICLE',
            'description': 'Hyundai Creta MH12AB1234',
            'quantity': 1,
            'unit': 'Numbers',
            'unit_value': 0,
            'total_item_value': 850000.00,
            'seized_from': 'Ramesh Shinde',
            'extra_fields': {'registration_number': 'MH12AB1234', 'make': 'Hyundai'}
        }, format='json')
        self.assertEqual(p1_res.status_code, status.HTTP_201_CREATED)
        self.assertIn('CR-125/2026', p1_res.data['property_uid'])
        self.assertEqual(float(p1_res.data['total_item_value']), 850000.00)

        # Property 2: Alcohol (12 bottles x ₹200 = ₹2,400)
        p2_res = self.client.post('/api/muddemal/properties/', {
            'muddemal_record': reg.id,
            'category_code': 'ALCOHOL',
            'description': 'Desi Daaru Bottles',
            'quantity': 12,
            'unit': 'Bottles',
            'unit_value': 200.00,
            'total_item_value': 0, # Trigger backend auto-calculation
            'seized_from': 'Spot A',
        }, format='json')
        self.assertEqual(p2_res.status_code, status.HTTP_201_CREATED)
        self.assertIn('/P-02', p2_res.data['property_uid'])
        self.assertEqual(float(p2_res.data['total_item_value']), 2400.00)

        # Property 3: Weapon
        p3_res = self.client.post('/api/muddemal/properties/', {
            'muddemal_record': reg.id,
            'category_code': 'WEAPON',
            'description': 'Iron Knife 10 inches',
            'quantity': 1,
            'unit': 'Numbers',
            'unit_value': 500.00,
            'total_item_value': 500.00,
            'fsl_required': True,
        }, format='json')
        self.assertEqual(p3_res.status_code, status.HTTP_201_CREATED)
        self.assertIn('/P-03', p3_res.data['property_uid'])

        # Property 4: Gold Jewellery
        p4_res = self.client.post('/api/muddemal/properties/', {
            'muddemal_record': reg.id,
            'category_code': 'GOLD_SILVER',
            'description': 'Gold Ring 5g',
            'quantity': 1,
            'unit': 'Grams',
            'unit_value': 35000.00,
            'total_item_value': 35000.00,
        }, format='json')
        self.assertEqual(p4_res.status_code, status.HTTP_201_CREATED)
        self.assertIn('/P-04', p4_res.data['property_uid'])

        # Verify all 4 unique UIDs
        uids = [p1_res.data['property_uid'], p2_res.data['property_uid'], p3_res.data['property_uid'], p4_res.data['property_uid']]
        self.assertEqual(len(set(uids)), 4)

        # Verify Register Total
        reg_detail = self.client.get(f'/api/muddemal/registers/{reg.id}/')
        val = reg_detail.data['valuations']
        expected_total = 850000.00 + 2400.00 + 500.00 + 35000.00
        self.assertAlmostEqual(val['total_registered_value'], expected_total, places=2)

    def test_05_cross_module_discovery_and_idempotent_linking(self):
        """Verify cross-module discovery from SeizureRecords & Case JSON, and prevent duplicate links."""
        # Add a SeizureRecord in the DB
        SeizureRecords.objects.create(
            case=self.case,
            object_name='Country Pistol 7.65mm',
            description='Country-made pistol with one magazine',
            name='Kailash'
        )

        # Discover
        disc_res = self.client.get(f'/api/muddemal/cases/{self.case.id}/discoverable-properties/')
        self.assertEqual(disc_res.status_code, status.HTTP_200_OK)
        discovered = disc_res.data['discovered_properties']
        self.assertGreaterEqual(len(discovered), 2) # 1 from SeizureRecords, 1 from case stolenProperties

        # Link the pistol
        pistol_item = next(d for d in discovered if 'Pistol' in d['title'])
        link_res = self.client.post(f'/api/muddemal/cases/{self.case.id}/link-property/', {
            'source_module': pistol_item['source_module'],
            'source_record_id': pistol_item['source_record_id'],
            'description': pistol_item['description'],
            'category_code': 'WEAPON',
            'quantity': 1,
            'total_item_value': 25000,
        }, format='json')
        self.assertEqual(link_res.status_code, status.HTTP_201_CREATED)
        self.assertTrue(link_res.data['is_newly_linked'])

        # Try linking the EXACT same pistol again -> must be idempotent, no duplicate!
        link_res2 = self.client.post(f'/api/muddemal/cases/{self.case.id}/link-property/', {
            'source_module': pistol_item['source_module'],
            'source_record_id': pistol_item['source_record_id'],
            'description': pistol_item['description'],
            'category_code': 'WEAPON',
            'quantity': 1,
            'total_item_value': 25000,
        }, format='json')
        self.assertEqual(link_res2.status_code, status.HTTP_200_OK)
        self.assertFalse(link_res2.data['is_newly_linked'])
        self.assertEqual(link_res2.data['property']['property_uid'], link_res.data['property']['property_uid'])

        # Re-verify discovery shows it as already linked
        disc_res2 = self.client.get(f'/api/muddemal/cases/{self.case.id}/discoverable-properties/')
        pistol_check = next(d for d in disc_res2.data['discovered_properties'] if 'Pistol' in d['title'])
        self.assertTrue(pistol_check['is_already_linked'])
        self.assertEqual(pistol_check['linked_property_uid'], link_res.data['property']['property_uid'])

    def test_06_stolen_property_recovery_calculation(self):
        """Verify stolen vs recovered property calculations, partial recovery, and recovery percentage."""
        reg = MuddemalRegister.objects.create(
            muddemal_register_no='MUDD/KHADAK/2026/0002',
            police_station_id='KHADAK',
            station_name='Khadak Police Station',
            cr_case=self.case,
            cr_number_snapshot='CR-125/2026',
        )
        stolen_cat = MuddemalPropertyCategory.objects.get(category_code='STOLEN_PROPERTY')

        # Stolen Item 1: ₹1,00,000 (Not recovered)
        MuddemalProperty.objects.create(
            property_uid='KHADAK/CR-125/2026/P-01',
            muddemal_record=reg,
            property_category=stolen_cat,
            description='Stolen Laptop Apple MacBook',
            quantity=1,
            total_item_value=Decimal('100000.00'),
            property_status='Stolen – Not Recovered',
        )

        # Stolen Item 2: ₹1,00,000 (Fully recovered)
        MuddemalProperty.objects.create(
            property_uid='KHADAK/CR-125/2026/P-02',
            muddemal_record=reg,
            property_category=stolen_cat,
            description='Stolen Cash INR',
            quantity=1,
            total_item_value=Decimal('100000.00'),
            property_status='Recovered',
        )

        val = calculate_register_valuations(reg)
        self.assertEqual(val['total_stolen_value'], 200000.00)
        self.assertEqual(val['recovered_property_value'], 100000.00)
        self.assertEqual(val['not_recovered_property_value'], 100000.00)
        self.assertEqual(val['recovery_percentage_numeric'], 50.0)
        self.assertEqual(val['recovery_percentage'], '50.00%')

    def test_07_fsl_alerts_and_resolution(self):
        """Verify FSL pending alerts at 7, 15, 30 days and resolution when report is received."""
        reg = MuddemalRegister.objects.create(
            muddemal_register_no='MUDD/KHADAK/2026/0003',
            police_station_id='KHADAK',
            station_name='Khadak Police Station',
            cr_case=self.case,
            cr_number_snapshot='CR-125/2026',
        )
        bio_cat = MuddemalPropertyCategory.objects.get(category_code='BIOLOGICAL_SAMPLE')

        # Property 1: FSL Required = True, but not dispatched, seized 20 days ago (Warning: >15 days)
        prop_fsl_pending = MuddemalProperty.objects.create(
            property_uid='KHADAK/CR-125/2026/P-01',
            muddemal_record=reg,
            property_category=bio_cat,
            description='Blood stained cloth sample',
            quantity=1,
            total_item_value=Decimal('0.00'),
            seizure_date=date.today() - timedelta(days=20),
            fsl_required=True,
            property_status='Seized',
        )

        alerts = get_fsl_alerts(station_name=reg.station_name)
        self.assertEqual(alerts['summary']['total_send_pending'], 1)
        self.assertEqual(alerts['summary']['warning_15_days'], 1)

        # Now dispatch Property 1 to FSL
        disp_res = self.client.post(f'/api/muddemal/properties/{prop_fsl_pending.id}/fsl/', {
            'fsl_reference_no': 'FSL/PUNE/2026/999',
            'dispatch_date': str(date.today()),
            'dispatch_details': 'Sent to FSL Pune via PC Shinde',
        }, format='json')
        self.assertEqual(disp_res.status_code, status.HTTP_201_CREATED)
        fsl_rec_id = disp_res.data['fsl_record']['id']

        # After dispatch, send_pending should be 0, report_pending should be 1
        alerts2 = get_fsl_alerts(station_name=reg.station_name)
        self.assertEqual(alerts2['summary']['total_send_pending'], 0)
        self.assertEqual(alerts2['summary']['total_report_pending'], 1)

        # Now receive the FSL report -> Alert resolves!
        rec_res = self.client.post(f'/api/muddemal/properties/{prop_fsl_pending.id}/fsl/', {
            'fsl_record_id': fsl_rec_id,
            'report_received_status': 'Received',
            'report_reference': 'REPORT-PUNE-2026-FINAL',
        }, format='json')
        self.assertEqual(rec_res.status_code, status.HTTP_201_CREATED)

        alerts3 = get_fsl_alerts(station_name=reg.station_name)
        self.assertEqual(alerts3['summary']['total_send_pending'], 0)
        self.assertEqual(alerts3['summary']['total_report_pending'], 0)

    def test_08_custody_movement_and_disposal_lifecycle(self):
        """Verify chain of custody movement history and final disposal/Supurdnama."""
        reg = MuddemalRegister.objects.create(
            muddemal_register_no='MUDD/KHADAK/2026/0004',
            police_station_id='KHADAK',
            station_name='Khadak Police Station',
            cr_case=self.case,
            cr_number_snapshot='CR-125/2026',
        )
        veh_cat = MuddemalPropertyCategory.objects.get(category_code='VEHICLE')

        prop = MuddemalProperty.objects.create(
            property_uid='KHADAK/CR-125/2026/P-01',
            muddemal_record=reg,
            property_category=veh_cat,
            description='Maruti Swift Car',
            quantity=1,
            total_item_value=Decimal('400000.00'),
            property_status='Seized',
        )

        # 1. Record movement to court
        m_res = self.client.post(f'/api/muddemal/properties/{prop.id}/movements/', {
            'from_location': 'Muddemal Room (मालखाना)',
            'to_location': 'JMFC Court Pune No. 3',
            'movement_type': 'Sent to Court',
            'responsible_officer': 'ASI More',
            'reference_no': 'OUT/2026/55',
            'new_property_status': 'Produced Before Court',
        }, format='json')
        self.assertEqual(m_res.status_code, status.HTTP_201_CREATED)
        from apps.core.tenancy import set_tenant_schema
        set_tenant_schema('maharashtra')
        prop.refresh_from_db()
        self.assertEqual(prop.property_status, 'Produced Before Court')

        # 2. Record Supurdnama return to owner as per court order
        disp_res = self.client.post(f'/api/muddemal/properties/{prop.id}/disposal/', {
            'disposal_type': 'Supurdnama',
            'court_order_reference': 'COURT/CR125/ORDER/2026',
            'owner_recipient_details': {'name': 'Suresh Patil', 'contact': '9876543210'},
            'supurdnama_details': {'bond_amount': 400000, 'condition': 'Produce when called'},
        }, format='json')
        self.assertEqual(disp_res.status_code, status.HTTP_201_CREATED)
        set_tenant_schema('maharashtra')
        prop.refresh_from_db()
        self.assertEqual(prop.property_status, 'Released on Supurdnama')

        # 3. Check Audit Trail
        audit_res = self.client.get(f'/api/muddemal/properties/{prop.id}/audit-trail/')
        self.assertEqual(audit_res.status_code, status.HTTP_200_OK)
        actions = [a['action'] for a in audit_res.data['audit_trail']]
        self.assertIn('CUSTODY_MOVEMENT', actions)
        self.assertIn('DISPOSAL_RECORDED', actions)

    def test_09_dashboards_endpoints(self):
        """Verify Stolen, Seized, Pending, and Monthly/Yearly dashboard APIs."""
        stolen_dash = self.client.get('/api/muddemal/dashboards/stolen/')
        self.assertEqual(stolen_dash.status_code, status.HTTP_200_OK)
        self.assertIn('total_theft_cases', stolen_dash.data['dashboard'])

        seized_dash = self.client.get('/api/muddemal/dashboards/seized/')
        self.assertEqual(seized_dash.status_code, status.HTTP_200_OK)
        self.assertIn('total_seized_property_value', seized_dash.data['dashboard'])
        self.assertIn('vehicles_seized', seized_dash.data['dashboard'])

        pending_dash = self.client.get('/api/muddemal/dashboards/pending/')
        self.assertEqual(pending_dash.status_code, status.HTTP_200_OK)
        self.assertIn('fsl_send_pending_count', pending_dash.data['dashboard'])

        my_dash = self.client.get('/api/muddemal/dashboards/monthly-yearly/')
        self.assertEqual(my_dash.status_code, status.HTTP_200_OK)
        self.assertIn('monthly_report', my_dash.data['report'])
        self.assertEqual(len(my_dash.data['report']['monthly_report']), 12)

    def _statement(self, year, month):
        report = get_stolen_recovered_statement(
            CaseRecord.objects.filter(station_name='Statement Station'), year, month)
        name = date(year, month, 1).strftime('%b')
        self.assertEqual(report['periods'], [
            f'{name} {year}', f'{name} {year - 1}', f'Upto {name} {year}', f'Upto {name} {year - 1}'])
        return {r['particular']: r['values'] for r in report['rows']}

    def _statement_case(self, number, tab, when, accused='Unknown'):
        return CaseRecord.objects.create(
            id=f'st-{number}', module_key='form_1_5', sub_category=tab, title=tab, case_number=f'CR-{number}',
            accused=accused, station_name='Statement Station',
            incident_date=timezone.make_aware(datetime(*when)))

    def test_09b_stolen_recovered_statement(self):
        """Cases fall under their head and period; a recovery counts when it was made."""
        self._statement_case(1, 'Dacoity', (2025, 3, 5, 12), accused='Ramesh')
        self._statement_case(2, 'HBT', (2026, 4, 5, 11))
        self._statement_case(3, 'HBT', (2026, 4, 5, 23))
        self._statement_case(4, 'Two/Four Wheeler Theft', (2026, 1, 5, 12))
        self._statement_case(5, 'Murder', (2026, 4, 5, 12))
        old_theft = self._statement_case(6, 'Theft', (2025, 12, 31, 23))
        reg = MuddemalRegister.objects.create(
            muddemal_register_no='MUDD/STATEMENT/1', police_station_id='ST', station_name='Statement Station',
            cr_case=old_theft, cr_number_snapshot=old_theft.case_number)
        MuddemalProperty.objects.create(
            property_uid='STATEMENT/1', muddemal_record=reg,
            property_category=MuddemalPropertyCategory.objects.get(category_code='STOLEN_PROPERTY'),
            total_item_value=Decimal('1000'), property_status='Recovered', recovery_date=date(2026, 4, 10))

        # Periods: Apr 2026, Apr 2025, Upto Apr 2026, Upto Apr 2025
        rows = self._statement(2026, 4)
        self.assertEqual([v['registered'] for v in rows['Dacoity']], [0, 0, 0, 1])
        self.assertEqual(rows['Dacoity'][3]['detected_percent'], 100)
        self.assertEqual([v['registered'] for v in rows['Total H.B.T.']], [2, 0, 2, 0])
        self.assertEqual(rows['H.B.T. Day'][0]['registered_case_ids'], ['st-2'])
        self.assertEqual(rows['H.B.T. Night'][0]['registered_case_ids'], ['st-3'])
        self.assertEqual([v['registered'] for v in rows['M.Vehicle Theft']], [0, 0, 1, 0])
        self.assertEqual([v['registered'] for v in rows['Total']], [2, 0, 3, 1])
        # Stolen in Dec 2025 (in no period), recovered in April 2026
        self.assertEqual([v['stolen'] for v in rows['Other Theft']], [0, 0, 0, 0])
        self.assertEqual([v['recovered'] for v in rows['Other Theft']], [1000, 0, 1000, 0])
        self._statement(2026, 12)  # the month's end falls in the next year

    def test_09c_statement_reads_the_theft_form(self):
        """Stolen property saved in the case form counts without a Muddemal entry."""
        case = self._statement_case(7, 'Theft', (2026, 4, 5, 12))
        template = FieldTemplate.objects.create(template_name='Statement test')
        def field(key, ftype, parent='st_list', **config):
            return FieldTemplateField.objects.create(
                template=template, field_key=key, field_label=key, field_type=ftype,
                parent_field_key=parent, field_config=config)
        field('st_list', 'repeating_group', None, type_field='st_type', recovered_field='st_recovered')
        values = [
            (field('st_type', 'dropdown'), ['Vehicle Theft', 'Vehicle Theft']),
            (field('st_value', 'number', sum_value=True), ['50,000', '20000']),
            (field('st_recovered', 'checkbox', part='recovery'), ['Yes', '']),
            (field('st_extent', 'dropdown', part='recovery', extent=True), ['Total', '']),
            (field('st_date', 'date', part='recovery'), ['20/04/2026', '']),
        ]
        for f, texts in values:
            for row, text in enumerate(texts):
                CaseExtraFieldValue.objects.create(case=case, field_def=f, row_no=row, field_value=text)

        month = self._statement(2026, 4)['M.Vehicle Theft'][0]
        self.assertEqual((month['stolen'], month['recovered'], month['recovered_percent']), (70000, 50000, 71))

    def test_09f_property_form_layout(self):
        """The app draws the property form from this config: it must save only to real columns."""
        res = self.client.get('/api/muddemal/configs/')
        self.assertEqual(res.status_code, status.HTTP_200_OK)
        configs = res.data['configs']
        form = configs['property_form']
        for key in ('title_add', 'title_edit', 'submit_add', 'submit_edit', 'cancel', 'messages'):
            self.assertTrue(form.get(key), key)

        columns = {f.name for f in MuddemalProperty._meta.get_fields()}
        kinds = {'fields', 'category_fields'}
        types = {'text', 'textarea', 'number', 'decimal', 'date', 'dropdown', 'checkbox', 'register', 'category'}
        keys = []
        for section in form['sections']:
            self.assertIn(section['kind'], kinds)
            for field in section.get('fields', []):
                keys.append(field['key'])
                self.assertIn(field['type'], types, field['key'])
                if field.get('store') == 'column' and field['type'] not in ('register', 'category'):
                    self.assertIn(field['key'], columns, field['key'])
                if field.get('options_source'):
                    self.assertIn(field['options_source'], configs, field['key'])
        self.assertEqual(len(keys), len(set(keys)), 'field keys repeat')

    def test_09g_type_borrows_case_form_list(self):
        """A type's rules.form_list sends that case form list with its fields."""
        template = FieldTemplate.objects.create(template_name='Borrowed list test')
        FieldTemplateField.objects.create(
            template=template, field_key='bl_props', field_label='Stolen Property',
            field_type='repeating_group', field_config={'layout': 'by_type', 'type_field': 'bl_type'})
        for order, (key, ftype) in enumerate([('bl_type', 'dropdown'), ('bl_value', 'number')], 1):
            FieldTemplateField.objects.create(
                template=template, field_key=key, field_label=key, field_type=ftype,
                parent_field_key='bl_props', display_order=order)
        cat = MuddemalPropertyCategory.objects.create(
            category_code='BORROWS', category_name='Borrows', applicable_property_rules={'form_list': 'bl_props'})

        res = self.client.get(f'/api/muddemal/categories/{cat.category_code}/fields/')
        self.assertEqual(res.status_code, status.HTTP_200_OK)
        keys = [f['field_key'] for f in res.data['form_list']]
        self.assertEqual(keys, ['bl_props', 'bl_type', 'bl_value'])
        self.assertEqual(res.data['form_list'][0]['field_config']['type_field'], 'bl_type')

        # A type without the rule borrows nothing
        cat.applicable_property_rules = {}
        cat.save()
        res = self.client.get(f'/api/muddemal/categories/{cat.category_code}/fields/')
        self.assertEqual(res.data['form_list'], [])

    def test_09h_form_sections_send_their_case_form_list(self):
        """A property form section's form_list sends that list with the configs."""
        template = FieldTemplate.objects.create(template_name='Section list test')
        FieldTemplateField.objects.create(
            template=template, field_key='sl_props', field_label='Stolen Property',
            field_type='repeating_group', field_config={'layout': 'by_type', 'type_field': 'sl_type'})
        for order, (key, ftype) in enumerate([('sl_type', 'dropdown'), ('sl_value', 'number')], 1):
            FieldTemplateField.objects.create(
                template=template, field_key=key, field_label=key, field_type=ftype,
                parent_field_key='sl_props', display_order=order)
        config, _ = MuddemalConfig.objects.get_or_create(config_key='property_form', defaults={'config_value': {}})
        form = dict(config.config_value or {})
        form['sections'] = [
            {'key': 'category', 'title': 'Type of Property', 'kind': 'fields', 'fields': [],
             'form_list': 'sl_props', 'form_list_keys': ['sl_type']},
            {'key': 'general', 'title': 'General', 'kind': 'fields', 'fields': [], 'form_list': 'sl_props'},
        ]
        config.config_value = form
        config.save()

        res = self.client.get('/api/muddemal/configs/')
        self.assertEqual(res.status_code, status.HTTP_200_OK)
        lists = res.data['configs']['form_lists']
        self.assertEqual(list(lists), ['sl_props'])
        self.assertEqual([f['field_key'] for f in lists['sl_props']], ['sl_props', 'sl_type', 'sl_value'])

    def test_09d_statement_needs_login(self):
        res = APIClient().get('/api/muddemal/dashboards/stolen-recovered/')
        self.assertIn(res.status_code, (401, 403))

    def test_09e_statement_for_a_district_or_station(self):
        """The state sees any district or station; an officer only their own station."""
        for station in ('Tiroda Police Station', 'Deori Police Station'):
            PoliceStation.objects.create(station_id=station, station_name=station, district_name='Gondia')
        for number, station in enumerate(['Tiroda Police Station', 'Deori Police Station', 'Other Station'], 20):
            case = self._statement_case(number, 'Dacoity', (2026, 4, 5, 12))
            CaseRecord.objects.filter(pk=case.pk).update(station_name=station)

        def sheet(user, **unit):
            cases, info = get_statement_unit(scope_by_station(CaseRecord.objects.all(), user), user, **unit)
            return cases.count(), info

        state = OfficerProfile(uid='st-state', role_id='master_admin')
        count, info = sheet(state, district='Gondia')
        self.assertEqual((count, info['unit']), (2, 'GONDIA DIST.'))
        self.assertEqual(info['stations'], ['Deori Police Station', 'Tiroda Police Station'])
        count, info = sheet(state, district='Gondia', station='Tiroda Police Station')
        self.assertEqual((count, info['unit']), (1, 'P.S. TIRODA'))
        self.assertGreaterEqual(sheet(state)[0], 3)

        officer = OfficerProfile(uid='st-officer', role_id='officer', station_name='Deori Police Station')
        count, info = sheet(officer, district='Gondia')
        self.assertEqual((count, info['unit'], info['districts']), (1, 'P.S. DEORI', []))
        self.assertEqual(sheet(officer, station='Tiroda Police Station')[0], 0)

    def test_10_autofetch_cross_module_crime_prohibition_gambling(self):
        """
        Verify that qualifying seized properties recorded in Crime, Prohibition,
        Gambling, and other source modules appear automatically in Muddemal.
        """
        station = 'Shivajinagar Police Station'

        # 1. Crime module case with SeizureRecord
        crime_case = CaseRecord.objects.create(
            id='case-crime-auto-1',
            module_key='crime',
            sub_category='Hurt',
            title='Assault with Iron Rod',
            case_number='CR-201/2026',
            station_name=station,
            complainant='Rahul Kadam',
            accused='Sunil Pawar',
        )
        SeizureRecords.objects.create(
            case=crime_case,
            description='Iron rod 3 feet long used in assault',
            object_name='Iron Rod',
            name='Sunil Pawar',
        )

        # 2. Prohibition module case with seized liquor
        prohib_case = CaseRecord.objects.create(
            id='case-prohib-auto-1',
            module_key='prohibition',
            sub_category='Prohibition',
            title='Raid on Illegal Liquor Den',
            case_number='CR-202/2026',
            station_name=station,
            complainant='State on complaint of PSI Mane',
            accused='Baburao Shinde',
            extra_fields={
                'prohibition_details': {
                    'liquor_type': 'Desi Daru',
                    'bottles': 48,
                    'value': 4800,
                }
            }
        )

        # 3. Gambling module case with seized cash and playing cards
        gambling_case = CaseRecord.objects.create(
            id='case-gambling-auto-1',
            module_key='gambling',
            sub_category='Gambling',
            title='Matka Club Raid',
            case_number='CR-203/2026',
            station_name=station,
            complainant='State on complaint of PI Kulkarni',
            accused='Anil Gaikwad',
            extra_fields={
                'gambling_details': {
                    'cash_amount': 25000,
                    'articles': '52 Playing cards and betting charts',
                }
            }
        )

        # Query centralized Muddemal properties API
        res = self.client.get(f'/api/muddemal/properties/?station_name={station}')
        self.assertEqual(res.status_code, status.HTTP_200_OK)
        props = res.data['results'] if 'results' in res.data else res.data

        # Verify Crime property was auto-fetched
        crime_props = [p for p in props if p['cr_number'] == 'CR-201/2026']
        self.assertEqual(len(crime_props), 1)
        self.assertIn('Iron rod', crime_props[0]['description'])
        self.assertEqual(crime_props[0]['category_code'], 'WEAPON')
        self.assertEqual(crime_props[0]['source_module'], 'crime')
        self.assertTrue('CR-201/2026' in crime_props[0]['property_uid'])

        # Verify Prohibition property was auto-fetched
        proh_props = [p for p in props if p['cr_number'] == 'CR-202/2026']
        self.assertEqual(len(proh_props), 1)
        self.assertEqual(proh_props[0]['category_code'], 'ALCOHOL')
        self.assertEqual(proh_props[0]['source_module'], 'prohibition')
        self.assertTrue(proh_props[0]['fsl_required'])
        self.assertEqual(float(proh_props[0]['total_item_value']), 4800.0)

        # Verify Gambling properties were auto-fetched (Cash and Articles)
        gamb_props = [p for p in props if p['cr_number'] == 'CR-203/2026']
        self.assertEqual(len(gamb_props), 2)
        cash_prop = next(p for p in gamb_props if p['category_code'] == 'CASH')
        self.assertEqual(float(cash_prop['total_item_value']), 25000.0)
        self.assertEqual(cash_prop['source_module'], 'gambling')

    def test_11_autofetch_duplicate_prevention_on_repeated_query(self):
        """
        Verify that repeat refreshes and repeated sync calls do NOT duplicate
        properties or inflate dashboard valuations.
        """
        station = 'Deccan Police Station'
        case = CaseRecord.objects.create(
            id='case-deccan-dup-1',
            module_key='crime',
            sub_category='Theft',
            title='House Break-in Deccan',
            case_number='CR-301/2026',
            station_name=station,
            extra_fields={
                'stolenProperties': [
                    {'property': 'Diamond Ring', 'estValue': 50000, 'recovered': 'yes'}
                ]
            }
        )

        # First fetch
        res1 = self.client.get(f'/api/muddemal/properties/?station_name={station}')
        self.assertEqual(res1.status_code, status.HTTP_200_OK)
        count1 = res1.data['count'] if 'count' in res1.data else len(res1.data)
        self.assertEqual(count1, 1)

        # Repeat query 5 times in succession
        for _ in range(5):
            res_repeat = self.client.get(f'/api/muddemal/properties/?station_name={station}')
            count_repeat = res_repeat.data['count'] if 'count' in res_repeat.data else len(res_repeat.data)
            self.assertEqual(count_repeat, 1)

        # Explicit manual sync action
        sync_res = self.client.post(f'/api/muddemal/properties/sync/', {'station_name': station}, format='json')
        self.assertEqual(sync_res.status_code, status.HTTP_200_OK)

        # Query again — count must STILL be exactly 1!
        final_res = self.client.get(f'/api/muddemal/properties/?station_name={station}')
        final_count = final_res.data['count'] if 'count' in final_res.data else len(final_res.data)
        self.assertEqual(final_count, 1)

    def test_12_autofetch_station_access_control(self):
        """
        Verify that queries for a specific station only return properties
        originating from cases belonging to that station.
        """
        # Case in Station Alpha
        CaseRecord.objects.create(
            id='case-station-a',
            module_key='crime',
            title='Theft at Alpha',
            case_number='CR-A/2026',
            station_name='Station Alpha',
            extra_fields={'stolenProperties': [{'property': 'Laptop Alpha', 'estValue': 60000}]}
        )

        # Case in Station Beta
        CaseRecord.objects.create(
            id='case-station-b',
            module_key='prohibition',
            title='Raid at Beta',
            case_number='CR-B/2026',
            station_name='Station Beta',
            extra_fields={'prohibition_details': {'liquor_type': 'Beer', 'bottles': 10, 'value': 2000}}
        )

        # Query Alpha
        res_a = self.client.get('/api/muddemal/properties/?station_name=Station Alpha')
        props_a = res_a.data['results'] if 'results' in res_a.data else res_a.data
        for p in props_a:
            self.assertEqual(p['station_name'], 'Station Alpha')
            self.assertNotEqual(p['station_name'], 'Station Beta')

        # Query Beta
        res_b = self.client.get('/api/muddemal/properties/?station_name=Station Beta')
        props_b = res_b.data['results'] if 'results' in res_b.data else res_b.data
        for p in props_b:
            self.assertEqual(p['station_name'], 'Station Beta')
            self.assertNotEqual(p['station_name'], 'Station Alpha')

    def test_13_update_source_property_reflects_in_muddemal(self):
        """
        Verify that updates to source property description, valuation, or status
        in source modules automatically reflect in Muddemal without creating duplicates.
        """
        station = 'Kothrud Police Station'
        case = CaseRecord.objects.create(
            id='case-kothrud-update-1',
            module_key='crime',
            sub_category='Theft',
            title='Gold Ring Theft',
            case_number='CR-401/2026',
            station_name=station,
            extra_fields={
                'stolenProperties': [
                    {'property': 'Gold Ring 5g', 'estValue': 25000, 'recovered': 'no'}
                ]
            }
        )

        # Initial fetch
        res1 = self.client.get(f'/api/muddemal/properties/?station_name={station}')
        props1 = res1.data['results'] if 'results' in res1.data else res1.data
        self.assertEqual(len(props1), 1)
        prop_uid = props1[0]['property_uid']
        self.assertEqual(float(props1[0]['total_item_value']), 25000.0)
        self.assertEqual(props1[0]['property_status'], 'Stolen – Not Recovered')

        # Update source property (recovered = yes, valuation = 30000)
        case.extra_fields = {
            'stolenProperties': [
                {'property': 'Gold Ring 5g (Recovered)', 'estValue': 30000, 'recovered': 'yes'}
            ]
        }
        case.save()

        # Refresh / re-query Muddemal
        res2 = self.client.get(f'/api/muddemal/properties/?station_name={station}')
        props2 = res2.data['results'] if 'results' in res2.data else res2.data

        # Must still be exactly 1 property with the SAME UID
        self.assertEqual(len(props2), 1)
        self.assertEqual(props2[0]['property_uid'], prop_uid)
        self.assertIn('Recovered', props2[0]['description'])
        self.assertEqual(props2[0]['category_code'], 'RECOVERED_STOLEN_PROPERTY')
        self.assertEqual(props2[0]['property_status'], 'Recovered')

    def test_20_who_may_view_edit_and_delete(self):
        """Muddemal follows the case rules: a login is needed, an officer sees
        only their station, and only the officer who added a property (for
        one copied in from a case, the case's creator) edits or deletes it.
        A property copied in from a case cannot be deleted."""
        station = 'Khadak Police Station'
        reg = MuddemalRegister.objects.create(
            muddemal_register_no='MUDD/ACCESS/1', police_station_id='KH', station_name=station,
            cr_case=self.case, cr_number_snapshot='CR-125/2026', registration_date=date.today(),
        )
        cat = MuddemalPropertyCategory.objects.first()
        hand = MuddemalProperty.objects.create(
            muddemal_record=reg, property_uid='ACC-HAND', description='Hand added',
            property_category=cat, created_by='owner-1', source_module='manual',
        )
        synced = MuddemalProperty.objects.create(
            muddemal_record=reg, property_uid='ACC-SYNC', description='From case',
            property_category=cat, created_by='auto_sync', source_module='crime', source_record_id='seizure_9',
        )

        def client_for(uid, station_name):
            c = APIClient()
            c.credentials(HTTP_X_TENANT_SCHEMA='maharashtra', HTTP_X_STATE_CODE='MH')
            c.force_authenticate(user=OfficerProfile(uid=uid, role_id='officer', station_name=station_name))
            return c

        self.assertEqual(APIClient().get('/api/muddemal/properties/').status_code, 401)

        owner = client_for('owner-1', station)
        colleague = client_for('colleague-2', station)
        outsider = client_for('outsider-3', 'Other Police Station')

        uids = lambda res: {p['property_uid'] for p in (res.data['results'] if isinstance(res.data, dict) else res.data)}
        self.assertTrue({'ACC-HAND', 'ACC-SYNC'} <= uids(colleague.get('/api/muddemal/properties/')))
        self.assertFalse({'ACC-HAND', 'ACC-SYNC'} & uids(outsider.get('/api/muddemal/properties/')))

        res = owner.get(f'/api/muddemal/properties/{hand.pk}/')
        self.assertEqual((res.data['can_edit'], res.data['can_delete']), (True, True))
        res = colleague.get(f'/api/muddemal/properties/{hand.pk}/')
        self.assertEqual((res.data['can_edit'], res.data['can_delete']), (False, False))

        self.assertEqual(colleague.patch(f'/api/muddemal/properties/{hand.pk}/', {'remarks': 'x'}, format='json').status_code, 403)
        self.assertEqual(colleague.delete(f'/api/muddemal/properties/{hand.pk}/').status_code, 403)
        self.assertEqual(outsider.delete(f'/api/muddemal/properties/{hand.pk}/').status_code, 404)

        # The case's creator owns the copied-in property, but cannot delete it
        res = self.client.get(f'/api/muddemal/properties/{synced.pk}/')
        self.assertEqual((res.data['can_edit'], res.data['can_delete']), (True, False))
        self.assertEqual(self.client.delete(f'/api/muddemal/properties/{synced.pk}/').status_code, 403)

        self.assertEqual(owner.delete(f'/api/muddemal/properties/{hand.pk}/').status_code, 204)
        self.assertFalse(MuddemalProperty.objects.filter(pk=hand.pk).exists())

    def test_21_reports_cover_only_the_users_stations(self):
        """An officer over two stations who picks 'all stations' gets the
        reports of those two only, not every station's; another station is
        refused."""
        cat = MuddemalPropertyCategory.objects.first()
        for i, station in enumerate(['Rep One Station', 'Rep Two Station', 'Rep Other Station']):
            reg = MuddemalRegister.objects.create(
                muddemal_register_no=f'MUDD/REP/{i}', police_station_id=f'R{i}', station_name=station,
                cr_number_snapshot=f'CR-R{i}', registration_date=date.today(),
            )
            MuddemalProperty.objects.create(
                muddemal_record=reg, property_uid=f'REP-{i}', description='Report item',
                property_category=cat, created_by='x', source_module='manual',
            )

        officer = OfficerProfile(uid='rep-officer', role_id='officer', station_name='Rep One Station',
                                 additional_stations=['Rep Two Station'])
        c = APIClient()
        c.credentials(HTTP_X_TENANT_SCHEMA='maharashtra', HTTP_X_STATE_CODE='MH')
        c.force_authenticate(user=officer)

        mine = c.get('/api/muddemal/dashboards/seized/?station_name=ALL')
        self.assertEqual(mine.status_code, 200)
        self.assertEqual(mine.data['dashboard']['total_items_count'], 2)
        everyone = self.client.get('/api/muddemal/dashboards/seized/?station_name=ALL')
        self.assertGreaterEqual(everyone.data['dashboard']['total_items_count'], 3)

        one = c.get('/api/muddemal/dashboards/seized/?station_name=Rep Two Station')
        self.assertEqual(one.data['dashboard']['total_items_count'], 1)
        self.assertEqual(c.get('/api/muddemal/dashboards/seized/?station_name=Rep Other Station').status_code, 403)
        self.assertEqual(c.get('/api/muddemal/alerts/fsl/?station_name=Rep Other Station').status_code, 403)

    def test_22_recovered_and_returned_set_the_status(self):
        """The Theft list's Recovered / Returned to Owner set a property's
        status when it is added, and again when they change on an edit."""
        from apps.muddemal.services.form_list_service import status_from_form_lists
        template = FieldTemplate.objects.create(template_name='Recovery status test')
        FieldTemplateField.objects.create(
            template=template, field_key='rs_props', field_label='Stolen Property', field_type='repeating_group',
            field_config={'layout': 'by_type', 'type_field': 'rs_type', 'recovered_field': 'rs_recovered'})
        for order, (key, ftype, cfg) in enumerate([
            ('rs_type', 'dropdown', {}),
            ('rs_recovered', 'checkbox', {'part': 'recovery'}),
            ('rs_extent', 'dropdown', {'part': 'recovery', 'extent': True}),
            ('rs_returned', 'checkbox', {'part': 'recovery', 'return': True}),
        ], 1):
            FieldTemplateField.objects.create(
                template=template, field_key=key, field_label=key, field_type=ftype,
                parent_field_key='rs_props', display_order=order, field_config=cfg)

        rows = lambda *items: {'rs_props': [dict(rs_type='Mobile', **i) for i in items]}
        self.assertIsNone(status_from_form_lists({}))
        self.assertEqual(status_from_form_lists(rows({})), 'Stolen – Not Recovered')
        self.assertEqual(status_from_form_lists(rows({'rs_recovered': True, 'rs_extent': 'Total'})), 'Recovered')
        self.assertEqual(status_from_form_lists(rows({'rs_recovered': True, 'rs_extent': 'Partial'})), 'Partially Recovered')
        self.assertEqual(status_from_form_lists(rows({'rs_recovered': True}, {})), 'Partially Recovered')
        self.assertEqual(status_from_form_lists(rows({'rs_recovered': True, 'rs_returned': True})), 'Returned to Owner')

        reg = MuddemalRegister.objects.create(
            muddemal_register_no='MUDD/RS/1', police_station_id='KH', station_name='Khadak Police Station',
            cr_case=self.case, cr_number_snapshot='CR-125/2026', registration_date=date.today())
        cat = MuddemalPropertyCategory.objects.first()
        res = self.client.post('/api/muddemal/properties/', {
            'muddemal_record': reg.pk, 'property_category': cat.pk, 'description': 'Phone',
            'extra_fields': rows({'rs_recovered': True, 'rs_extent': 'Total'}),
        }, format='json')
        self.assertEqual(res.status_code, 201, res.data)
        self.assertEqual(res.data['property_status'], 'Recovered')
        pk = res.data['id']

        # Sent to FSL, then edited without touching Recovered: the status stays
        MuddemalProperty.objects.filter(pk=pk).update(property_status='FSL Report Pending')
        self.client.patch(f'/api/muddemal/properties/{pk}/', {
            'remarks': 'checked', 'extra_fields': rows({'rs_recovered': True, 'rs_extent': 'Total'})}, format='json')
        self.assertEqual(MuddemalProperty.objects.get(pk=pk).property_status, 'FSL Report Pending')

        # Returned to Owner ticked on an edit
        res = self.client.patch(f'/api/muddemal/properties/{pk}/', {
            'extra_fields': rows({'rs_recovered': True, 'rs_returned': True})}, format='json')
        self.assertEqual(res.status_code, 200, res.data)
        self.assertEqual(MuddemalProperty.objects.get(pk=pk).property_status, 'Returned to Owner')

    def test_23_property_knows_its_case_fsl_ca_tick(self):
        """case_fsl_ca_sent: the case form's "FSL / CA Send" ticked (Yes) on
        any row of the property's case."""
        template = FieldTemplate.objects.create(template_name='FSL CA test')
        FieldTemplateField.objects.create(
            template=template, field_key='case_deceased_persons', field_label='Deceased', field_type='repeating_group')
        tick = FieldTemplateField.objects.create(
            template=template, field_key='case_fsl_ca_sent', field_label='FSL / CA Send', field_type='checkbox',
            parent_field_key='case_deceased_persons')
        reg = MuddemalRegister.objects.create(
            muddemal_register_no='MUDD/FCA/1', police_station_id='KH', station_name='Khadak Police Station',
            cr_case=self.case, cr_number_snapshot='CR-125/2026', registration_date=date.today())
        prop = MuddemalProperty.objects.create(
            muddemal_record=reg, property_uid='FCA-1', description='Knife',
            property_category=MuddemalPropertyCategory.objects.first())

        sent = lambda: self.client.get(f'/api/muddemal/properties/{prop.pk}/').data['case_fsl_ca_sent']
        self.assertFalse(sent())
        CaseExtraFieldValue.objects.create(case=self.case, field_def=tick, row_no=0, field_value='No')
        self.assertFalse(sent())
        CaseExtraFieldValue.objects.create(case=self.case, field_def=tick, row_no=1, field_value='Yes')
        self.assertTrue(sent())

    def test_24_property_knows_its_case_is_in_court(self):
        """case_in_court: the property's case has a CC/ST number."""
        reg = MuddemalRegister.objects.create(
            muddemal_register_no='MUDD/CRT/1', police_station_id='KH', station_name='Khadak Police Station',
            cr_case=self.case, cr_number_snapshot='CR-125/2026', registration_date=date.today())
        prop = MuddemalProperty.objects.create(
            muddemal_record=reg, property_uid='CRT-1', description='Knife',
            property_category=MuddemalPropertyCategory.objects.first())
        in_court = lambda: self.client.get(f'/api/muddemal/properties/{prop.pk}/').data['case_in_court']
        self.assertFalse(in_court())
        CaseRecord.objects.filter(pk=self.case.pk).update(
            extra_fields={**self.case.extra_fields, 'court': {'ccStNumber': ''}})
        self.assertFalse(in_court())
        CaseRecord.objects.filter(pk=self.case.pk).update(
            extra_fields={**self.case.extra_fields, 'disposedCcStNumber': '6787'})
        self.assertTrue(in_court())

    def test_25_property_knows_its_case_destroyed_date(self):
        """case_destroyed: a '..._destroyed_date' field of the case form has a date."""
        template = FieldTemplate.objects.create(template_name='Destroyed date test')
        field = FieldTemplateField.objects.create(
            template=template, field_key='proh_homemade_destroyed_date',
            field_label='Homemade Liquor: Destroyed Date', field_type='date')
        reg = MuddemalRegister.objects.create(
            muddemal_register_no='MUDD/DST/1', police_station_id='KH', station_name='Khadak Police Station',
            cr_case=self.case, cr_number_snapshot='CR-125/2026', registration_date=date.today())
        prop = MuddemalProperty.objects.create(
            muddemal_record=reg, property_uid='DST-1', description='Liquor',
            property_category=MuddemalPropertyCategory.objects.first())
        destroyed = lambda: self.client.get(f'/api/muddemal/properties/{prop.pk}/').data['case_destroyed']
        self.assertFalse(destroyed())
        CaseExtraFieldValue.objects.create(case=self.case, field_def=field, row_no=0, field_value='')
        self.assertFalse(destroyed())
        CaseExtraFieldValue.objects.filter(case=self.case, field_def=field).update(field_value='10/12/2026')
        self.assertTrue(destroyed())

    def test_26_rules_come_from_settings(self):
        """A saved setting replaces the built-in rule: statuses, category keywords, custody room."""
        from apps.muddemal.services import settings_service as st
        from apps.muddemal.services.auto_fetch_service import infer_property_category_code
        self.assertEqual(st.status_for('on_fsl_dispatch'), 'FSL Report Pending')
        self.assertEqual(st.disposal_status('Auction'), 'Disposed')
        self.assertEqual(infer_property_category_code(name='Hero bike'), 'VEHICLE')
        MuddemalConfig.objects.update_or_create(config_key='status_rules', defaults={'config_value': {
            'statuses': {'fsl_report_pending': 'Awaiting FSL'},
            'on_disposal': {'Auction': 'destroyed'}}})
        MuddemalConfig.objects.update_or_create(config_key='category_inference', defaults={'config_value': {
            'rules': [{'code': 'ELECTRONIC', 'keywords': ['bike']}], 'default': 'MISCELLANEOUS'}})
        MuddemalConfig.objects.update_or_create(config_key='custody', defaults={'config_value': {'room': 'Strong Room'}})
        self.assertEqual(st.status_for('on_fsl_dispatch'), 'Awaiting FSL')
        self.assertEqual(st.disposal_status('Auction'), 'Destroyed')
        self.assertEqual(st.status('seized'), 'Seized')  # roles not saved keep the default
        self.assertEqual(infer_property_category_code(name='Hero bike'), 'ELECTRONIC')
        self.assertEqual(infer_property_category_code(name='a box'), 'MISCELLANEOUS')
        self.assertEqual(st.get_setting('custody')['room'], 'Strong Room')
        self.assertEqual(st.get_setting('custody')['inward_movement_type'], 'Muddemal Room In')

    def test_27_config_sends_rule_settings(self):
        """The app gets every rule setting, the pending table's four rows included."""
        configs = self.client.get('/api/muddemal/configs/').data['configs']
        for key in ('status_rules', 'category_inference', 'case_links', 'pending_table', 'access', 'custody'):
            self.assertIn(key, configs)
        self.assertEqual([r['key'] for r in configs['pending_table']],
                         ['not_returned', 'court_order', 'fsl_report', 'destroyed'])
        self.assertEqual(configs['status_rules']['statuses']['recovered'], 'Recovered')

    def test_28_lists_come_from_settings(self):
        """A status of the status list is accepted, one outside it refused; a
        disposal label gives its status; the source module rules are a setting."""
        from apps.muddemal.services import settings_service as st
        from apps.muddemal.services.auto_fetch_service import resolve_source_module_info
        self.assertEqual(st.disposal_status('Destroyed as per Court Order'), 'Destroyed')
        self.assertEqual(st.disposal_status('Released on Supurdnama'), 'Released on Supurdnama')
        MuddemalConfig.objects.update_or_create(config_key='property_statuses', defaults={'config_value': [
            {'code': 'Seized'}, {'code': 'In Malkhana'}]})
        reg = MuddemalRegister.objects.create(
            muddemal_register_no='MUDD/DYN/1', police_station_id='KH', station_name='Khadak Police Station',
            cr_case=self.case, cr_number_snapshot='CR-125/2026', registration_date=date.today())
        prop = MuddemalProperty.objects.create(
            muddemal_record=reg, property_uid='DYN-1', description='Box',
            property_category=MuddemalPropertyCategory.objects.first())
        self.assertEqual(prop.property_status, 'Seized')
        url = f'/api/muddemal/properties/{prop.pk}/'
        self.assertEqual(self.client.patch(url, {'property_status': 'In Malkhana'}, format='json').status_code, 200)
        self.assertEqual(self.client.patch(url, {'property_status': 'Lost'}, format='json').status_code, 400)
        MuddemalConfig.objects.update_or_create(config_key='source_modules', defaults={'config_value': {
            'rules': [{'code': 'mines', 'display': 'Mines Act', 'words': ['sand']}]}})
        # A module key connected_modules does not list (it is checked first)
        self.case.module_key = 'mines_act'
        self.case.sub_category = 'Sand mining'
        self.assertEqual(resolve_source_module_info(self.case), ('mines', 'Mines Act'))

    def test_29_readers_and_analytics_come_from_settings(self):
        """A new case_readers entry reads a new module's JSON; the pending
        dashboard's day limits and counts follow the analytics setting."""
        from datetime import datetime
        from apps.cases.models import CaseRecord
        from apps.muddemal.services import settings_service as st
        from apps.muddemal.services.auto_fetch_service import discover_all_case_source_properties
        readers = st.get_setting('case_readers') + [{
            'id': 'mines', 'paths': ['mines_details'], 'shape': 'object', 'require_any': ['mineral'],
            'values': {'mineral': {'keys': ['mineral']}, 'value': {'keys': ['value'], 'type': 'money'}},
            'outputs': [{'source_id': 'mines_seizure', 'source_module': 'mines', 'source_display': 'Mines',
                         'title': 'Mineral: {mineral}', 'description': 'Seized {mineral}', 'value': 'value',
                         'unit': 'Brass', 'category': 'code:MISCELLANEOUS', 'status': 'on_new_seizure'}]}]
        MuddemalConfig.objects.update_or_create(config_key='case_readers', defaults={'config_value': readers})
        case = CaseRecord(id=991, module_key='mines', extra_fields={'mines_details': {'mineral': 'Sand', 'value': '3000'}},
                          incident_date=datetime(2026, 1, 5))
        found = [p for p in discover_all_case_source_properties(case) if p['source_module'] == 'mines']
        self.assertEqual(len(found), 1)
        self.assertEqual((found[0]['description'], found[0]['unit'], found[0]['total_item_value']),
                         ('Seized Sand', 'Brass', Decimal('3000')))

        MuddemalConfig.objects.update_or_create(config_key='analytics', defaults={'config_value': {
            'long_pending_days': [7], 'pending_counts': {'cash_pending': {'categories': ['CASH']}}}})
        dash = self.client.get('/api/muddemal/dashboards/pending/').data['dashboard']
        self.assertIn('long_pending_over_7_days', dash)
        self.assertNotIn('long_pending_over_30_days', dash)
        self.assertIn('cash_pending', dash)

    def test_30_partial_setting_keeps_the_rest(self):
        """A saved setting gives only what it changes: the other statuses and
        disposal labels keep their defaults; null removes an entry."""
        from apps.muddemal.services import settings_service as st
        MuddemalConfig.objects.update_or_create(config_key='status_rules', defaults={'config_value': {
            'statuses': {'fsl_report_pending': 'Awaiting FSL'},
            'on_disposal': {'Auction': 'destroyed', 'Other': None}}})
        rules = st.get_setting('status_rules')
        self.assertEqual(rules['statuses']['recovered'], 'Recovered')
        self.assertEqual(st.status('fsl_report_pending'), 'Awaiting FSL')
        self.assertEqual(st.disposal_status('Destroyed as per Court Order'), 'Destroyed')
        self.assertEqual(st.disposal_status('Auction'), 'Destroyed')
        self.assertNotIn('Other', rules['on_disposal'])
        configs = self.client.get('/api/muddemal/configs/').data['configs']
        self.assertEqual(configs['status_rules']['statuses']['recovered'], 'Recovered')
