import json

from django.db import migrations

"""
Migration 0261: Preventive texts, values and table mapping move from code to the database (data only)

module_settings rows:

  preventive / config            gets the keys the app reads for its screens:
      texts, labels, hints       every label, hint, button and message of the form, the
                                 form screen and the record view ({name} marks a part
                                 the app fills in)
      values                     the words the form's logic compares with (yes, no, other ...)
      tones                      which option is drawn as a danger / warning / success choice
      known_field_keys           template fields the form draws itself
      section_titles(_marathi)   card titles
      form_key                   the key the form document is saved under
      defaults                   + record_priority, record_status
  preventive / table_mapping     which modules are Preventive, how the form document maps to
                                 preventive_records / preventive_action_items
  cases / no_accused_modules     modules whose records have no accused to trace (Undetected
                                 and the comparison leave them out)

The values are what the code held until now. Existing keys of the config row are kept
(only the keys below are set). Backwards removes the added keys and the two rows.
Idempotent.
"""

TEXTS = {
    'save_bar_unsaved': 'All changes unsaved',
    'save_bar_saved': 'Saved',
    'form_cleared': 'Form cleared',
    'draft_saved': 'Draft saved locally',
    'loading_title': 'Loading Preventive form definition from server...',
    'loading_subtitle': 'Fetching statutory sections, legal provisions, and template configuration',
    'load_failed_title': 'Form Definition Load Failed',
    'load_failed_message': 'Failed to retrieve Preventive form definition from backend database.',
    'load_failed_error': 'Error loading Preventive form definition: {error}',
    'empty_title': 'No Form Definition Available',
    'empty_message': 'The server returned an empty form definition for the Preventive module.',
    'retry': 'Retry',
    'refresh': 'Refresh',
    'clear': 'Clear',
    'save_draft': 'Save Draft',
    'generate_pdf': 'Generate Preventive Form PDF',
    'acts_load_error': 'Error: Failed to load acts and sections from server.',
    'no_matching_sections': 'No matching sections found for "{query}". You can type in custom sections below.',
    'add_accused': '+ Add Accused',
    'accused_n': 'Accused {n}',
    'remove_accused': 'Remove Accused',
    'expand': 'Expand',
    'collapse': 'Collapse',
    'fields_count': '{count} fields',
    'field_count_one': '{count} field',
    'accused_count': '{count} accused',
    'accused_count_one': '{count} accused',
    # form screen
    'screen_title_new': 'New Preventive Entry',
    'screen_title_edit': 'Edit Preventive Entry',
    'screen_title_view': 'View Preventive Entry',
    'screen_subtitle': 'Preventative Action · Istegasha Record (प्रतिबंधक कारवाई / इस्तेगाशा नोंद)',
    'badge': 'Preventive',
    'cancel': 'Cancel',
    'pdf_preview': 'PDF Preview',
    'saving': 'Saving...',
    'save_record': 'Done / Save Record',
    'update_record': 'Update Record',
    'saved_new': 'Preventive record registered successfully!',
    'saved_edit': 'Preventive record updated successfully!',
    'save_failed': 'Failed to save record: {error}',
    'pdf_title': 'Preventive Report - {crime_no}',
    'pdf_subtitle': 'Preventive Action Report',
    'pdf_downloading': 'Downloading Preventive Report PDF...',
    'pdf_preview_failed': 'Failed to open PDF preview: {error}',
    'pdf_failed': 'Failed to generate PDF: {error}',
    'record_title_crime': 'Crime #{crime_no} (Prev No: {prev_no})',
    'record_title_prev': 'Preventive Action #{prev_no}',
    'record_title_with_crime': '{accused} (Crime: {crime_no})',
    'record_description': 'Preventive / Istegasha: {prev_no} | Category: {category} | Action: {action}',
    'empty_value': '—',
    'need_crime_or_prev_no': 'Please enter Crime No. / FIR No. / NC No. or Preventive No.',
    'no_station': 'No valid police station assigned to the current user or session. '
                  'Please select or switch to a police station before saving.',
    # record view screen
    'view_title': 'Preventive Record Detail',
    'view_export_pdf': 'Export PDF',
    'view_edit': 'Edit Entry',
    'view_crime_no': 'Crime No. / FIR No. / NC no.',
    'view_reg_date': 'Arrest Date',
    'view_crime_category': 'Crime Category',
    'view_case_status': 'Case Status',
    'view_section_case': 'Case & Crime Reference',
    'view_section_sections': 'Sections (BNS / Other Acts)',
    'view_section_accused': 'Accused Name(s) & Action Status',
    'view_section_istegasha': 'Preventive & Istegasha Details',
    'view_section_remarks': 'Remarks / Action Summary',
    'view_primary_act': 'Primary Act',
    'view_other_sections': 'Other Acts / Custom Sections',
    'view_accused_names': 'Accused Name(s)',
    'view_prev_section_act': 'Preventive Section Act / प्रतिबंधक कलम कायदा',
    'view_prev_no': 'Preventive No. / इस्तेगाशा नंबर',
    'view_prev_date': 'Date of Preventive',
    'view_outward_no': 'Outward Number',
    'view_io': 'Investigating Officer (IO)',
    'view_action_summary': 'Action Summary / Order Details',
    'view_risk_flag': 'Risk Flag: ',
    'view_action_status': 'Action Status: ',
    'view_applied_sections': 'Applied Sections',
    'view_accused_n': 'Accused {n}',
    'view_action': 'Action / Status',
    'view_bond_yn': 'Bond Taken (Y/N)',
    'view_bond_taken': 'Bond Taken: {value}',
    'view_bond_details': 'Bond Details: {value}',
}

LABELS = {
    'crime_no': 'Crime No. / FIR No. / NC no. *',
    'reg_date': 'Arrest Date (अटक तारीख) *',
    'crime_category': 'Crime Category (गुन्ह्याचा प्रकार) *',
    'case_status': 'Case Status (खटल्याची स्थिती)',
    'custom_category': 'Specify Other Category',
    'select_act': 'Select Act / कायदे निवडा',
    'search_sections': 'Search Sections in {act}',
    'selected_sections': 'Selected Sections:',
    'other_sections': 'Other Acts / Custom Sections (इतर कलमे)',
    'preventive_section_act': 'Preventive Section Act (प्रतिबंधक कलम / कायदा) *',
    'has_preventive_no': 'Has Prev No.? *',
    'preventive_no': 'Preventive No. / इस्तेगाशा नंबर *',
    'custom_preventive_section_act': 'Specify Preventive Section Act (इतर प्रतिबंधक कलम / कायदा) *',
    'preventive_date': 'Date of Preventive (प्रतिबंधक तारीख) *',
    'outward_no': 'Outward Number (जावक क्रमांक)',
    'io_name': 'Investigating Officer (IO) / अमलदार',
    'risk_flag': 'Risk Flag (जोखीम वर्ग)',
    'action_status': 'Preventive Action Status (कारवाई स्थिती)',
    'remarks': 'Remarks / Action Summary (तपशील व टिप्पण्या)',
    'accused_name': 'Accused Name (आरोपीचे नाव) *',
    'accused_action': 'Action / Status',
    'bond_taken': 'Bond Taken (जामीन/बंधपत्र)',
    'bond_details': 'Bond Amount / Surety Details',
    'required_mark': ' *',
}

HINTS = {
    'crime_no': 'e.g. 142/2026 or NC 88/2026',
    'custom_category': 'Enter crime category',
    'search_sections': 'Type section number or name to filter (e.g. 100, 303, hurt)...',
    'other_sections': 'e.g. Sec 110/117 BNSS, Sec 107 CrPC, Sec 56/57 MP Act',
    'preventive_no': 'e.g. IST/04/2026 or Prev No. 12',
    'custom_preventive_section_act': 'Enter custom section act e.g. 107 CrPC',
    'outward_no': 'e.g. OW/PS/452/2026',
    'io_name': 'e.g. PSI Patil / ASI Deshmukh',
    'remarks': 'Enter preventive order details, court hearing or bond conditions...',
    'accused_name': 'Enter full name of accused {n}',
    'bond_details': 'e.g. ₹15,000 personal bond with one surety',
    'date': 'DD/MM/YYYY',
}

VALUES = {
    'yes': 'Yes',
    'no': 'No',
    'other': 'Other',
    'arrested': 'Arrested',
    'notice_issued': 'Notice Issued',
    'excluded_category': 'Preventive',
    'date_format': 'dd/MM/yyyy',
    'category_lookup': 'Preventive',
    'action_types_route': '/api/options/preventive_action_types/',
}

# option text -> tone (danger / warning / success); the app maps a tone to its colours
TONES = {
    '\U0001F6A8 High Priority': 'danger',
    '\U0001F6D1 Sensitive': 'warning',
    '\U0001F7E2 Preventive Action Completed': 'success',
    '\U0001F7E1 Partially Completed': 'warning',
    '\U0001F534 No Preventive Action Recorded': 'danger',
}

KNOWN_FIELD_KEYS = [
    'crime_no', 'reg_date', 'crime_category', 'case_status', 'act', 'sections', 'other_sections',
    'preventive_section_act', 'has_preventive_no', 'preventive_no', 'preventive_date', 'outward_no',
    'io_name', 'risk_flag', 'preventive_action_status', 'remarks',
]

SECTION_TITLES = {'sections': 'Sections & Acts (filter by section)', 'additional': 'Additional Information'}
SECTION_TITLES_MARATHI = {
    'case_ref': 'गुन्हा व खटला संदर्भ',
    'sections': 'कलमे व कायदे (BNS / इतर कायदे)',
    'accused': 'आरोपी व प्रतिबंधक कारवाई तपशील',
    'istegasha': 'प्रतिबंधक / इस्तेगाशा तपशील',
    'risk_status': 'जोखीम ध्वज व कारवाई स्थिती',
    'additional': 'अतिरिक्त माहिती',
    'accused_view': 'आरोपीचे नाव व कारवाई स्थिती',
    'remarks_view': 'तपशील व टिप्पण्या',
}
DEFAULTS_ADDED = {'record_priority': 'Standard', 'record_status': 'Under Investigation'}

CONFIG_ADDED = {
    'texts': TEXTS,
    'labels': LABELS,
    'hints': HINTS,
    'values': VALUES,
    'tones': TONES,
    'known_field_keys': KNOWN_FIELD_KEYS,
    'section_titles_marathi': SECTION_TITLES_MARATHI,
    'form_key': 'preventiveForm',
}

TABLE_MAPPING = {
    'modules': ['preventive'],
    'form_key': 'preventiveForm',
    'fields': {
        'crime_no': {'path': ['caseRef', 'crimeNo'], 'kind': 'text', 'top': ['crimeNo', 'caseNumber']},
        'reg_date': {'path': ['caseRef', 'regDate'], 'kind': 'date'},
        'crime_category': {'path': ['caseRef', 'crimeCategory'], 'kind': 'text'},
        'case_status': {'path': ['caseRef', 'caseStatus'], 'kind': 'text'},
        'act': {'path': ['sections', 'act'], 'kind': 'text'},
        'selected_sections': {'path': ['sections', 'selectedSections'], 'kind': 'list'},
        'other_sections': {'path': ['sections', 'otherSections'], 'kind': 'text'},
        'has_preventive_no': {'path': ['istegasha', 'hasPreventiveNo'], 'kind': 'yes_no',
                              'top': ['has_preventive_no']},
        'preventive_section_act': {'path': ['istegasha', 'preventiveSectionAct'], 'kind': 'text',
                                   'top': ['preventiveSectionAct']},
        'preventive_no': {'path': ['istegasha', 'preventiveNo'], 'kind': 'text', 'top': ['preventive_no']},
        'preventive_date': {'path': ['istegasha', 'preventiveDate'], 'kind': 'date',
                            'top': ['preventive_date']},
        'outward_no': {'path': ['istegasha', 'outwardNo'], 'kind': 'text'},
        'io_name': {'path': ['istegasha', 'ioName'], 'kind': 'text', 'top': ['ioName']},
        'risk_flag': {'path': ['riskAndStatus', 'riskFlag'], 'kind': 'text'},
        'action_status': {'path': ['riskAndStatus', 'actionStatus'], 'kind': 'text',
                          'top': ['actionStatus', 'preventive_action_status']},
        'remarks': {'path': ['riskAndStatus', 'remarks'], 'kind': 'text'},
    },
    'copy_only_top': {'preventive_section_act': ['preventiveAct', 'act']},
    'accused_list_key': 'accusedList',
    'accused_keys': {'name': 'name', 'action': 'actionType', 'bond_taken': 'bondTaken',
                     'bond_details': 'bondDetails'},
    'yes_words': ['yes', 'true', '1'],
    'no_words': ['no', 'false', '0'],
    'yes_label': 'Yes',
    'no_label': 'No',
    'date_format': '%d/%m/%Y',
}
NO_ACCUSED = ['ad', 'preventive']


def forwards(apps, schema_editor):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')

    row = ModuleSetting.objects.filter(module_key='preventive', setting_key='config').first()
    config = {}
    if row is not None and row.setting_value:
        try:
            loaded = json.loads(row.setting_value)
            config = loaded if isinstance(loaded, dict) else {}
        except ValueError:
            config = {}
    config.update(CONFIG_ADDED)
    config['section_titles'] = {**(config.get('section_titles') or {}), **SECTION_TITLES}
    config['defaults'] = {**(config.get('defaults') or {}), **DEFAULTS_ADDED}
    ModuleSetting.objects.update_or_create(
        module_key='preventive', setting_key='config',
        defaults={'setting_value': json.dumps(config, ensure_ascii=False)})

    for module_key, setting_key, value in (
            ('preventive', 'table_mapping', TABLE_MAPPING),
            ('cases', 'no_accused_modules', NO_ACCUSED)):
        ModuleSetting.objects.update_or_create(
            module_key=module_key, setting_key=setting_key,
            defaults={'setting_value': json.dumps(value, ensure_ascii=False)})


def backwards(apps, schema_editor):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    row = ModuleSetting.objects.filter(module_key='preventive', setting_key='config').first()
    if row is not None and row.setting_value:
        try:
            config = json.loads(row.setting_value)
        except ValueError:
            config = None
        if isinstance(config, dict):
            for key in CONFIG_ADDED:
                config.pop(key, None)
            for key in SECTION_TITLES:
                (config.get('section_titles') or {}).pop(key, None)
            for key in DEFAULTS_ADDED:
                (config.get('defaults') or {}).pop(key, None)
            row.setting_value = json.dumps(config, ensure_ascii=False)
            row.save(update_fields=['setting_value'])
    ModuleSetting.objects.filter(module_key='preventive', setting_key='table_mapping').delete()
    ModuleSetting.objects.filter(module_key='cases', setting_key='no_accused_modules').delete()


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only adds keys to the preventive / config module_settings row and adds / removes two more '
        'module_settings rows (preventive.table_mapping, cases.no_accused_modules); no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0260_tadipar_settings_to_database'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
