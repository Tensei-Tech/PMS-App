from django.db import migrations

"""
Migration 0277: Victim Details opens on Victim #1, with Address (data only)

"Cheating Extra Fields" (Cheating, Coin, Extortion):
- Victim Details: the "Victim (how many victims were there)" count box is
  removed. Victims start with one card open (field_config start_with_one_row)
  and the Add button is a filled navy "+ Add Victim" (add_style "filled").
  Every card, the first too, can be deleted.
- Each victim gets Address; Name, Age, Gender and Address sit on one line
  (field_config one_line).
- Type of Cheating: the "1. / 2. / 3." numbers are taken off the labels.
No case had a saved Cheating answer on 2026-12-05. Backwards puts all of it
back. Idempotent.
"""

TEMPLATE = 'Cheating Extra Fields'
SECTION = 'Victim Details'
GROUP = 'cheating_victims'
GROUP_CONFIG = {'start_with_one_row': True, 'add_style': 'filled', 'one_line': True}

COUNT = {
    'field_label': 'Victim (how many victims were there)', 'field_source': 'custom',
    'field_type': 'number', 'is_required': False, 'section': SECTION,
    'display_order': 2100, 'depends_on_field_key': None, 'depends_on_value': None,
    'options_source': 'stepper', 'parent_field_key': '', 'field_config': None,
}
ADDRESS = {
    'field_label': 'Address', 'field_source': 'custom', 'field_type': 'text',
    'is_required': False, 'section': SECTION, 'display_order': 2114,
    'depends_on_field_key': None, 'depends_on_value': None, 'options_source': None,
    'parent_field_key': GROUP, 'field_config': None,
}
# key: (old label, new label)
LABELS = {
    'cheating_mode': ('1. Mode of Cheating', 'Mode of Cheating'),
    'cheating_fraud_nature': ('2. Nature of Fraud', 'Nature of Fraud'),
    'cheating_total_value': ('3. Total Value (₹)', 'Total Value (₹)'),
}


def _fields(apps):
    F = apps.get_model('crimetab', 'FieldTemplateField')
    return F.objects.filter(template__template_name=TEMPLATE)


def forwards(apps, schema_editor):
    T = apps.get_model('crimetab', 'FieldTemplate')
    F = apps.get_model('crimetab', 'FieldTemplateField')
    tmpl = T.objects.filter(template_name=TEMPLATE).first()
    if tmpl is None:
        return
    _fields(apps).filter(field_key='cheating_victim_count').delete()
    F.objects.update_or_create(template=tmpl, field_key='cheating_victim_address',
                               defaults=ADDRESS)
    _fields(apps).filter(field_key=GROUP).update(field_config=GROUP_CONFIG)
    for key, (_, new) in LABELS.items():
        _fields(apps).filter(field_key=key).update(field_label=new)


def backwards(apps, schema_editor):
    T = apps.get_model('crimetab', 'FieldTemplate')
    F = apps.get_model('crimetab', 'FieldTemplateField')
    tmpl = T.objects.filter(template_name=TEMPLATE).first()
    if tmpl is None:
        return
    _fields(apps).filter(field_key='cheating_victim_address').delete()
    F.objects.update_or_create(template=tmpl, field_key='cheating_victim_count',
                               defaults=COUNT)
    _fields(apps).filter(field_key=GROUP).update(field_config=None)
    for key, (old, _) in LABELS.items():
        _fields(apps).filter(field_key=key).update(field_label=old)


class Migration(migrations.Migration):

    reviewed_dangerous = (
        "Deletes Cheating's victim count field (backwards: the victim Address field); "
        'no case had a saved Cheating answer on 2026-12-05. Backwards recreates it.'
    )

    dependencies = [
        ('crimetab', '0276_cheating_mode_and_nature_of_fraud'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
