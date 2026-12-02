from django.db import migrations

"""
Migration 0230: Robbery / Dacoity Vehicle items get a "Detail" box, and their
value box reads "Value (₹)" (data only)

Robbery / Dacoity stolen property list, Vehicle lines:
- The six vehicle fields removed by 0228 come back as item fields: Engine
  Number, Chassis Number, Registration Number, Unique Identification Mark
  (text) and Photo, Ownership Document (ticks). They carry field_config
  panel "Detail": DynamicRepeatingGroupWidget draws them as one "Detail" box
  right after the value (display_order 2029-2034, the value is 2028) that
  drops down a panel to fill them in. Each one is still saved as its own
  answer.
- The item value (rd_stolen_value) gets a field_config type_labels entry
  "Value (₹)" for the Vehicle type; other types keep "Estimated Value (₹)".

Backwards removes the six fields again (as 0228 left them) and the label
entry. Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
LIST = 'rd_stolen_props'
TYPE_KEY = 'rd_property_types'
VEHICLE = 'Vehicle'
PANEL = 'Detail'
YES_NO = '/api/options/yes_no/'
VALUE_KEY = 'rd_stolen_value'
VALUE_LABEL = 'Value (₹)'

# key: (label, type, display_order, options_source)
DETAIL_FIELDS = {
    'rd_vehicle_engine_number': ('Engine Number', 'text', 2029, None),
    'rd_vehicle_chassis_number': ('Chassis Number', 'text', 2030, None),
    'rd_vehicle_reg_number': ('Registration Number', 'text', 2031, None),
    'rd_vehicle_unique_mark': ('Unique Identification Mark', 'text', 2032, None),
    'rd_vehicle_photo': ('Photo (vehicle photograph available?)', 'checkbox', 2033, YES_NO),
    'rd_vehicle_ownership_doc': ('Ownership Document (RC / Insurance verified?)', 'checkbox',
                                 2034, YES_NO),
}


def _value_label(apps, add):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    f = FieldTemplateField.objects.filter(template__template_name=TEMPLATE, field_key=VALUE_KEY).first()
    if f is None:
        return
    cfg = dict(f.field_config or {})
    labels = dict(cfg.get('type_labels') or {})
    if add:
        labels[VEHICLE] = VALUE_LABEL
    else:
        labels.pop(VEHICLE, None)
    if labels:
        cfg['type_labels'] = labels
    else:
        cfg.pop('type_labels', None)
    f.field_config = cfg
    f.save(update_fields=['field_config'])


def forwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    lst = FieldTemplateField.objects.filter(template__template_name=TEMPLATE, field_key=LIST).first()
    if lst is None:
        return
    for key, (label, ftype, order, options) in DETAIL_FIELDS.items():
        FieldTemplateField.objects.update_or_create(
            template_id=lst.template_id, field_key=key,
            defaults={'field_label': label, 'field_source': 'custom', 'field_type': ftype,
                      'is_required': False, 'section': lst.section, 'display_order': order,
                      'parent_field_key': LIST, 'depends_on_field_key': TYPE_KEY,
                      'depends_on_value': VEHICLE, 'options_source': options,
                      'field_config': {'panel': PANEL}},
        )
    _value_label(apps, True)


def backwards(apps, schema_editor):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    FieldTemplateField.objects.filter(
        template__template_name=TEMPLATE, field_key__in=list(DETAIL_FIELDS)).delete()
    _value_label(apps, False)


class Migration(migrations.Migration):

    reviewed_dangerous = (
        'Backwards deletes the six vehicle detail rows it adds; forwards only adds rows '
        'and one label entry.'
    )

    dependencies = [
        ('crimetab', '0229_robbery_vehicle_name_label'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
