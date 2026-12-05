from django.db import migrations

"""
Migration 0267: Post Mortem card on one line, "Other Cause" / "Other Preserve"
labels (data only)

On the Post Mortem tab of Murder, Dacoity, Robbery, Riot and Unlawful
Assembly (case_pm_tab, 0265) and of A.D. (ad_pm_tab):
- PM, PM Report, Preserve, Other Preserve, Cause of Death and Other Cause
  are on one line: the view's own field_config card_columns 6 (the
  Deceased Person card keeps 4).
- "Other Cause (type)" is renamed "Other Cause" and "Other Preserve (type)"
  "Other Preserve".

Backwards puts back the old labels and four per line. Idempotent.
"""

VIEWS = ['case_pm_tab', 'ad_pm_tab']
COLUMNS = 6
LABELS = {
    'case_cause_of_death_other': ('Other Cause (type)', 'Other Cause'),
    'ad_cause_of_death_other': ('Other Cause (type)', 'Other Cause'),
    'case_preserve_other': ('Other Preserve (type)', 'Other Preserve'),
    'ad_preserve_other': ('Other Preserve (type)', 'Other Preserve'),
}


def _apply(apps, forward):
    F = apps.get_model('crimetab', 'FieldTemplateField')
    for view in F.objects.filter(field_key__in=VIEWS):
        cfg = dict(view.field_config or {})
        if forward:
            cfg['card_columns'] = COLUMNS
        else:
            cfg.pop('card_columns', None)
        view.field_config = cfg
        view.save(update_fields=['field_config'])
    for key, (old, new) in LABELS.items():
        F.objects.filter(field_key=key, field_label=old if forward else new).update(
            field_label=new if forward else old)


def forwards(apps, schema_editor):
    _apply(apps, True)


def backwards(apps, schema_editor):
    _apply(apps, False)


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0266_deceased_no_pan_religion_list'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
