import importlib

from django.db import migrations
from django.db.models import Q

"""
Migration 0265: one set of person cards for Murder, Dacoity, Robbery, Riot and
Unlawful Assembly (data only)

New template "Injured and Deceased Persons" (answers kept in
case_extra_field_values), linked to the five tabs:
- Injured Details: the Injured Persons card of Robbery / Dacoity (0213); the
  A.D. form has none.
- Deceased Details, Post Mortem and FSL / CA: the A.D. form's cards (0250,
  0251). The last two are views (layout part_of) of the same deceased persons.

The cards these tabs had for the same things are hidden on them with
category_field_overrides. Their fields and saved answers stay: "Murder Section
Extra Fields" is also the form of IPC (A) 304, which keeps its cards. On
2026-12-04 the only saved answers were unticked boxes ("No") of five Murder cases.

The shared database had a short-lived "Riot Extra Fields" template (no saved
answers); it is unlinked here. Backwards removes the new template with its
answers and shows the old cards again. Idempotent.
"""

_each_schema = importlib.import_module(
    'apps.crimetab.migrations.0167_ad_yes_no_to_checkboxes')._each_schema

TEMPLATE_NAME = 'Injured and Deceased Persons'
OLD_RIOT_TEMPLATE = 'Riot Extra Fields'
CATEGORIES = {'101': 'Murder', '103': 'Dacoity', '104': 'Robbery',
              '106': 'Riot', '107': 'Unlawful Assembly'}
# template: its sections the new cards replace
REPLACED = {
    'Murder Section Extra Fields': ('Deceased Details', 'Post-Mortem & FSL'),
    'Robbery / Dacoity Extra Fields': ('Injured Person Details', 'Deceased Person Details'),
}

INJURED_GROUP = 'case_injured_persons'
DECEASED_GROUP = 'case_deceased_persons'
IDENTITY_KEY = 'case_deceased_identity'

# (key, label, type, options_source, depends on, its value, field_config)
INJURED_FIELDS = [
    ('case_injured_name', 'Name', 'text', None, None, None, {}),
    ('case_injured_age', 'Age', 'number', 'digits:3', None, None, {}),
    ('case_injured_gender', 'Gender', 'dropdown', '/api/options/gender/', None, None, {}),
    ('case_injured_mobile', 'Mobile', 'mobile', None, None, None, {}),
    ('case_injured_aadhaar', 'Aadhaar', 'aadhaar', None, None, None, {}),
    ('case_injured_died', 'Person Died?', 'checkbox', None,
     None, None, {'pairs_with': 'case_injured_death_datetime'}),
    ('case_injured_death_datetime', 'Date & Time of Death', 'datetime', None,
     'case_injured_died', 'Yes', {}),
    ('case_injured_inquest', 'Inquest Panchanama', 'checkbox', None,
     'case_injured_died', 'Yes', {'pairs_with': 'case_injured_inquest_datetime'}),
    ('case_injured_inquest_datetime', 'Inquest Panchanama Date & Time', 'datetime', None,
     'case_injured_inquest', 'Yes', {}),
    ('case_injured_exhumation', 'Exhumation Panchanama', 'checkbox', None,
     'case_injured_died', 'Yes', {'pairs_with': 'case_injured_exhumation_datetime'}),
    ('case_injured_exhumation_datetime', 'Exhumation Panchanama Date & Time', 'datetime', None,
     'case_injured_exhumation', 'Yes', {}),
]
DECEASED_FIELDS = [
    ('case_deceased_identity', 'Identity', 'radio', '/api/options/ad_deceased_identities/',
     None, None, {}),
    ('case_deceased_name', 'Name', 'text', None, 'case_deceased_identity', 'Known', {}),
    ('case_deceased_age', 'Age', 'number', 'digits:3', 'case_deceased_identity', 'Known', {}),
    ('case_deceased_gender', 'Gender', 'dropdown', '/api/options/gender/',
     'case_deceased_identity', 'Known', {}),
    ('case_deceased_occupation', 'Occupation', 'text', None,
     'case_deceased_identity', 'Known', {}),
    ('case_deceased_mobile', 'Mobile', 'mobile', None, 'case_deceased_identity', 'Known', {}),
    ('case_deceased_aadhaar', 'Aadhaar Card', 'aadhaar', None,
     'case_deceased_identity', 'Known', {}),
    ('case_deceased_religion', 'Religion', 'text', None, 'case_deceased_identity', 'Known', {}),
    ('case_deceased_caste', 'Caste', 'text', None, 'case_deceased_identity', 'Known', {}),
    ('case_deceased_pan', 'PAN', 'text', None, 'case_deceased_identity', 'Known', {}),
    ('case_unknown_approx_age', 'Approximate Age', 'number', 'digits:3',
     'case_deceased_identity', 'Unknown', {}),
    ('case_unknown_gender', 'Gender', 'dropdown', '/api/options/gender/',
     'case_deceased_identity', 'Unknown', {}),
    ('case_unknown_skin_colour', 'Skin Colour', 'text', None,
     'case_deceased_identity', 'Unknown', {}),
    ('case_unknown_height', 'Height', 'text', None, 'case_deceased_identity', 'Unknown', {}),
    ('case_unknown_identification_mark', 'Identification Mark', 'text', None,
     'case_deceased_identity', 'Unknown', {}),
    ('case_unknown_injury', 'Injury', 'text', None, 'case_deceased_identity', 'Unknown', {}),
    ('case_unknown_physical_description', 'Physical Description (Type)', 'textarea', None,
     'case_deceased_identity', 'Unknown', {}),
    ('case_shodh_patrika', 'Shodh Patrika', 'checkbox', None,
     'case_deceased_identity', 'Unknown', {}),
    ('case_gazette', 'Gazette', 'checkbox', None, 'case_deceased_identity', 'Unknown', {}),
    ('case_media_publication', 'Media Publication', 'checkbox', None,
     'case_deceased_identity', 'Unknown', {}),
    ('case_dna_sent_ca', 'DNA Sent to CA', 'checkbox', None,
     'case_deceased_identity', 'Unknown', {}),
    ('case_dna_report_received', 'DNA Report Received', 'checkbox', None,
     'case_deceased_identity', 'Unknown', {}),
    ('case_fingerprint_taken', 'Fingerprint Taken', 'checkbox', None,
     'case_deceased_identity', 'Unknown', {}),
    ('case_body_funeral_police', 'Body Funeral by Police', 'checkbox', None,
     'case_deceased_identity', 'Unknown', {}),
    ('case_body_funeral_relative', 'Body Funeral by Relative', 'checkbox', None,
     'case_deceased_identity', 'Unknown', {}),
    ('case_relative_name', 'Relative Name', 'text', None, 'case_body_funeral_relative', 'Yes', {}),
    ('case_relative_relation', 'Relation', 'text', None, 'case_body_funeral_relative', 'Yes', {}),
    ('case_relative_age', 'Relative Age', 'number', 'digits:3',
     'case_body_funeral_relative', 'Yes', {}),
    ('case_relative_gender', 'Relative Gender', 'dropdown', '/api/options/gender/',
     'case_body_funeral_relative', 'Yes', {}),
    ('case_relative_occupation', 'Relative Occupation', 'text', None,
     'case_body_funeral_relative', 'Yes', {}),
    ('case_relative_mobile', 'Relative Mobile Number', 'mobile', None,
     'case_body_funeral_relative', 'Yes', {}),
    ('case_relative_aadhaar', 'Relative Aadhaar Number', 'aadhaar', None,
     'case_body_funeral_relative', 'Yes', {}),
    ('case_relative_religion', 'Relative Religion', 'text', None,
     'case_body_funeral_relative', 'Yes', {}),
    ('case_relative_caste', 'Relative Caste', 'text', None,
     'case_body_funeral_relative', 'Yes', {}),
    ('case_postmortem', 'PM', 'checkbox', None,
     None, None, {'tab': 'Post Mortem', 'pairs_with': 'case_postmortem_date'}),
    ('case_postmortem_date', 'PM Date', 'date', None,
     'case_postmortem', 'Yes', {'tab': 'Post Mortem'}),
    ('case_pm_report', 'PM Report', 'checkbox', None,
     None, None, {'tab': 'Post Mortem', 'pairs_with': 'case_pm_report_date'}),
    ('case_pm_report_date', 'PM Report Date', 'date', None,
     'case_pm_report', 'Yes', {'tab': 'Post Mortem'}),
    ('case_preserve', 'Preserve', 'multi_select', '/api/options/ad_preserve_types/',
     None, None, {'tab': 'Post Mortem'}),
    ('case_preserve_other', 'Other Preserve (type)', 'text', None,
     'case_preserve', 'Other', {'tab': 'Post Mortem'}),
    ('case_fsl_ca_sent', 'FSL / CA Send', 'checkbox', None,
     None, None, {'tab': 'FSL / CA', 'pairs_with': 'case_fsl_ca_sent_date'}),
    ('case_fsl_ca_sent_date', 'FSL / CA Send Date', 'date', None,
     'case_fsl_ca_sent', 'Yes', {'tab': 'FSL / CA'}),
    ('case_seized_items', 'Seized Items', 'textarea', None,
     'case_fsl_ca_sent', 'Yes', {'tab': 'FSL / CA'}),
    ('case_cause_of_death', 'Cause of Death', 'dropdown', '/api/options/ad_death_causes/',
     None, None, {'tab': 'Post Mortem'}),
    ('case_cause_of_death_other', 'Other Cause (type)', 'text', None,
     'case_cause_of_death', 'Other', {'tab': 'Post Mortem'}),
]


def _view(tab):
    return {'layout': 'part_of', 'source': DECEASED_GROUP, 'part': tab,
            'title_field': 'case_deceased_name'}


def _rows():
    """(key, label, type, options, depends on, value, config, section, parent), in order."""
    def group(key, label, config, section):
        return key, label, 'repeating_group', None, None, None, config, section, None

    yield group(INJURED_GROUP, 'Injured Persons', {'card_columns': 4}, 'Injured Details')
    for row in INJURED_FIELDS:
        yield *row, 'Injured Details', INJURED_GROUP
    yield group(DECEASED_GROUP, 'Deceased Person', {
        'card_columns': 4,
        'start_with_one_row': True,
        'header_switch': {'field': IDENTITY_KEY, 'options': ['Known', 'Unknown']},
    }, 'Deceased Details')
    for row in DECEASED_FIELDS:
        yield *row, 'Deceased Details', DECEASED_GROUP
    yield group('case_pm_tab', 'Post Mortem', _view('Post Mortem'), 'Post Mortem')
    yield group('case_fsl_ca_tab', 'FSL / CA', _view('FSL / CA'), 'FSL / CA')


def _categories(apps):
    q = Q(category_code__in=CATEGORIES)
    for name in CATEGORIES.values():
        q |= Q(category_name__iexact=name)
    return apps.get_model('crimetab', 'CaseCategory').objects.filter(q)


def _replaced_keys(apps):
    q = Q()
    for template, sections in REPLACED.items():
        q |= Q(template__template_name=template, section__in=sections)
    return list(apps.get_model('crimetab', 'FieldTemplateField').objects.filter(q)
                .values_list('field_key', flat=True))


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    CategoryFieldTemplate = apps.get_model('crimetab', 'CategoryFieldTemplate')
    CategoryFieldOverride = apps.get_model('crimetab', 'CategoryFieldOverride')

    tmpl, _ = FieldTemplate.objects.update_or_create(
        template_name=TEMPLATE_NAME, defaults={'store_values_in_table': True})
    for i, (key, label, ftype, opts, dep, dep_value, config, section, parent) in enumerate(_rows()):
        FieldTemplateField.objects.update_or_create(
            template=tmpl, field_key=key,
            defaults={
                'field_label': label, 'field_source': 'custom', 'field_type': ftype,
                'is_required': False, 'section': section, 'display_order': 2010 + i * 10,
                'options_source': opts, 'parent_field_key': parent,
                'depends_on_field_key': dep, 'depends_on_value': dep_value,
                'field_config': config,
            },
        )

    CategoryFieldTemplate.objects.filter(template__template_name=OLD_RIOT_TEMPLATE).delete()
    replaced = _replaced_keys(apps)
    for cat in _categories(apps):
        CategoryFieldTemplate.objects.get_or_create(category=cat, template=tmpl)
        for key in replaced:
            CategoryFieldOverride.objects.update_or_create(
                category=cat, field_key=key, defaults={'is_visible': False})


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    CategoryFieldTemplate = apps.get_model('crimetab', 'CategoryFieldTemplate')
    CategoryFieldOverride = apps.get_model('crimetab', 'CategoryFieldOverride')
    CaseExtraFieldValue = apps.get_model('crimetab', 'CaseExtraFieldValue')

    CategoryFieldOverride.objects.filter(
        category__in=_categories(apps), field_key__in=_replaced_keys(apps)).delete()
    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return
    CategoryFieldTemplate.objects.filter(template=tmpl).delete()
    ids = list(FieldTemplateField.objects.filter(template=tmpl)
               .values_list('field_def_id', flat=True))
    if ids:
        _each_schema(schema_editor, lambda: CaseExtraFieldValue.objects.filter(
            field_def_id__in=ids).delete())
        # A plain delete would look for case_extra_field_values in the public
        # schema, where it does not exist, so the rows are deleted directly
        qs = FieldTemplateField.objects.filter(field_def_id__in=ids)
        qs._raw_delete(qs.db)
    tmpl.delete()


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Forwards deletes only the link rows of an unused form template. Backwards '
        'deletes the template this migration adds, with its saved answers; no other '
        'case data.'
    )

    dependencies = [
        ('crimetab', '0264_caw_dna_steps'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
