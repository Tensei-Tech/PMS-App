import importlib

from django.db import migrations

"""
Migration 0219: Murder "Deceased Details" is a list of deceased persons,
each Known or Unknown (data only)

"Murder Section Extra Fields" (0114):
- New list murder_deceased_persons ("Deceased Persons"): one card per dead
  person (Add / Remove), field_config card_columns 4 (four fields per line,
  DynamicRepeatingGroupWidget person cards) and header_switch: the card's
  heading holds a small Known | Unknown switch (murder_deceased_identity,
  Known for a new card).
- Known: the nine deceased fields (name, gender, occupation, mobile,
  Aadhaar, PAN, religion, caste, address) move into the card and show on
  Known; labels lose "Deceased " (the card names the person).
- Unknown (new, as in the A.D. form): Approximate Age, Gender, Skin Colour,
  Height, Identification Mark, Injury, Physical Description (Type) and the
  ticks Shodh Patrika, Gazette, Media Publication, DNA Sent to CA,
  DNA Report Received, Fingerprint Taken, Body Funeral by Police,
  Body Funeral by Relative. They show on Unknown.
Everything optional. On 2026-11-30 no case had a saved value for any Murder
deceased field. Backwards removes the list and the Unknown fields and puts
the nine fields back as 0114 made them. Idempotent.
"""

M0114 = importlib.import_module('apps.crimetab.migrations.0114_murder_extra_fields')

TEMPLATE_NAME = M0114.TEMPLATE_NAME     # 'Murder Section Extra Fields'
SECTION = M0114.DECEASED                # 'Deceased Details'
GROUP_KEY = 'murder_deceased_persons'
GROUP_LABEL = 'Deceased Persons'
IDENTITY_KEY = 'murder_deceased_identity'
KNOWN, UNKNOWN = 'Known', 'Unknown'
IDENTITY_OPTIONS = '/api/options/ad_deceased_identities/'   # Known / Unknown (0125)
GENDER = '/api/options/gender/'
GROUP_CONFIG = {
    'card_columns': 4,
    'start_with_one_row': True,
    'header_switch': {'field': IDENTITY_KEY, 'options': [KNOWN, UNKNOWN]},
}

# key: new label (the nine 0114 fields, shown on Known)
KNOWN_LABELS = {
    'murder_deceased_name': 'Name',
    'murder_deceased_gender': 'Gender',
    'murder_deceased_occupation': 'Occupation',
    'murder_deceased_mobile': 'Mobile',
    'murder_deceased_aadhaar': 'Aadhaar',
    'murder_deceased_pan': 'PAN',
    'murder_deceased_religion': 'Religion',
    'murder_deceased_caste': 'Caste',
    'murder_deceased_address': 'Address',
}
# (label, key, type, options_source), shown on Unknown
UNKNOWN_FIELDS = [
    ('Approximate Age', 'murder_unknown_approx_age', 'number', 'digits:3'),
    ('Gender', 'murder_unknown_gender', 'dropdown', GENDER),
    ('Skin Colour', 'murder_unknown_skin_colour', 'text', None),
    ('Height', 'murder_unknown_height', 'text', None),
    ('Identification Mark', 'murder_unknown_identification_mark', 'text', None),
    ('Injury', 'murder_unknown_injury', 'text', None),
    ('Physical Description (Type)', 'murder_unknown_physical_description', 'textarea', None),
    ('Shodh Patrika', 'murder_shodh_patrika', 'checkbox', None),
    ('Gazette', 'murder_gazette', 'checkbox', None),
    ('Media Publication', 'murder_media_publication', 'checkbox', None),
    ('DNA Sent to CA', 'murder_dna_sent_ca', 'checkbox', None),
    ('DNA Report Received', 'murder_dna_report_received', 'checkbox', None),
    ('Fingerprint Taken', 'murder_fingerprint_taken', 'checkbox', None),
    ('Body Funeral by Police', 'murder_body_funeral_police', 'checkbox', None),
    ('Body Funeral by Relative', 'murder_body_funeral_relative', 'checkbox', None),
]
GROUP_ORDER = 5
NEW_KEYS = [GROUP_KEY, IDENTITY_KEY] + [k for _, k, _, _ in UNKNOWN_FIELDS]


def _upsert(FieldTemplateField, tmpl, key, **values):
    f, _ = FieldTemplateField.objects.get_or_create(
        template=tmpl, field_key=key,
        defaults={'field_source': 'custom', 'is_required': False, **values})
    for k, v in values.items():
        setattr(f, k, v)
    f.is_required = False
    f.save()


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return

    _upsert(FieldTemplateField, tmpl, GROUP_KEY,
            field_label=GROUP_LABEL, field_type='repeating_group', section=SECTION,
            display_order=GROUP_ORDER, options_source=None, parent_field_key=None,
            depends_on_field_key=None, depends_on_value=None, field_config=dict(GROUP_CONFIG))
    _upsert(FieldTemplateField, tmpl, IDENTITY_KEY,
            field_label='Identity', field_type='radio', section=SECTION,
            display_order=GROUP_ORDER + 1, options_source=IDENTITY_OPTIONS,
            parent_field_key=GROUP_KEY, depends_on_field_key=None, depends_on_value=None,
            field_config={})

    for key, label in KNOWN_LABELS.items():
        f = FieldTemplateField.objects.filter(template=tmpl, field_key=key).first()
        if f is None:
            continue
        f.field_label = label
        f.parent_field_key = GROUP_KEY
        f.section = SECTION
        f.depends_on_field_key, f.depends_on_value = IDENTITY_KEY, KNOWN
        f.save()

    first = 100
    for i, (label, key, ftype, opts) in enumerate(UNKNOWN_FIELDS):
        _upsert(FieldTemplateField, tmpl, key,
                field_label=label, field_type=ftype, section=SECTION,
                display_order=first + i, options_source=opts, parent_field_key=GROUP_KEY,
                depends_on_field_key=IDENTITY_KEY, depends_on_value=UNKNOWN, field_config={})


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return
    FieldTemplateField.objects.filter(template=tmpl, field_key__in=NEW_KEYS).delete()
    before = {key: (label, section) for label, key, _t, section, *_rest in M0114.FIELDS}
    for key in KNOWN_LABELS:
        f = FieldTemplateField.objects.filter(template=tmpl, field_key=key).first()
        if f is None:
            continue
        f.field_label, f.section = before[key]
        f.parent_field_key = None
        f.depends_on_field_key = f.depends_on_value = None
        f.save()


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Moves the nine Murder deceased fields into a new list and adds Unknown fields; '
        'on 2026-11-30 no case had a saved value for any of them. Backwards removes the '
        'list and the new fields and puts the nine back as 0114 made them.'
    )

    dependencies = [
        ('crimetab', '0218_vehicle_theft_labels_unnumbered'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
