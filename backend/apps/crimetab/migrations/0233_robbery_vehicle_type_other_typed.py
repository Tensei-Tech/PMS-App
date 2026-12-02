from django.db import migrations

"""
Migration 0233: on Robbery / Dacoity Vehicle items, "Other Vehicle" lets you
type the vehicle (data only)

Robbery / Dacoity stolen property list: Type of Vehicle (rd_vehicle_type)
gets a field_config type_pickers entry for the Vehicle type (as 0231 did
for the name box). DynamicRepeatingGroupWidget draws it as a dropdown of the
vehicle types below, one to a line (their names are long), and "Other
Vehicle", which opens a box to type the vehicle (saved as typed, e.g.
"Tractor"). It stays one box, so the vehicle line keeps its six boxes on one
row. Saved values of the listed types are unchanged; a case saved as "Other
Vehicle" shows that text as typed. Backwards removes only this entry.
Idempotent.
"""

TEMPLATE = 'Robbery / Dacoity Extra Fields'
KEY = 'rd_vehicle_type'
VEHICLE = 'Vehicle'
TYPES = [
    'Two Wheeler (Motorcycle / Scooter / Moped)',
    'Four Wheeler (Car / Jeep / SUV / Taxi)',
    'Three Wheeler (Auto Rickshaw / E-Rickshaw)',
    'Bicycle',
    'Commercial / Heavy Vehicle / Truck / Bus',
]
PICKER = {
    'choices': TYPES,
    'per_line': 1,
    'other': True,
    'other_label': 'Other Vehicle',
    'other_hint': 'Type the vehicle (e.g. Tractor)',
}


def _apply(apps, add):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    f = FieldTemplateField.objects.filter(template__template_name=TEMPLATE, field_key=KEY).first()
    if f is None:
        return
    cfg = dict(f.field_config or {})
    pickers = dict(cfg.get('type_pickers') or {})
    if add:
        pickers[VEHICLE] = PICKER
    else:
        pickers.pop(VEHICLE, None)
    if pickers:
        cfg['type_pickers'] = pickers
    else:
        cfg.pop('type_pickers', None)
    f.field_config = cfg
    f.save(update_fields=['field_config'])


def forwards(apps, schema_editor):
    _apply(apps, True)


def backwards(apps, schema_editor):
    _apply(apps, False)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0232_robbery_metal_wire_picker'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
