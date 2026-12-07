from django.db import migrations

"""
Migration 0269: every Religion box picks from one list (data only)

0266 gave the Deceased Person cards the list Hindu, Muslim, Christian, Sikh,
Buddhist, Jain, Other. The other Religion fields of every form get the same
list (field_config 'choices': a dropdown whose "Other" opens a text box):
complainant, accused, suspected accused, relatives, victims, injured,
deceased and owners on the Common Form, A.D., Accident, Attempt to Murder,
Crime Against Women, Gambling, MPDA, Murder, POCSO, Robbery / Dacoity and
Riot forms.

Backwards puts back each field's earlier choices (none, or Crime Against
Women's list without "Other"). Idempotent.
"""

RELIGIONS = ['Hindu', 'Muslim', 'Christian', 'Sikh', 'Buddhist', 'Jain', 'Other']
CAW_OLD = ['Hindu', 'Muslim', 'Christian', 'Sikh', 'Buddhist', 'Jain']

# field_key -> choices before this migration (None: it had none)
KEYS = {
    'complainant_religion': None,
    'accused_religion': None,
    'suspected_accused_religion': None,
    'ad_relative_religion': None,
    'case_relative_religion': None,
    'acc_dec_religion': None,
    'acc_inj_religion': None,
    'atm_injured_religion': None,
    'caw_victim_religion': CAW_OLD,
    'gmb_owner_religion': None,
    'mpda_accused_religion': None,
    'mpda_gang_member_religion': None,
    'murder_deceased_religion': None,
    'pocso_victim_religion': None,
    'rd_deceased_religion': None,
    'riot_deceased_religion': None,
}


def forwards(apps, schema_editor):
    F = apps.get_model('crimetab', 'FieldTemplateField')
    for f in F.objects.filter(field_key__in=KEYS):
        cfg = dict(f.field_config or {})
        if cfg.get('choices') != RELIGIONS:
            cfg['choices'] = RELIGIONS
            f.field_config = cfg
            f.save(update_fields=['field_config'])


def backwards(apps, schema_editor):
    F = apps.get_model('crimetab', 'FieldTemplateField')
    for f in F.objects.filter(field_key__in=KEYS):
        cfg = dict(f.field_config or {})
        old = KEYS[f.field_key]
        if old is None:
            cfg.pop('choices', None)
        else:
            cfg['choices'] = old
        f.field_config = cfg
        f.save(update_fields=['field_config'])


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0268_pm_report_received'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
