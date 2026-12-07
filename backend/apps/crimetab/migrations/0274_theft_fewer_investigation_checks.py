from django.db import migrations

"""
Migration 0274: Theft Investigation Details without Witness Examined, Social
Media Checked and Bank Account Checked (data only)

The three yes / no questions are removed from the Theft form; the other three
(Toll Plaza, FASTag, ANPR) stay and are numbered 1 to 3. No case had a saved
answer in them on 2026-12-05. Backwards puts them back as they were.
Idempotent.
"""

TEMPLATE = 'Property / Theft Extra Template'
SECTION = 'Theft Investigation Details'


def _row(label, key, order):
    return {'field_label': label, 'field_key': key, 'field_source': 'custom',
            'field_type': 'radio', 'is_required': False, 'section': SECTION,
            'display_order': order, 'depends_on_field_key': None, 'depends_on_value': None,
            'options_source': '/api/options/yes_no/', 'parent_field_key': None,
            'field_config': None}


REMOVED = [
    _row('1. Witness Examined', 'theft_witness_examined', 2082),
    _row('2. Social Media Checked', 'theft_social_media_checked', 2083),
    _row('3. Bank Account Checked', 'theft_bank_account_checked', 2084),
]
# key: (label before, label after)
RENUMBERED = {
    'theft_toll_plaza_checked': ('4. Toll Plaza Data Checked', '1. Toll Plaza Data Checked'),
    'theft_fastag_checked': ('5. FASTag Data Checked', '2. FASTag Data Checked'),
    'theft_anpr_checked': ('6. ANPR Data Checked', '3. ANPR Data Checked'),
}


def _fields(apps):
    F = apps.get_model('crimetab', 'FieldTemplateField')
    return F.objects.filter(template__template_name=TEMPLATE)


def forwards(apps, schema_editor):
    _fields(apps).filter(field_key__in=[r['field_key'] for r in REMOVED]).delete()
    for key, (_, after) in RENUMBERED.items():
        _fields(apps).filter(field_key=key).update(field_label=after)


def backwards(apps, schema_editor):
    T = apps.get_model('crimetab', 'FieldTemplate')
    F = apps.get_model('crimetab', 'FieldTemplateField')
    tmpl = T.objects.filter(template_name=TEMPLATE).first()
    if tmpl is None:
        return
    for row in REMOVED:
        row = dict(row)
        F.objects.update_or_create(template=tmpl, field_key=row.pop('field_key'), defaults=row)
    for key, (before, _) in RENUMBERED.items():
        _fields(apps).filter(field_key=key).update(field_label=before)


class Migration(migrations.Migration):

    reviewed_dangerous = (
        "Deletes Theft's Witness Examined, Social Media Checked and Bank Account Checked "
        'fields; no case had a saved answer in them on 2026-12-05. Backwards recreates them.'
    )

    dependencies = [
        ('crimetab', '0273_merge_theft_hbt_and_assault'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
