from django.db import migrations

"""
Migration 0245: the Robbery / Dacoity Cash total box reads "Total" (data
only)

rd_cash_total (shown on Cash items only) was labelled "1. Total Rupees or
Any Currency (e.g. ₹50,000 / USD 500)". It is now "Total (e.g. ₹50,000 /
USD 500)": the form shows "Total" over the box and keeps the example as the
grey hint inside it. Saved values are unchanged. Backwards puts the old
label back. Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
KEY = 'rd_cash_total'
OLD = '1. Total Rupees or Any Currency (e.g. ₹50,000 / USD 500)'
NEW = 'Total (e.g. ₹50,000 / USD 500)'


def _relabel(apps, label):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    FieldTemplateField.objects.filter(
        template__template_name=TEMPLATE, field_key=KEY).update(field_label=label)


def forwards(apps, schema_editor):
    _relabel(apps, NEW)


def backwards(apps, schema_editor):
    _relabel(apps, OLD)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0244_robbery_cash_name_label'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
