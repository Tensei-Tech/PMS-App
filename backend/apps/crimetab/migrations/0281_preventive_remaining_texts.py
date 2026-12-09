import json

from django.db import migrations

"""
Migration 0281: the rest of the Preventive tab's texts and field mapping (data only)

module_settings preventive / config gets:
  card      - labels and buttons of the list's case card
  list      - header, status tabs, Add Case and empty / error texts of the list
  form_nav  - the form's Previous / Next / Submit texts
  form_pdf  - every text of the form's PDF report, and which words colour a status
  row       - which answers hold each value of a case (card, summary, Excel)
Backwards removes these keys. Idempotent.
"""

CARD = {
    'sr': 'Sr. {n}',
    'cr_no': 'CR No.',
    'category': 'Category',
    'section_act': 'Section & Act',
    'accused_name': 'Accused Name',
    'arrest_date': 'Arrest Date',
    'preventive_section_act': 'Preventive Section Act',
    'preventive_no': 'Preventive No.',
    'io_name': 'Investigating Officer',
    'edit': 'Edit',
    'view': 'View',
    'pdf': 'PDF',
}

LIST = {
    'title': 'Preventive',
    'total': 'Total Cases',
    'pending': 'Pending',
    'disposal': 'Disposal',
    'add_case': 'Add Case',
    'empty_no': 'No',
    'empty_records_yet': 'records yet',
    'empty_filtered': 'Try clearing filters to see more results.',
    'empty_none': 'No registered entries found in this category.',
    'load_failed': 'Failed to load records.',
}

FORM_NAV = {
    'previous': 'Previous',
    'section': 'Section',
    'of': 'of',
    'submit': 'Submit',
    'next': 'Next',
}

FORM_PDF = {
    'title': 'PREVENTIVE ACTION & ISTEGASHA REPORT',
    'title_marathi': 'प्रतिबंधक कारवाई / इस्तेगाशा नोंद अहवाल',
    'header_continued': '{title} — {crime_no}',
    'page': 'Page {page} of {pages}',
    'default_station': 'Maharashtra Police',
    'confidential': 'CONFIDENTIAL',
    'printed': 'Date: {date}',
    'date_format': 'dd/MM/yyyy hh:mm a',
    'footer': 'PMS · Crime Monitoring & Preventive Action System',
    'file_prefix': 'Preventive_Report',
    'section_case': 'CASE & CRIME REFERENCE',
    'section_case_marathi': 'गुन्हा व खटला संदर्भ',
    'section_acts': 'ACTS & SECTIONS (BNS / OTHER ACTS)',
    'section_acts_marathi': 'कलमे व कायदे',
    'section_accused': 'ACCUSED & PREVENTIVE ACTION DETAILS',
    'section_accused_marathi': 'आरोपी व प्रतिबंधक कारवाई तपशील',
    'section_istegasha': 'PREVENTIVE & ISTEGASHA DETAILS',
    'section_istegasha_marathi': 'प्रतिबंधक / इस्तेगाशा तपशील',
    'section_risk': 'RISK FLAG & PREVENTIVE ACTION STATUS',
    'section_risk_marathi': 'जोखीम ध्वज व कारवाई स्थिती',
    'crime_no': 'Crime / FIR / NC No.',
    'arrest_date': 'Arrest Date',
    'crime_category': 'Crime Category',
    'case_status': 'Case Status',
    'selected_act': 'Selected Act',
    'sections': 'Sections (कलमे)',
    'other_sections': 'Other / Custom Sections',
    'no_accused': 'No accused records entered',
    'col_number': '#',
    'col_accused': 'Accused Name (नाव)',
    'col_action': 'Action / Status',
    'col_bond': 'Bond Taken',
    'col_bond_details': 'Bond Amount / Surety Details',
    'preventive_section_act': 'Preventive Section Act',
    'preventive_no': 'Preventive No. (इस्तेगाशा क्र.)',
    'preventive_date': 'Date of Preventive',
    'outward_no': 'Outward No. (जावक क्र.)',
    'io': 'Investigating Officer (IO)',
    'risk_flag': 'Risk Flag (जोखीम)',
    'action_status': 'Action Status (कारवाई स्थिती)',
    'remarks': 'Remarks / Summary',
    'signature_io': 'Investigating Officer (IO)',
    'signature_incharge': 'Police Station In-Charge / PI',
    'signature_seal': 'Seal & Signature',
    # [word in the value, tone]; the first word found wins
    'risk_tones': [['high', 'danger'], ['sensitive', 'warning']],
    'status_tones': [['completed', 'success'], ['partial', 'warning'], ['no', 'danger']],
}

# Paths: case. (case reference), form. (Preventive document), istegasha., sections.,
# extra. (the case's answers), record. (the case's own columns). First one found wins.
ROW = {
    'generic_category': 'preventive',
    'date_format': 'dd/MM/yyyy',
    'cr_no': ['case.crimeNo', 'form.crimeNo', 'record.caseNumber'],
    'category': [
        'case.crimeCategory', 'case.category', 'form.crimeCategory', 'form.category',
        'record.subCategory', 'extra.crimeCategory', 'extra.category',
    ],
    'category_fallback': ['extra.crimeCategory', 'extra.category'],
    'selected_sections': ['sections.selectedSections'],
    'act': ['sections.act', 'form.act'],
    'ipc_sections': ['sections.ipcSections'],
    'other_sections': ['sections.otherSections', 'form.otherSections'],
    'charges': ['extra.charges', 'form.charges'],
    'acts_sections': ['extra.acts_sections', 'extra.commonForm.acts_sections'],
    'item_act': ['act'],
    'item_section': ['section', 'section_number', 'sections'],
    'accused_name': ['form.accusedNames', 'form.accused'],
    'accused_item_name': ['name'],
    'arrest_date': ['case.regDate', 'form.regDate'],
    'accused_item_arrest_date': ['arrestDate'],
    'arrest_date_extra': ['extra.arrest_datetime', 'extra.arrest_date'],
    'preventive_section_act': [
        'istegasha.preventiveSectionAct', 'form.preventiveSectionAct', 'extra.preventiveSectionAct',
        'extra.preventiveSecAct', 'extra.preventive_action_type', 'extra.preventiveActionType',
        'istegasha.act', 'form.preventiveAct', 'form.preventiveSecAct', 'form.act',
    ],
    'preventive_no': [
        'istegasha.preventiveNo', 'form.preventiveNo', 'extra.preventiveNo', 'extra.preventive_no',
        'extra.preventive_outward_no',
    ],
    'action_lists': [
        {
            'list': 'extra.preventive_actions',
            'action': ['action', 'action_type'],
            'number': ['preventiveNumber', 'preventive_number', 'outwardNumber', 'outward_number'],
        },
        {
            'list': 'extra.preventive_action_items',
            'action': ['action_type', 'action'],
            'number': ['preventive_number', 'preventiveNumber', 'outward_number', 'outwardNumber'],
        },
    ],
    'io_name': [
        'istegasha.ioName', 'form.ioName', 'extra.io_name', 'extra.investigating_officer',
        'form.assignedOfficer', 'record.assignedOfficer',
    ],
}

ADDED = {'card': CARD, 'list': LIST, 'form_nav': FORM_NAV, 'form_pdf': FORM_PDF, 'row': ROW}


def _update(apps, change):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    row = ModuleSetting.objects.filter(module_key='preventive', setting_key='config').first()
    if row is None or not row.setting_value:
        return
    config = json.loads(row.setting_value)
    change(config)
    row.setting_value = json.dumps(config, ensure_ascii=False)
    row.save(update_fields=['setting_value'])


def forwards(apps, schema_editor):
    _update(apps, lambda config: config.update(ADDED))


def backwards(apps, schema_editor):
    _update(apps, lambda config: [config.pop(key, None) for key in ADDED])


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only adds keys inside the preventive / config module_settings row; no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0280_merge_preventive_tadipar_with_dev'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
