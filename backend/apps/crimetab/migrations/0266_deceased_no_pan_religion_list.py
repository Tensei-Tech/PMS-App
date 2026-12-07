from django.db import migrations

"""
Migration 0266: Deceased Person card without PAN, Religion from a list,
"Physical Description" label (data only)

On both Deceased Person cards (Known): the one on Murder, Dacoity, Robbery,
Riot and Unlawful Assembly ("Injured and Deceased Persons", 0265) and the
A.D. one ("AD Form Fields"):
- PAN is removed. On 2026-12-05 no case had a saved PAN on either card.
- Religion is picked from Hindu, Muslim, Christian, Sikh, Buddhist, Jain,
  Other (it can still be typed), like the CAW victim card (0261).

"Physical Description (Type)" (Unknown deceased) is renamed "Physical
Description" on those two cards and on the old Murder card (still used by
IPC (A) 304).

Backwards recreates PAN as it was, makes Religion plain text again and puts
back the old label.
Idempotent.
"""

RELIGIONS = ['Hindu', 'Muslim', 'Christian', 'Sikh', 'Buddhist', 'Jain', 'Other']

# template: PAN field as it was (for backwards), Religion field
CARDS = {
    'Injured and Deceased Persons': {
        'pan': {'field_key': 'case_deceased_pan', 'display_order': 2230,
                'depends_on_field_key': 'case_deceased_identity',
                'parent_field_key': 'case_deceased_persons', 'field_config': {}},
        'religion': 'case_deceased_religion',
    },
    'AD Form Fields': {
        'pan': {'field_key': 'ad_deceased_pan', 'display_order': 119,
                'depends_on_field_key': 'ad_deceased_identity',
                'parent_field_key': 'ad_persons',
                'field_config': {'card': 'Deceased & Inquiry Details'}},
        'religion': 'ad_deceased_religion',
    },
}

OLD_LABEL = 'Physical Description (Type)'
NEW_LABEL = 'Physical Description'
PHYSICAL_DESCRIPTION_KEYS = [
    'case_unknown_physical_description',
    'ad_unknown_physical_description',
    'murder_unknown_physical_description',
]


def _label(F, old, new):
    F.objects.filter(field_key__in=PHYSICAL_DESCRIPTION_KEYS, field_label=old).update(field_label=new)


def _religion(F, template, key, choices):
    f = F.objects.filter(template__template_name=template, field_key=key).first()
    if f is None:
        return
    cfg = dict(f.field_config or {})
    if choices:
        cfg['choices'] = choices
    else:
        cfg.pop('choices', None)
    f.field_config = cfg
    f.save(update_fields=['field_config'])


def forwards(apps, schema_editor):
    F = apps.get_model('crimetab', 'FieldTemplateField')
    for template, card in CARDS.items():
        F.objects.filter(template__template_name=template,
                         field_key=card['pan']['field_key']).delete()
        _religion(F, template, card['religion'], RELIGIONS)
    _label(F, OLD_LABEL, NEW_LABEL)


def backwards(apps, schema_editor):
    F = apps.get_model('crimetab', 'FieldTemplateField')
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    _label(F, NEW_LABEL, OLD_LABEL)
    for template, card in CARDS.items():
        _religion(F, template, card['religion'], None)
        tmpl = FieldTemplate.objects.filter(template_name=template).first()
        if tmpl is None:
            continue
        pan = dict(card['pan'])
        F.objects.get_or_create(
            template=tmpl, field_key=pan.pop('field_key'),
            defaults={'field_label': 'PAN', 'field_source': 'custom', 'field_type': 'text',
                      'is_required': False, 'section': 'Deceased Details',
                      'depends_on_value': 'Known', **pan},
        )


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Deletes two form-config rows (case_deceased_pan, ad_deceased_pan); on 2026-12-05 '
        'no case had a saved value for either on the shared DB. Backwards recreates them.'
    )

    dependencies = [
        ('crimetab', '0265_person_cards_from_ad'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
