from django.db import migrations

"""
Migration 0209: Robbery / Dacoity Deceased Person, Postmortem as a tick (data only)

On the Deceased Person card the line after Religion reads Caste, Postmortem,
Address (Address two columns wide):
- "Postmortem" (rd_postmortem) becomes a checkbox; a ticked box is saved as
  "Yes", so its date, time, report and viscera fields still open on it.
- Postmortem now comes before Address (display orders swapped: 2100 / 2101).
On 2026-11-27 no case had any saved value for the Robbery / Dacoity template.

Backwards puts the radio and the old order back. Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
POSTMORTEM, ADDRESS = 'rd_postmortem', 'rd_deceased_address'
YES_NO = '/api/options/yes_no/'
ORDER_AFTER = {POSTMORTEM: 2100, ADDRESS: 2101}
ORDER_BEFORE = {ADDRESS: 2100, POSTMORTEM: 2101}


def _set(apps, field_type, options, orders):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    q = FieldTemplateField.objects.filter(template__template_name=TEMPLATE)
    q.filter(field_key=POSTMORTEM).update(field_type=field_type, options_source=options)
    for key, order in orders.items():
        q.filter(field_key=key).update(display_order=order)


def forwards(apps, schema_editor):
    _set(apps, 'checkbox', None, ORDER_AFTER)


def backwards(apps, schema_editor):
    _set(apps, 'radio', YES_NO, ORDER_BEFORE)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0208_robbery_person_cards'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
