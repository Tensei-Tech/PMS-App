from django.db import migrations

"""
Migration 0259: Tadipar Crime Chart folds the earlier rows when one is added (data only)

The Tadipar Crime Chart (`crime_chart_entries`) field_config gets
  "collapse_previous": true          adding a row folds the rows before it
  "summary_fields": ["cr_number", "crime_head"]   what a folded row shows
The app reads both from the database. The rows' columns ("fields") stay as
they are. Backwards removes the two keys. Idempotent.
"""

ANCHOR_KEY = 'externed_name'
CHART_KEY = 'crime_chart_entries'
ADDED = {'collapse_previous': True, 'summary_fields': ['cr_number', 'crime_head']}


def _chart_fields(apps):
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    template_ids = list(
        FieldTemplateField.objects.filter(field_key=ANCHOR_KEY)
        .values_list('template_id', flat=True).distinct())
    return FieldTemplateField.objects.filter(template_id__in=template_ids, field_key=CHART_KEY)


def forwards(apps, schema_editor):
    for f in _chart_fields(apps):
        config = dict(f.field_config or {})
        config.update(ADDED)
        f.field_config = config
        f.save(update_fields=['field_config'])


def backwards(apps, schema_editor):
    for f in _chart_fields(apps):
        config = dict(f.field_config or {})
        for key in ADDED:
            config.pop(key, None)
        f.field_config = config or None
        f.save(update_fields=['field_config'])


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0258_tadipar_order_labels_full'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
