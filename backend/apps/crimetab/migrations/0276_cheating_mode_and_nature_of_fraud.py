from django.db import migrations

"""
Migration 0276: Type of Cheating: Mode of Cheating and Nature of Fraud
dropdowns (data only)

"Cheating Extra Fields" (Cheating, Coin, Extortion), section "Type of
Cheating": the Cash / Online Send / Bank Withdraw ticks and their three amount
boxes are removed. On one line now:
1. Mode of Cheating and 2. Nature of Fraud: tick one or more in a list under
   the box (field_config picker "dropdown"); "Other" opens a box to type
3. Total Value (Rs): typed (it no longer adds up the removed amounts)
No case had a saved Cheating answer on 2026-12-05. Backwards puts the old
fields back. Idempotent.
"""

TEMPLATE = 'Cheating Extra Fields'
SECTION = 'Type of Cheating'
TOTAL = 'cheating_total_value'
OLD_TOTAL = ('Total Value (₹)', 2070,
             'sum:cheating_cash_amount,cheating_online_amount,cheating_bank_withdraw_amount')
NEW_TOTAL = ('3. Total Value (₹)', 2030, None)

MODES = ['Cash', 'Online Payment (UPI)', 'Bank Transfer (NEFT/RTGS/IMPS)', 'Cheque',
         'Demand Draft', 'Debit Card', 'Other']
NATURES = ['Land / Property Fraud', 'Revenue / Government Land Fraud',
           'Document Forgery Fraud', 'Fake Document / Certificate Fraud',
           'Job / Employment Fraud', 'Investment Fraud', 'Business / Partnership Fraud',
           'Other']
OPTION_GROUPS = {'cheating_modes': MODES, 'fraud_natures': NATURES}
NEW_FIELDS = [
    ('cheating_mode', '1. Mode of Cheating', 2010, '/api/options/cheating_modes/'),
    ('cheating_fraud_nature', '2. Nature of Fraud', 2020, '/api/options/fraud_natures/'),
]


def _old(label, key, ftype, order, source=None, depends=None):
    return {'field_label': label, 'field_key': key, 'field_source': 'custom',
            'field_type': ftype, 'is_required': False, 'section': SECTION,
            'display_order': order, 'depends_on_field_key': depends,
            'depends_on_value': 'Yes' if depends else None, 'options_source': source,
            'parent_field_key': '', 'field_config': None}


YES_NO = '/api/options/yes_no/'
REMOVED = [
    _old('Cash', 'cheating_cash', 'radio', 2010, YES_NO),
    _old('Cash Amount (₹)', 'cheating_cash_amount', 'number', 2020, depends='cheating_cash'),
    _old('Online Send', 'cheating_online_send', 'radio', 2030, YES_NO),
    _old('Online Send Amount (₹)', 'cheating_online_amount', 'number', 2040,
         depends='cheating_online_send'),
    _old('Bank Withdraw', 'cheating_bank_withdraw', 'radio', 2050, YES_NO),
    _old('Bank Withdraw Amount (₹)', 'cheating_bank_withdraw_amount', 'number', 2060,
         depends='cheating_bank_withdraw'),
]


def _fields(apps):
    F = apps.get_model('crimetab', 'FieldTemplateField')
    return F.objects.filter(template__template_name=TEMPLATE)


def _set_total(apps, label, order, source):
    _fields(apps).filter(field_key=TOTAL).update(
        field_label=label, display_order=order, options_source=source)


def forwards(apps, schema_editor):
    T = apps.get_model('crimetab', 'FieldTemplate')
    F = apps.get_model('crimetab', 'FieldTemplateField')
    O = apps.get_model('crimetab', 'OptionValue')
    tmpl = T.objects.filter(template_name=TEMPLATE).first()
    if tmpl is None:
        return
    for group, values in OPTION_GROUPS.items():
        for i, value in enumerate(values, start=1):
            O.objects.update_or_create(option_group=group, option_value=value,
                                       defaults={'display_order': i, 'is_active': True})
    _fields(apps).filter(field_key__in=[r['field_key'] for r in REMOVED]).delete()
    for key, label, order, source in NEW_FIELDS:
        F.objects.update_or_create(template=tmpl, field_key=key, defaults={
            'field_label': label, 'field_source': 'custom', 'field_type': 'multi_select',
            'is_required': False, 'section': SECTION, 'display_order': order,
            'depends_on_field_key': None, 'depends_on_value': None,
            'options_source': source, 'parent_field_key': '',
            'field_config': {'picker': 'dropdown'}})
    _set_total(apps, *NEW_TOTAL)


def backwards(apps, schema_editor):
    T = apps.get_model('crimetab', 'FieldTemplate')
    F = apps.get_model('crimetab', 'FieldTemplateField')
    O = apps.get_model('crimetab', 'OptionValue')
    tmpl = T.objects.filter(template_name=TEMPLATE).first()
    if tmpl is None:
        return
    _fields(apps).filter(field_key__in=[f[0] for f in NEW_FIELDS]).delete()
    for row in REMOVED:
        row = dict(row)
        F.objects.update_or_create(template=tmpl, field_key=row.pop('field_key'), defaults=row)
    _set_total(apps, *OLD_TOTAL)
    O.objects.filter(option_group__in=OPTION_GROUPS).delete()


class Migration(migrations.Migration):

    reviewed_dangerous = (
        "Deletes Cheating's Cash / Online Send / Bank Withdraw fields and their amounts "
        '(backwards: the two new dropdowns and their options); no case had a saved Cheating '
        'answer on 2026-12-05. Backwards recreates the old fields.'
    )

    dependencies = [
        ('crimetab', '0275_mischief_type_and_property_name'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
