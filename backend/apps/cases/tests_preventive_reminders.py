import datetime
import importlib
import json

from django.test import TestCase
from django.utils import timezone

from apps.cases import preventive_reminders as R
from apps.cases.models import CaseRecord
from apps.core.tenancy import TenantContext
from apps.crimetab.models.dynamic_engine import ModuleSetting
from apps.crimetab.services import module_config
from apps.crimetab.tests.tadipar_settings import seed_tadipar_settings


class PreventiveReminderTests(TestCase):

    def setUp(self):
        seed_tadipar_settings()
        mig = importlib.import_module('apps.crimetab.migrations.0265_preventive_reminders')
        later = importlib.import_module('apps.crimetab.migrations.0266_preventive_reminder_io_name_keys')
        delivery = importlib.import_module('apps.crimetab.migrations.0267_preventive_reminders_delivery')
        ModuleSetting.objects.update_or_create(
            module_key='preventive', setting_key='reminder_config',
            defaults={'setting_value': json.dumps({**mig.REMINDER_CONFIG, 'io_name_keys': later.IO_NAME_KEYS,
                                                   **delivery.ADDED,
                                                   'visible_days': 30})})
        status = importlib.import_module('apps.crimetab.migrations.0269_preventive_status_config')
        badge = importlib.import_module('apps.crimetab.migrations.0270_preventive_status_badge')
        ModuleSetting.objects.update_or_create(
            module_key='preventive', setting_key='status_config',
            defaults={'setting_value': json.dumps({**status.STATUS_CONFIG, 'badge_statuses': ['in_progress']})})
        tabs = importlib.import_module('apps.crimetab.migrations.0272_preventive_list_tabs')
        ModuleSetting.objects.update_or_create(
            module_key='preventive', setting_key='list_tabs',
            defaults={'setting_value': json.dumps(tabs.LIST_TABS)})
        module_config.clear_cache()
        self.ctx = TenantContext('maharashtra')
        self.ctx.__enter__()

    def tearDown(self):
        self.ctx.__exit__(None, None, None)

    def _case(self, cid, days_old, extra=None):
        case = CaseRecord.objects.create(
            id=cid, case_number=f'CR/{cid}', station_name='T', module_key='preventive',
            sub_category='Preventive', assigned_officer_uid='officer-1', extra_fields=extra or {})
        CaseRecord.objects.filter(pk=case.pk).update(
            created_at=timezone.now() - datetime.timedelta(days=days_old))
        return CaseRecord.objects.get(pk=case.pk)

    def test_kind_follows_the_database_days(self):
        self.assertEqual(R.reminder_kind(15), 'milestone')
        self.assertEqual(R.reminder_kind(30), 'milestone')
        self.assertIsNone(R.reminder_kind(16))
        self.assertEqual(R.reminder_kind(31), 'daily')
        self.assertEqual(R.reminder_kind(90), 'daily')
        self.assertIsNone(R.reminder_kind(5))

    def test_scheduled_reminders_only_for_pending_cases(self):
        self._case('P15', 15)
        self._case('P16', 16)
        self._case('P40', 40)
        self._case('D15', 15, extra={'preventive_no': '12', 'preventive_date': '01/01/2026'})
        sent = R.send_due_reminders()
        from apps.users.models import NotificationRecord
        rows = NotificationRecord.objects.filter(category='preventive_reminder')
        self.assertEqual(sent, 2)
        self.assertEqual({r.registration_uid for r in rows}, {'CR/P15', 'CR/P40'})
        self.assertIn('Day 15 Milestone Reminder', rows.get(registration_uid='CR/P15').title)
        self.assertIn('Overdue Daily Reminder (40 days elapsed)', rows.get(registration_uid='CR/P40').title)
        self.assertEqual(rows.get(registration_uid='CR/P15').target_user_uid, 'officer-1')

    def test_a_second_run_the_same_day_adds_nothing(self):
        self._case('P15', 15)
        self.assertEqual(R.send_due_reminders(), 1)
        self.assertEqual(R.send_due_reminders(), 0)


class PreventiveRemindButtonTests(PreventiveReminderTests):
    """The list's Remind button: the officer is found by name in the case's station."""

    def _view(self, case_id, user):
        from rest_framework.test import APIRequestFactory, force_authenticate
        from apps.cases.views_preventive_reminder import PreventiveRemindView
        view = PreventiveRemindView.as_view()
        view.cls.permission_classes = []  # the permission check is not what is tested here
        request = APIRequestFactory().post(f'/api/preventive/{case_id}/remind/')
        force_authenticate(request, user=user)
        return view(request, case_id=case_id)

    def _user(self):
        from apps.users.models import OfficerProfile
        return OfficerProfile(uid='sender-1', name='Sender', station_name='T')

    def test_officer_is_found_by_name_in_the_cases_station(self):
        from apps.users.models import OfficerProfile
        OfficerProfile.objects.create(uid='io-7', name='Patil', station_name='T', email='io7@test.local')
        OfficerProfile.objects.create(uid='io-8', name='Patil', station_name='Other', email='io8@test.local')
        case = self._case('N1', 20)
        CaseRecord.objects.filter(pk=case.pk).update(assigned_officer='patil')
        self.assertEqual(R.officer_uids(CaseRecord.objects.get(pk=case.pk)), ['io-7'])

    def test_button_notifies_the_officer_of_a_pending_case(self):
        from apps.users.models import NotificationRecord
        case = self._case('B1', 20)
        response = self._view(case.pk, self._user())
        self.assertEqual(response.status_code, 201, response.data)
        self.assertIn('Reminder sent', response.data['message'])
        row = NotificationRecord.objects.get(registration_uid=f'CR/{case.pk}')
        self.assertEqual(row.target_user_uid, 'officer-1')
        self.assertIn('Reminder from Sender', row.body)

    def test_button_says_done_for_a_completed_case(self):
        case = self._case('B2', 20, extra={'preventive_no': '12', 'preventive_date': '01/01/2026'})
        response = self._view(case.pk, self._user())
        self.assertEqual(response.status_code, 400)
        self.assertIn('already completed', response.data['error'])

    def test_empty_section_is_not_a_preventive_no(self):
        case = self._case('B3', 20, extra={'istegasha': {'preventiveNo': '', 'preventiveDate': '26/10/2026'}})
        self.assertFalse(R.preventive_done(case))

    def test_edited_io_name_moves_the_reminder_to_that_officer_even_in_another_station(self):
        from apps.users.models import NotificationRecord, OfficerProfile
        OfficerProfile.objects.create(uid='io-w', name='wankhede', designation='PI',
                                      station_name='Other Station', email='w@test.local')
        case = self._case('E1', 20, extra={'io_name': 'wankhede'})
        CaseRecord.objects.filter(pk=case.pk).update(assigned_officer='DGP Maharashtra')
        case = CaseRecord.objects.get(pk=case.pk)
        self.assertEqual(R.io_name(case), 'wankhede')
        response = self._view(case.pk, self._user())
        self.assertEqual(response.status_code, 201, response.data)
        self.assertIn('wankhede', response.data['message'])
        row = NotificationRecord.objects.get(registration_uid=f'CR/{case.pk}')
        self.assertEqual((row.target_user_uid, row.target_station_name), ('io-w', 'Other Station'))

    def test_the_assigned_officer_is_used_when_the_io_name_is_empty(self):
        case = self._case('E2', 20)
        CaseRecord.objects.filter(pk=case.pk).update(assigned_officer='Someone')
        self.assertEqual(R.io_name(CaseRecord.objects.get(pk=case.pk)), 'Someone')


class PreventiveRemindersListTests(PreventiveRemindButtonTests):
    """The officer's notification screen reads their unread Preventive reminders."""

    def _get(self, view_cls, user, method='get'):
        from rest_framework.test import APIRequestFactory, force_authenticate
        view = view_cls.as_view()
        view.cls.permission_classes = []
        request = getattr(APIRequestFactory(), method)('/x/')
        force_authenticate(request, user=user)
        return view(request)

    def test_the_officer_sees_only_their_own_unread_preventive_reminders(self):
        from apps.cases.views_preventive_reminder import PreventiveRemindersSeenView, PreventiveRemindersView
        from apps.users.models import NotificationRecord, OfficerProfile
        case = self._case('L1', 20)
        self._view(case.pk, self._user())  # a reminder to 'officer-1'
        NotificationRecord.objects.create(
            target_user_uid='someone-else', category='preventive_reminder', title='t', body='b')
        NotificationRecord.objects.create(
            target_user_uid='officer-1', category='reminder', title='nafis', body='b')  # another module's row
        io = OfficerProfile(uid='officer-1', name='IO', station_name='T')
        response = self._get(PreventiveRemindersView, io)
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data['count'], 1)
        self.assertEqual(response.data['labels']['tab'], 'Preventive Reminders')
        self.assertEqual(response.data['poll_seconds'], 30)
        self.assertIn('Preventive Pending', response.data['results'][0]['title'])
        self.assertTrue(response.data['results'][0]['unread'])
        seen = self._get(PreventiveRemindersSeenView, io, method='post')
        self.assertEqual(seen.data['updated'], 1)
        # reading clears the bell only: the reminder stays listed while the case is pending
        after = self._get(PreventiveRemindersView, io)
        self.assertEqual(after.data['count'], 1)
        self.assertFalse(after.data['results'][0]['unread'])

    def test_one_line_per_case_and_it_leaves_when_the_case_is_completed(self):
        from apps.cases.views_preventive_reminder import PreventiveRemindersView
        from apps.users.models import OfficerProfile
        case = self._case('L2', 20)
        self._view(case.pk, self._user())
        self._view(case.pk, self._user())  # a second reminder of the same case
        io = OfficerProfile(uid='officer-1', name='IO', station_name='T')
        self.assertEqual(self._get(PreventiveRemindersView, io).data['count'], 1)
        CaseRecord.objects.filter(pk=case.pk).update(
            extra_fields={'preventive_no': '5', 'preventive_date': '02/01/2026'})
        self.assertEqual(self._get(PreventiveRemindersView, io).data['count'], 0)


class PreventiveStatusTests(PreventiveReminderTests):
    """Done when every accused has a preventive action, in progress when some have, else pending."""

    def _actions(self, *names):
        return [{'name': n, 'action': '151(3) CrPC/170 BNSS', 'action_date': '26/10/2026'} for n in names]

    def _status(self, extra):
        case = self._case(f'S{abs(hash(json.dumps(extra, sort_keys=True)))}', 20, extra=extra)
        return R.preventive_status(case)

    def test_three_accused_none_one_two_all(self):
        accused = [{'name': 'A'}, {'name': 'B'}, {'name': 'C'}]
        none = self._status({'accused': accused})
        one = self._status({'accused': accused, 'preventive_actions': self._actions('A')})
        two = self._status({'accused': accused, 'preventive_actions': self._actions('A', 'B')})
        every = self._status({'accused': accused, 'preventive_actions': self._actions('A', 'B', 'C')})
        self.assertEqual((none['key'], none['label'], none['applied'], none['total']), ('pending', 'Pending', 0, 3))
        self.assertEqual((one['key'], one['label'], one['applied']), ('in_progress', 'In Progress', 1))
        self.assertEqual((two['key'], two['applied'], two['total']), ('in_progress', 2, 3))
        self.assertEqual((every['key'], every['label']), ('done', 'Done'))

    def test_the_preventive_form_number_and_date_cover_its_listed_accused(self):
        listed = [{'name': 'A', 'actionType': 'Arrested'}, {'name': 'B', 'actionType': 'Notice Issued'}]
        self.assertEqual(self._status({'accusedList': listed})['key'], 'pending')
        done = self._status({'accusedList': listed, 'preventive_no': '9', 'preventive_date': '01/02/2026'})
        self.assertEqual((done['key'], done['applied'], done['total']), ('done', 2, 2))

    def test_no_named_accused_follows_an_action_entry_or_the_number_and_date(self):
        self.assertEqual(self._status({})['key'], 'pending')
        self.assertEqual(self._status({'preventive_actions': [{'action': '55 MPA'}]})['key'], 'done')
        self.assertEqual(self._status({'preventive_no': '1', 'preventive_date': '2/2/2026'})['key'], 'done')

    def test_the_reminder_stops_only_when_every_accused_is_done(self):
        accused = [{'name': 'A'}, {'name': 'B'}]
        partial = self._case('R1', 20, extra={'accused': accused, 'preventive_actions': self._actions('A')})
        self.assertFalse(R.preventive_done(partial))
        every = self._case('R2', 20, extra={'accused': accused, 'preventive_actions': self._actions('A', 'B')})
        self.assertTrue(R.preventive_done(every))


    def test_the_number_of_accused_without_an_action_is_the_badge_of_in_progress(self):
        accused = [{'name': 'A'}, {'name': 'B'}, {'name': 'C'}]
        one = self._status({'accused': accused, 'preventive_actions': self._actions('A')})
        self.assertEqual((one['key'], one['remaining'], one['badge']), ('in_progress', 2, 2))
        two = self._status({'accused': accused, 'preventive_actions': self._actions('A', 'B')})
        self.assertEqual(two['badge'], 1)
        self.assertIsNone(self._status({'accused': accused})['badge'])  # pending: no badge
        self.assertIsNone(self._status(
            {'accused': accused, 'preventive_actions': self._actions('A', 'B', 'C')})['badge'])

    def test_the_cases_own_number_and_date_do_not_cover_accused_it_has_entries_for(self):
        # 3 accused, an action entry for one of them, and the case's Preventive No. and Date filled
        extra = {'accused': [{'name': 'abc'}, {'name': 'sam'}, {'name': 'her'}],
                 'preventive_actions': self._actions('abc'),
                 'preventive_no': '33', 'preventive_date': '03/12/2026'}
        status = self._status(extra)
        self.assertEqual((status['key'], status['applied'], status['total']), ('in_progress', 1, 3))


class PreventiveListTabsTests(PreventiveReminderTests):
    """My Cases / All Cases / Other Preventive."""

    def _case_at(self, cid, station, module='preventive', uid='', io='', extra=None):
        case = CaseRecord.objects.create(
            id=cid, case_number=f'CR/{cid}', station_name=station, module_key=module,
            sub_category='Preventive', assigned_officer=io, assigned_officer_uid=uid,
            created_by='creator', extra_fields=extra if extra is not None else {'preventiveForm': {}})
        return case

    def _tabs(self, user):
        return {t['key']: set(t['case_ids']) for t in R.list_tab_case_ids(user)}

    def test_my_cases_all_cases_and_other_preventive(self):
        from apps.users.models import OfficerProfile
        me = OfficerProfile(uid='me-1', name='Wankhede', station_name='Station A')
        mine_by_uid = self._case_at('M1', 'Station A', uid='me-1')
        mine_by_io = self._case_at('M2', 'Station B', module='theft', io='wankhede')
        mine_by_answer = self._case_at('M3', 'Station B', module='theft',
                                       extra={'preventiveForm': {}, 'io_name': 'Wankhede'})
        other_user = self._case_at('X1', 'Station A', module='theft', uid='someone')
        elsewhere = self._case_at('X2', 'Station B', uid='someone')
        tabs = self._tabs(me)
        self.assertEqual(tabs['my_cases'], {mine_by_uid.pk, mine_by_io.pk, mine_by_answer.pk})
        # every Preventive case of the officer's station, whoever is on it
        self.assertEqual(tabs['all_cases'], {mine_by_uid.pk, other_user.pk})
        # only the cases added from the Preventive tab (a Preventive module case) of that station
        self.assertEqual(tabs['other_preventive'], {mine_by_uid.pk})
        self.assertNotIn(elsewhere.pk, tabs['all_cases'])

    def test_the_labels_come_from_the_database(self):
        from apps.users.models import OfficerProfile
        labels = [t['label'] for t in R.list_tab_case_ids(OfficerProfile(uid='u', name='n', station_name='s'))]
        self.assertEqual(labels, ['My Cases', 'All Cases', 'Other Preventive'])
