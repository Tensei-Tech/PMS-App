from django.db import migrations

"""
Migration 0258: Tadipar "Order Date" / "Order Number" show their full label (data only)

The app drops the card's name from a label ("Order Details" card: "Order Date"
shows as "Date"). The two Tadipar fields get field_config {"full_label": true}
so the app shows their labels as saved. Backwards removes the flag. Idempotent.
"""

ANCHOR_KEY = 'externed_name'
KEYS = ('order_date', 'order_number')


def _fields(apps):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    template_ids = list(
        FieldTemplateField.objects.filter(field_key=ANCHOR_KEY)
        .values_list('template_id', flat=True).distinct())
    return FieldTemplateField.objects.filter(template_id__in=template_ids, field_key__in=KEYS)


def forwards(apps, schema_editor):
    for f in _fields(apps):
        config = dict(f.field_config or {})
        config['full_label'] = True
        f.field_config = config
        f.save(update_fields=['field_config'])


def backwards(apps, schema_editor):
    for f in _fields(apps):
        config = dict(f.field_config or {})
        config.pop('full_label', None)
        f.field_config = config or None
        f.save(update_fields=['field_config'])


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0257_tadipar_mobile_max_length'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
