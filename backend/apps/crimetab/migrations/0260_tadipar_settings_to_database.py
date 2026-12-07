import json

from django.db import migrations

"""
Migration 0260: Tadipar settings move from code to the database (data only)

module_settings rows (read by apps.crimetab.services.module_config):

  tadipar / table_mapping   which case modules are Tadipar, how the form's keys
                            map to tadipar_records columns, the age range kept
  cases / non_crime_modules modules (or sub-categories) that are service
                            records, not crimes, so the Pending / Detected /
                            Undetected / Absconded / NAFIS tabs leave them out

The values are what the code held until now. Backwards removes the rows.
Idempotent.
"""

TABLE_MAPPING = {
    'modules': ['tadipar'],
    'text': {
        'externed_name': ['externed_name', 'externedName', 'name'],
        'alias': ['alias'],
        'nickname': ['nickname'],
        'gender': ['gender'],
        'mo_no': ['mo_no', 'mobile_no', 'mobile'],
        'address': ['address'],
        'order_number': ['order_number', 'orderNumber'],
        'act_id': ['act_id'],
        'section_id': ['section_id'],
        'subsection_id': ['subsection_id'],
        'act_section': ['act_section'],
        'current_address': ['current_address', 'currentAddress'],
        'prohibited_areas': ['prohibited_areas'],
        'crime_chart_entries': ['crime_chart_entries'],
    },
    'numbers': {'sr_no': ['sr_no', 'srNo'], 'age': ['age']},
    'dates': {
        'order_date': ['order_date', 'orderDate'],
        'period_from': ['period_from', 'periodFrom'],
        'period_to': ['period_to', 'periodTo'],
        'revoked_date': ['revoked_date', 'revokedDate'],
    },
    'age_range': {'min': 1, 'max': 129},
}
NON_CRIME = ['tadipar', 'externment']

ROWS = (
    ('tadipar', 'table_mapping', TABLE_MAPPING),
    ('cases', 'non_crime_modules', NON_CRIME),
)


def forwards(apps, schema_editor):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    for module_key, setting_key, value in ROWS:
        ModuleSetting.objects.update_or_create(
            module_key=module_key, setting_key=setting_key,
            defaults={'setting_value': json.dumps(value, ensure_ascii=False)})


def backwards(apps, schema_editor):
    ModuleSetting = apps.get_model('crimetab', 'ModuleSetting')
    for module_key, setting_key, _value in ROWS:
        ModuleSetting.objects.filter(module_key=module_key, setting_key=setting_key).delete()


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Only adds / removes two module_settings rows (tadipar.table_mapping, cases.non_crime_modules); '
        'no case data is touched.'
    )

    dependencies = [
        ('crimetab', '0259_tadipar_crime_chart_collapse'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
