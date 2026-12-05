from django.db import migrations

"""
Migration 0261: Crime Against Women victim card redesigned (data only)

"CAW - Victims" of "Crime Against Women Extra Fields" (0115, 0258):
  - order: Name, Age, Gender, Religion, Caste, then Occupation, Mobile Number,
    Address;
  - Age: Major / Minor and the age in one box (18 or above is Major); Minor
    opens the POCSO form. Still saved as a plain number;
  - Religion: a dropdown that can also be typed in. Still saved as text;
  - Mobile -> Mobile Number, a "Taken" tick instead of the number.

No field is added or removed. Backwards puts everything back. Idempotent.
"""

TEMPLATE_NAME = 'Crime Against Women Extra Fields'
RELIGIONS = ['Hindu', 'Muslim', 'Christian', 'Sikh', 'Buddhist', 'Jain']

# Order of the card's fields before and after; they share the same
# display_order numbers, so the other tabs are not touched
_ORDERS = (
    ['name', 'age', 'gender', 'occupation', 'mobile', 'religion', 'caste', 'address'],
    ['name', 'age', 'gender', 'religion', 'caste', 'occupation', 'mobile', 'address'],
)
ORDERS = [[f'caw_victim_{k}' for k in order] for order in _ORDERS]

# field key: (values before, values after)
CHANGES = {
    'caw_victim_age': (
        {'field_config': None},
        {'field_config': {'adult_from': 18, 'minor_form': 'POCSO'}}),
    'caw_victim_religion': (
        {'field_config': None},
        {'field_config': {'choices': RELIGIONS}}),
    'caw_victim_mobile': (
        {'field_label': 'Mobile', 'field_type': 'mobile', 'field_config': None},
        {'field_label': 'Mobile Number', 'field_type': 'checkbox',
         'field_config': {'check_text': 'Taken'}}),
}


def _apply(apps, which):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for key, states in CHANGES.items():
        FieldTemplateField.objects.filter(
            template__template_name=TEMPLATE_NAME, field_key=key).update(**states[which])

    fields = {f.field_key: f for f in FieldTemplateField.objects.filter(
        template__template_name=TEMPLATE_NAME, field_key__in=ORDERS[which])}
    slots = sorted(f.display_order for f in fields.values())
    for key, order in zip([k for k in ORDERS[which] if k in fields], slots):
        FieldTemplateField.objects.filter(pk=fields[key].pk).update(display_order=order)


def forwards(apps, schema_editor):
    _apply(apps, 1)


def backwards(apps, schema_editor):
    _apply(apps, 0)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0260_caw_relation_to_accused_cards'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
