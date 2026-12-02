import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.crimetab.models import FieldTemplate, FieldTemplateField

MIG = importlib.import_module('apps.crimetab.migrations.0208_robbery_person_cards')


class RobberyPersonCardTests(TestCase):
    """0208: Injured / Deceased Persons as four-per-line cards; Person Died? a checkbox."""

    def setUp(self):
        if not FieldTemplate.objects.filter(template_name=MIG.TEMPLATE).exists():
            importlib.import_module(
                'apps.crimetab.migrations.0143_robbery_dacoity_extra_fields').forwards(django_apps, None)
        MIG.forwards(django_apps, None)

    def _f(self, key):
        return FieldTemplateField.objects.get(template__template_name=MIG.TEMPLATE, field_key=key)

    def test_cards_and_checkbox(self):
        for key in MIG.CARD_LISTS:
            self.assertEqual(self._f(key).field_config.get('card_columns'), 4, key)
        died = self._f(MIG.DIED)
        self.assertEqual((died.field_type, died.options_source), ('checkbox', None))
        # The death fields still open on a ticked box (saved as "Yes")
        for key in ('rd_injured_death_datetime', 'rd_injured_inquest', 'rd_injured_exhumation'):
            f = self._f(key)
            self.assertEqual((f.depends_on_field_key, f.depends_on_value), (MIG.DIED, 'Yes'), key)

    def test_backwards_and_forwards_again(self):
        MIG.backwards(django_apps, None)
        died = self._f(MIG.DIED)
        self.assertEqual((died.field_type, died.options_source), ('radio', MIG.YES_NO))
        self.assertNotIn('card_columns', self._f('rd_injured_persons').field_config or {})
        MIG.forwards(django_apps, None)
        MIG.forwards(django_apps, None)   # idempotent
        self.assertEqual(self._f(MIG.DIED).field_type, 'checkbox')


PM = importlib.import_module('apps.crimetab.migrations.0209_robbery_postmortem_checkbox')


class RobberyPostmortemTickTests(TestCase):
    """0209: Postmortem is a tick, before Address."""

    def setUp(self):
        if not FieldTemplate.objects.filter(template_name=PM.TEMPLATE).exists():
            importlib.import_module(
                'apps.crimetab.migrations.0143_robbery_dacoity_extra_fields').forwards(django_apps, None)
        PM.forwards(django_apps, None)

    def _f(self, key):
        return FieldTemplateField.objects.get(template__template_name=PM.TEMPLATE, field_key=key)

    def test_tick_before_address(self):
        pm = self._f(PM.POSTMORTEM)
        self.assertEqual((pm.field_type, pm.options_source), ('checkbox', None))
        self.assertLess(pm.display_order, self._f(PM.ADDRESS).display_order)
        self.assertGreater(pm.display_order, self._f('rd_deceased_caste').display_order)
        # Its date, report and viscera fields still open on a ticked box
        for key in ('rd_postmortem_date', 'rd_pm_report_sent', 'rd_viscera_fsl'):
            f = self._f(key)
            self.assertEqual((f.depends_on_field_key, f.depends_on_value), (PM.POSTMORTEM, 'Yes'), key)

    def test_backwards_and_forwards_again(self):
        PM.backwards(django_apps, None)
        pm = self._f(PM.POSTMORTEM)
        self.assertEqual((pm.field_type, pm.options_source), ('radio', PM.YES_NO))
        self.assertGreater(pm.display_order, self._f(PM.ADDRESS).display_order)
        PM.forwards(django_apps, None)
        PM.forwards(django_apps, None)   # idempotent
        self.assertEqual(self._f(PM.POSTMORTEM).field_type, 'checkbox')


TD = importlib.import_module('apps.crimetab.migrations.0210_robbery_person_ticks_with_dates')


class RobberyTicksWithDatesTests(TestCase):
    """0210: every Yes / No a tick paired with one Date & Time field."""

    def setUp(self):
        if not FieldTemplate.objects.filter(template_name=TD.TEMPLATE).exists():
            importlib.import_module(
                'apps.crimetab.migrations.0143_robbery_dacoity_extra_fields').forwards(django_apps, None)
        # A migrated database already ran 0211 - 0213 (no deceased Aadhaar /
        # PAN, one-column address, no injured PAN): undo them, newest first,
        # so 0210 is checked on its own
        for m in ('0213_robbery_injured_no_pan', '0212_robbery_deceased_address_one_column',
                  '0211_robbery_deceased_no_aadhaar_pan'):
            importlib.import_module(f'apps.crimetab.migrations.{m}').backwards(django_apps, None)
        for m in ('0208_robbery_person_cards', '0209_robbery_postmortem_checkbox'):
            importlib.import_module(f'apps.crimetab.migrations.{m}').forwards(django_apps, None)
        TD.forwards(django_apps, None)

    def _q(self):
        return FieldTemplateField.objects.filter(template__template_name=TD.TEMPLATE)

    def _f(self, key):
        return self._q().get(field_key=key)

    def test_ticks_paired_with_one_date_time(self):
        for tick, date in TD.PAIRS.items():
            t, d = self._f(tick), self._f(date)
            self.assertEqual(t.field_type, 'checkbox', tick)
            self.assertEqual(t.field_config.get('pairs_with'), date, tick)
            self.assertEqual(d.field_type, 'datetime', date)
            self.assertEqual((d.depends_on_field_key, d.depends_on_value), (tick, 'Yes'), date)
        self.assertFalse(self._q().filter(field_key__in=[v[2] for v in TD.DATES.values()]).exists())
        self.assertEqual(self._f('rd_pm_report_sent').field_label, 'Report Sent')
        self.assertEqual(self._f('rd_postmortem_date').field_label, 'Postmortem Date & Time')

    def test_deceased_order_and_address_span(self):
        keys = list(self._q().filter(parent_field_key=TD.DECEASED)
                    .order_by('display_order').values_list('field_key', flat=True))
        self.assertEqual(keys, TD.DECEASED_ORDER)
        self.assertEqual(self._f(TD.ADDRESS).field_config.get('card_span'), 3)

    def test_backwards_and_forwards_again(self):
        TD.backwards(django_apps, None)
        self.assertEqual(self._f('rd_fsl_report').field_type, 'radio')
        self.assertEqual(self._f('rd_fsl_report_date').field_type, 'date')
        self.assertTrue(self._q().filter(field_key='rd_fsl_report_time').exists())
        self.assertNotIn('pairs_with', self._f('rd_postmortem').field_config or {})
        self.assertLess(self._f('rd_postmortem').display_order, self._f(TD.ADDRESS).display_order)
        TD.forwards(django_apps, None)
        TD.forwards(django_apps, None)   # idempotent
        self.assertFalse(self._q().filter(field_key='rd_fsl_report_time').exists())
        self.assertEqual(self._f('rd_fsl_report').field_type, 'checkbox')


NA = importlib.import_module('apps.crimetab.migrations.0211_robbery_deceased_no_aadhaar_pan')


class RobberyDeceasedNoAadhaarPanTests(TestCase):
    """0211: the Deceased Person card has no Aadhaar or PAN."""

    def setUp(self):
        if not FieldTemplate.objects.filter(template_name=NA.TEMPLATE).exists():
            importlib.import_module(
                'apps.crimetab.migrations.0143_robbery_dacoity_extra_fields').forwards(django_apps, None)
        # A migrated database already ran 0213 (no injured PAN): undo it so
        # 0211 is checked on its own
        importlib.import_module(
            'apps.crimetab.migrations.0213_robbery_injured_no_pan').backwards(django_apps, None)
        for m in ('0208_robbery_person_cards', '0209_robbery_postmortem_checkbox',
                  '0210_robbery_person_ticks_with_dates'):
            importlib.import_module(f'apps.crimetab.migrations.{m}').forwards(django_apps, None)
        NA.forwards(django_apps, None)

    def _q(self):
        return FieldTemplateField.objects.filter(template__template_name=NA.TEMPLATE)

    def test_removed_and_reflowed(self):
        self.assertFalse(self._q().filter(field_key__in=list(NA.REMOVED)).exists())
        keys = list(self._q().filter(parent_field_key=NA.DECEASED)
                    .order_by('display_order').values_list('field_key', flat=True))
        self.assertEqual(keys, NA.ORDER)
        self.assertNotIn('card_span', self._q().get(field_key=NA.ADDRESS).field_config or {})
        # The Injured card keeps its Aadhaar and PAN
        self.assertTrue(self._q().filter(field_key__in=['rd_injured_aadhaar', 'rd_injured_pan']).count() == 2)

    def test_backwards_and_forwards_again(self):
        NA.backwards(django_apps, None)
        self.assertEqual(self._q().filter(field_key__in=list(NA.REMOVED)).count(), 2)
        self.assertEqual(self._q().get(field_key=NA.ADDRESS).field_config.get('card_span'), 3)
        NA.forwards(django_apps, None)
        NA.forwards(django_apps, None)   # idempotent
        self.assertFalse(self._q().filter(field_key__in=list(NA.REMOVED)).exists())


AO = importlib.import_module('apps.crimetab.migrations.0212_robbery_deceased_address_one_column')


class RobberyDeceasedAddressOneColumnTests(TestCase):
    """0212: the Deceased Address takes one column (beside Caste)."""

    def setUp(self):
        if not FieldTemplate.objects.filter(template_name=AO.TEMPLATE).exists():
            importlib.import_module(
                'apps.crimetab.migrations.0143_robbery_dacoity_extra_fields').forwards(django_apps, None)
        for m in ('0208_robbery_person_cards', '0209_robbery_postmortem_checkbox',
                  '0210_robbery_person_ticks_with_dates', '0211_robbery_deceased_no_aadhaar_pan'):
            importlib.import_module(f'apps.crimetab.migrations.{m}').forwards(django_apps, None)
        AO.forwards(django_apps, None)

    def _cfg(self):
        return FieldTemplateField.objects.get(
            template__template_name=AO.TEMPLATE, field_key=AO.ADDRESS).field_config or {}

    def test_one_column_and_back(self):
        self.assertEqual(self._cfg().get('card_span'), 1)
        AO.backwards(django_apps, None)
        self.assertNotIn('card_span', self._cfg())
        AO.forwards(django_apps, None)
        AO.forwards(django_apps, None)   # idempotent
        self.assertEqual(self._cfg().get('card_span'), 1)


NP = importlib.import_module('apps.crimetab.migrations.0213_robbery_injured_no_pan')


class RobberyInjuredNoPanTests(TestCase):
    """0213: the Injured Person card has no PAN (two lines of four)."""

    def setUp(self):
        if not FieldTemplate.objects.filter(template_name=NP.TEMPLATE).exists():
            importlib.import_module(
                'apps.crimetab.migrations.0143_robbery_dacoity_extra_fields').forwards(django_apps, None)
        for m in ('0208_robbery_person_cards', '0209_robbery_postmortem_checkbox',
                  '0210_robbery_person_ticks_with_dates', '0211_robbery_deceased_no_aadhaar_pan',
                  '0212_robbery_deceased_address_one_column'):
            importlib.import_module(f'apps.crimetab.migrations.{m}').forwards(django_apps, None)
        NP.forwards(django_apps, None)

    def _q(self):
        return FieldTemplateField.objects.filter(template__template_name=NP.TEMPLATE)

    def test_removed_and_back(self):
        self.assertFalse(self._q().filter(field_key=NP.PAN).exists())
        self.assertTrue(self._q().filter(field_key=NP.AADHAAR).exists())
        NP.backwards(django_apps, None)
        pan = self._q().get(field_key=NP.PAN)
        self.assertEqual(pan.parent_field_key, NP.INJURED)
        self.assertEqual(pan.display_order, self._q().get(field_key=NP.AADHAAR).display_order + 1)
        NP.forwards(django_apps, None)
        NP.forwards(django_apps, None)   # idempotent
        self.assertFalse(self._q().filter(field_key=NP.PAN).exists())
