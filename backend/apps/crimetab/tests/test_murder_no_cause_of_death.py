"""Migrations 0279 / 0280: Murder, Dacoity and Robbery have no Cause of Death; Riot keeps it."""
import importlib

from django.apps import apps as django_apps
from django.test import TestCase

from apps.crimetab.models.groupings import CaseCategory
from apps.crimetab.services.dynamic_form_service import get_form_definition

cards = importlib.import_module('apps.crimetab.migrations.0265_person_cards_from_ad')
mig = importlib.import_module('apps.crimetab.migrations.0279_murder_no_cause_of_death')
mig2 = importlib.import_module('apps.crimetab.migrations.0280_dacoity_robbery_no_cause_of_death')


class MurderNoCauseOfDeathTests(TestCase):
    def setUp(self):
        def cat(code, name):
            return CaseCategory.objects.filter(category_code=code).first() or \
                CaseCategory.objects.create(category_name=name, category_code=code, display_order=1)

        self.murder = cat('101', 'Murder')
        self.dacoity = cat('103', 'Dacoity')
        self.robbery = cat('104', 'Robbery')
        self.riot = cat('106', 'Riot')
        cards.forwards(django_apps, None)  # links the person cards to both
        mig2.backwards(django_apps, None)  # start from before 0279
        mig.backwards(django_apps, None)

    def _keys(self, category):
        return {f['field_key'] for f in get_form_definition(category.pk)['fields']}

    def test_hidden_on_murder_only(self):
        self.assertTrue(set(mig.KEYS) <= self._keys(self.murder))
        mig.forwards(django_apps, None)
        mig.forwards(django_apps, None)  # idempotent
        murder = self._keys(self.murder)
        self.assertFalse(set(mig.KEYS) & murder)
        self.assertIn('case_postmortem', murder)  # the rest of the card stays
        self.assertTrue(set(mig.KEYS) <= self._keys(self.robbery))

    def test_0280_hides_it_on_dacoity_and_robbery_not_riot(self):
        mig2.forwards(django_apps, None)
        mig2.forwards(django_apps, None)  # idempotent
        for cat in (self.dacoity, self.robbery):
            keys = self._keys(cat)
            self.assertFalse(set(mig2.KEYS) & keys, cat.category_name)
            self.assertIn('case_postmortem', keys)
        self.assertTrue(set(mig2.KEYS) <= self._keys(self.riot))
        mig2.backwards(django_apps, None)
        self.assertTrue(set(mig2.KEYS) <= self._keys(self.robbery))

    def test_backwards_shows_it_again(self):
        mig.forwards(django_apps, None)
        mig.backwards(django_apps, None)
        self.assertTrue(set(mig.KEYS) <= self._keys(self.murder))
