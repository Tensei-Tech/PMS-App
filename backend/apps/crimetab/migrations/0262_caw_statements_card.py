from django.db import migrations

"""
Migration 0262: Crime Against Women "Medical & Statements" card (data only)

"CAW - Medical & Statements" of "Crime Against Women Extra Fields" (0115):
  - the seven Yes / No fields are drawn with their label above one tick
    ("Taken" / "Done"), four per line. Still saved as Yes / No;
  - Counselling comes before 164 CrPC / 183 BNSS Statement;
  - Statement Taken by Lady Officer -> Lady Officer Statement;
  - Witness Examined and Statements of Parents / Relatives are hidden in every
    category that uses the template. The fields and their saved answers stay.

Backwards puts everything back. Idempotent.
"""

TEMPLATE_NAME = 'Crime Against Women Extra Fields'
HIDDEN = ['caw_witness_examined', 'caw_parents_statements']
CHECK_TEXT = {
    'caw_victim_medical': 'Done',
    'caw_accused_medical': 'Done',
    'caw_victim_statement': 'Taken',
    'caw_statement_by_lady_officer': 'Taken',
    'caw_cwc_statement': 'Taken',
    'caw_counselling': 'Done',
    'caw_164_statement': 'Taken',
}
LADY_OFFICER = 'caw_statement_by_lady_officer'
OLD_LABEL, NEW_LABEL = 'Statement Taken by Lady Officer', 'Lady Officer Statement'


def _apply(apps, label, check_text, first, second):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    fields = FieldTemplateField.objects.filter(template__template_name=TEMPLATE_NAME)
    for key, text in CHECK_TEXT.items():
        fields.filter(field_key=key).update(
            field_config={'check_text': text} if check_text else None)
    fields.filter(field_key=LADY_OFFICER).update(field_label=label)

    # The two fields share the same two display_order numbers
    pair = {f.field_key: f for f in fields.filter(field_key__in=[first, second])}
    if len(pair) == 2:
        slots = sorted(f.display_order for f in pair.values())
        for key, order in zip([first, second], slots):
            fields.filter(field_key=key).update(display_order=order)


def forwards(apps, schema_editor):
    CategoryFieldTemplate = apps.get_model('crimetab', 'CategoryFieldTemplate')
    CategoryFieldOverride = apps.get_model('crimetab', 'CategoryFieldOverride')
    _apply(apps, NEW_LABEL, True, 'caw_counselling', 'caw_164_statement')
    for category_id in CategoryFieldTemplate.objects.filter(
            template__template_name=TEMPLATE_NAME).values_list('category_id', flat=True):
        for key in HIDDEN:
            CategoryFieldOverride.objects.update_or_create(
                category_id=category_id, field_key=key, defaults={'is_visible': False})


def backwards(apps, schema_editor):
    CategoryFieldOverride = apps.get_model('crimetab', 'CategoryFieldOverride')
    _apply(apps, OLD_LABEL, False, 'caw_164_statement', 'caw_counselling')
    CategoryFieldOverride.objects.filter(field_key__in=HIDDEN, is_visible=False).delete()


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Forwards deletes nothing. Backwards deletes only the category_field_overrides '
        'rows that hide the two CAW fields, so they show again; no case data.'
    )

    dependencies = [
        ('crimetab', '0261_caw_victim_card_layout'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
