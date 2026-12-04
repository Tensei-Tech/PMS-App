from django.db import migrations

"""
Migration 0257: N.C. Non Applicant opens with one card, four fields per line
(data only)

"NC Form" Non Applicant list (nc_non_applicants), after 0256:
- field_config start_with_one_row: a new N.C. shows the first Non Applicant
  card already open, instead of "No non applicant added yet" and an Add
  button (DynamicRepeatingGroupWidget).
- card_columns 4 (0256 set 3): four fields per line, two lines:
    Name | Age | Gender | Caste
    Profession | Mobile Number | Aadhaar Card Number | Address
  so Address (nc_na_address) takes one column (card_span 1, 0256 set 2).
The Complainant list keeps 0256's three per line. Only the layout changes;
no saved value moves.

Backwards puts 0256's layout back (three per line, Address two columns, no
open card). Idempotent.
"""

TEMPLATE = 'NC Form'
LIST = 'nc_non_applicants'
ADDRESS = 'nc_na_address'


def _update(f, **values):
    cfg = dict(f.field_config or {})
    for k, v in values.items():
        if v is None:
            cfg.pop(k, None)
        else:
            cfg[k] = v
    f.field_config = cfg
    f.save(update_fields=['field_config'])


def _apply(apps, forward):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    q = FieldTemplateField.objects.filter(template__template_name=TEMPLATE)
    for f in q.filter(field_key=LIST):
        _update(f, card_columns=4 if forward else 3,
                start_with_one_row=True if forward else None)
    for f in q.filter(field_key=ADDRESS):
        _update(f, card_span=1 if forward else 2)


def forwards(apps, schema_editor):
    _apply(apps, True)


def backwards(apps, schema_editor):
    _apply(apps, False)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0256_nc_person_cards'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
