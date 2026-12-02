from django.db import migrations

"""
Migration 0212: Robbery / Dacoity Deceased Person Address in one column (data only)

The card shows four fields per line, in three lines: Name, Age, Gender, Mobile /
Occupation, Religion, Caste, Address / Postmortem, Report Sent, Viscera Sent to
FSL, FSL Report Received. A multi-line field such as Address is drawn two columns
wide on a person card unless field_config card_span says otherwise, which pushed
Address onto a line of its own (and the ticks onto a fourth line). card_span 1
keeps it beside Caste.

Backwards removes card_span again. Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
ADDRESS = 'rd_deceased_address'


def _set_span(apps, span):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    f = FieldTemplateField.objects.filter(
        template__template_name=TEMPLATE, field_key=ADDRESS).first()
    if f is None:
        return
    cfg = dict(f.field_config or {})
    if span is None:
        cfg.pop('card_span', None)
    else:
        cfg['card_span'] = span
    f.field_config = cfg
    f.save(update_fields=['field_config'])


def forwards(apps, schema_editor):
    _set_span(apps, 1)


def backwards(apps, schema_editor):
    _set_span(apps, None)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0211_robbery_deceased_no_aadhaar_pan'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
