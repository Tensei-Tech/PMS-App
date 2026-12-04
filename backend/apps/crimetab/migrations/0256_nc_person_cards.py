from django.db import migrations

"""
Migration 0256: N.C. Complainant and Non Applicant as compact person cards,
three fields per line (data only)

"NC Form": the Complainant (nc_complainants) and Non Applicant
(nc_non_applicants) lists get field_config card_columns = 3, as 0208 did for
Robbery / Dacoity: each person is a compact card (DynamicRepeatingGroupWidget)
with three fields per line (two on a phone), its Add button in the list's
heading:
  Name | Age | Gender
  Caste | Profession | Mobile Number
  Aadhaar Card Number | Address (two columns, field_config card_span 2)
Aadhaar now comes before Address (their display_order swap), so the address
ends the card and fills its last line.
Only the layout changes; no saved value moves.

Backwards removes card_columns and card_span and puts Address before Aadhaar
again. Idempotent.
"""

TEMPLATE = 'NC Form'
CARD_LISTS = ('nc_complainants', 'nc_non_applicants')
COLUMNS = 3
ADDRESS_SPAN = 2

# list: (address key, aadhaar key, address order, aadhaar order) as 0053 made
# them; forwards swaps the two orders
PERSON_FIELDS = {
    'nc_complainants': ('nc_cmp_address', 'nc_cmp_aadhaar', 57, 58),
    'nc_non_applicants': ('nc_na_address', 'nc_na_aadhaar', 67, 68),
}


def _set_config(f, key, value):
    cfg = dict(f.field_config or {})
    if value is None:
        cfg.pop(key, None)
    else:
        cfg[key] = value
    f.field_config = cfg
    f.save(update_fields=['field_config'])


def _apply(apps, forward):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    q = FieldTemplateField.objects.filter(template__template_name=TEMPLATE)
    for f in q.filter(field_key__in=CARD_LISTS):
        _set_config(f, 'card_columns', COLUMNS if forward else None)
    for address_key, aadhaar_key, address_order, aadhaar_order in PERSON_FIELDS.values():
        address = q.filter(field_key=address_key).first()
        aadhaar = q.filter(field_key=aadhaar_key).first()
        if address is not None:
            _set_config(address, 'card_span', ADDRESS_SPAN if forward else None)
        if address is not None and aadhaar is not None:
            # Forwards: Aadhaar first, then Address; backwards: as 0053
            address.display_order = aadhaar_order if forward else address_order
            aadhaar.display_order = address_order if forward else aadhaar_order
            address.save(update_fields=['display_order'])
            aadhaar.save(update_fields=['display_order'])


def forwards(apps, schema_editor):
    _apply(apps, True)


def backwards(apps, schema_editor):
    _apply(apps, False)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0255_attempt_to_murder_panchanama_ticks'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
