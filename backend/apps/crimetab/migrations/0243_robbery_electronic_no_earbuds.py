import importlib

from django.db import migrations

"""
Migration 0243: the Robbery / Dacoity Mobile and Electronic Instrument item
picker no longer lists Earbuds (data only)

The name box picker (0231, five items since 0234) now offers Smartphone,
TV, Laptops and Smartwatches, then "Other (type)" (earbuds can be typed
there). On 2026-12-01 no case had "Earbuds" saved; one saved later would
show as typed. Backwards puts back 0234's five items. Idempotent.
"""

M0234 = importlib.import_module('apps.crimetab.migrations.0234_robbery_electronic_five_items')
ITEMS = ['Smartphone', 'TV', 'Laptops', 'Smartwatches']


def forwards(apps, schema_editor):
    M0234._set_items(apps, ITEMS)


def backwards(apps, schema_editor):
    M0234._set_items(apps, M0234.ITEMS)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0242_robbery_diamond_description'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
