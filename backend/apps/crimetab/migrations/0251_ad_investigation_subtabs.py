from django.db import migrations

"""
Migration 0251: A.D. Investigation step in four tabs (data only)

"AD Form Fields": the Deceased Person list (ad_persons) keeps its Known /
Unknown details on its own tab ("Deceased Details"); its Post Mortem, FSL / CA
and Procedural fields move to three tabs of their own:
- Each moved child gets field_config 'tab' (Post Mortem / FSL / CA /
  Procedural Details); the list's own cards leave those fields out.
- Three view fields (repeating_group, field_config layout 'part_of'), one per
  tab, each in a section of that name: they draw each person's card with only
  that tab's fields, titled with the person's name. They hold no answers of
  their own: everything is still saved on the ad_persons rows, so no saved
  value moves.
Cause of Death (and its Other) goes to the Post Mortem tab.
Backwards removes the view fields and the 'tab' keys. Idempotent.
"""

TEMPLATE_NAME = 'AD Form Fields'
SOURCE = 'ad_persons'
TITLE_FIELD = 'ad_deceased_name'

# tab: (view key, display_order of the view, moved child keys)
TABS = {
    'Post Mortem': ('ad_pm_tab', 400, [
        'ad_postmortem', 'ad_postmortem_date', 'ad_pm_report', 'ad_pm_report_date',
        'ad_preserve', 'ad_preserve_other', 'ad_cause_of_death', 'ad_cause_of_death_other',
    ]),
    'FSL / CA': ('ad_fsl_ca_tab', 600, [
        'ad_fsl_ca_sent', 'ad_fsl_ca_sent_date', 'ad_seized_items',
    ]),
    'Procedural Details': ('ad_procedural_tab', 800, [
        'ad_inquest_panchanama', 'ad_exhumation_panchanama',
    ]),
}


def forwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return
    for tab, (view_key, order, kids) in TABS.items():
        view, _ = FieldTemplateField.objects.get_or_create(
            template=tmpl, field_key=view_key,
            defaults={'field_source': 'custom', 'is_required': False,
                      'field_label': tab, 'field_type': 'repeating_group',
                      'section': tab, 'display_order': order})
        view.field_label = tab
        view.field_type = 'repeating_group'
        view.section = tab
        view.display_order = order
        view.is_required = False
        view.parent_field_key = None
        view.depends_on_field_key = None
        view.depends_on_value = None
        view.options_source = None
        view.field_config = {'layout': 'part_of', 'source': SOURCE, 'part': tab,
                             'title_field': TITLE_FIELD}
        view.save()
        for f in FieldTemplateField.objects.filter(template=tmpl, parent_field_key=SOURCE,
                                                   field_key__in=kids):
            cfg = dict(f.field_config or {})
            cfg['tab'] = tab
            f.field_config = cfg
            f.save(update_fields=['field_config'])


def backwards(apps, schema_editor):
    FieldTemplate = apps.get_model('crimetab', 'FieldTemplate')
    FieldTemplateField = apps.get_model('crimetab', 'FieldTemplateField')
    tmpl = FieldTemplate.objects.filter(template_name=TEMPLATE_NAME).first()
    if tmpl is None:
        return
    FieldTemplateField.objects.filter(
        template=tmpl, field_key__in=[v for v, _o, _k in TABS.values()]).delete()
    for f in FieldTemplateField.objects.filter(template=tmpl, parent_field_key=SOURCE):
        cfg = dict(f.field_config or {})
        if cfg.pop('tab', None) is not None:
            f.field_config = cfg
            f.save(update_fields=['field_config'])


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0250_ad_deceased_person_cards'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
