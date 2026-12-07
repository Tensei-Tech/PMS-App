from django.db import migrations

"""
Migration 0278: Victim Details: no "Victims" heading over the cards (data only)

"Cheating Extra Fields" (Cheating, Coin, Extortion): the Victims list gets
field_config hide_label, so only the navy "+ Add Victim" button sits above
the cards. Backwards shows the heading again. Idempotent.
"""

TEMPLATE = 'Cheating Extra Fields'
GROUP = 'cheating_victims'


def _set(apps, on):
    F = apps.get_model('crimetab', 'FieldTemplateField')
    for f in F.objects.filter(template__template_name=TEMPLATE, field_key=GROUP):
        config = dict(f.field_config or {})
        if on:
            config['hide_label'] = True
        else:
            config.pop('hide_label', None)
        f.field_config = config or None
        f.save(update_fields=['field_config'])


def forwards(apps, schema_editor):
    _set(apps, True)


def backwards(apps, schema_editor):
    _set(apps, False)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0277_victim_details_open_and_address'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
