from django.db import migrations

"""
Migration 0222: stolen items' Returned box: Returned to Owner + Other (type)
(data only)

Theft, Robbery / Dacoity and HBT stolen property lists show Recovered and
Returned as boxes in the item's line that drop down their details
(DynamicRepeatingGroupWidget). Returned drops down:
- Returned to Owner (the existing tick), now marked field_config return: true
- Other (type) (new text, return: true): who else it went to
Both stay part of the item's recovery (part: recovery). Optional.
On 2026-11-30 no case had a saved value for any recovery field of these
lists. Backwards removes Other (type) and the return mark. Idempotent.
"""

# template: (list key, section, Returned to Owner key, new Other key, Other order)
PLANS = {
    'Property / Theft Extra Template': (
        'theft_stolen_props', 'Stolen Property Details', 'theft_return_to_owner',
        'theft_returned_other', 2095),
    'Robbery / Dacoity Extra Fields': (
        'rd_stolen_props', 'Stolen Property List', 'rd_returned_to_owner',
        'rd_returned_other', 2045),
    'HBT Extra Fields': (
        'hbt_stolen_props', 'Stolen Property List', 'hbt_recovered_return_to_owner',
        'hbt_returned_other', 30),
}
OTHER_LABEL = 'Other (type)'
RETURN_CONFIG = {'part': 'recovery', 'return': True}


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for tmpl_name, (lst, section, owner_key, other_key, order) in PLANS.items():
        tmpl = FieldTemplate.objects.filter(template_name=tmpl_name).first()
        if tmpl is None:
            continue
        owner = FieldTemplateField.objects.filter(template=tmpl, field_key=owner_key).first()
        if owner is not None:
            owner.field_config = {**(owner.field_config or {}), **RETURN_CONFIG}
            owner.save(update_fields=['field_config'])
        f, _ = FieldTemplateField.objects.get_or_create(
            template=tmpl, field_key=other_key,
            defaults={'field_source': 'custom', 'field_type': 'text', 'is_required': False})
        f.field_label = OTHER_LABEL
        f.field_type = 'text'
        f.is_required = False
        f.section = section
        f.display_order = order
        f.parent_field_key = lst
        f.depends_on_field_key = f.depends_on_value = None
        f.options_source = None
        f.field_config = dict(RETURN_CONFIG)
        f.save()


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    for tmpl_name, (_lst, _sec, owner_key, other_key, _order) in PLANS.items():
        tmpl = FieldTemplate.objects.filter(template_name=tmpl_name).first()
        if tmpl is None:
            continue
        FieldTemplateField.objects.filter(template=tmpl, field_key=other_key).delete()
        owner = FieldTemplateField.objects.filter(template=tmpl, field_key=owner_key).first()
        if owner is not None and 'return' in (owner.field_config or {}):
            owner.field_config = {k: v for k, v in owner.field_config.items() if k != 'return'}
            owner.save(update_fields=['field_config'])


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0221_stolen_property_precious_metal_name'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
