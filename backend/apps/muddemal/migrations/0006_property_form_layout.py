from django.db import migrations

"""
Migration 0006: the Add / Edit Property form, described in the database.

The app draws the whole form from the `property_form` config: its titles and
buttons, the sections in order, and every field with its label, type, row,
default and where its value is saved. Changing the form is a change to this
config, not to the app.

Section kinds:
  fields           the fields listed in the section
  category_fields  the chosen Type of Property's own fields (MuddemalFieldDefinition)

Field types: text, textarea, number, decimal, date, dropdown, checkbox,
  register (pick a Muddemal register), category (pick a Type of Property).

Field keys:
  key            name sent to the backend
  label          shown to the user
  required       must be filled in
  store          'column': a MuddemalProperty column; 'extra': kept in extra_fields
  row            fields with the same row number sit side by side
  flex           share of the row's width
  default        starting value; 'today' for today's date
  options        fixed dropdown choices
  options_source dropdown choices from another config (measurement_units, ...)
  compute        'quantity*unit_value': filled in from other fields as they change
  show_if        {"field": <key>, "in": [values]}: shown only for those values
  hide_on_edit   not shown when editing a property
  icon           Material icon name
"""

PROPERTY_FORM = {
    'title_add': 'Add Property to Muddemal Register',
    'title_edit': 'Edit Muddemal Property',
    'submit_add': 'Register Property',
    'submit_edit': 'Save Changes',
    'cancel': 'Cancel',
    'number_sections': True,
    'required_message': '{label} is required',
    'messages': {
        'added': 'Property registered in Muddemal with verified UID.',
        'updated': 'Property updated successfully.',
        'failed': 'Submission failed.',
        'not_configured': 'The property form is not set up yet.',
        'category_fields_empty': 'Standard fields apply for this type of property.',
    },
    'sections': [
        {
            'key': 'register',
            'title': 'Linked Case / CR Register',
            'kind': 'fields',
            'hide_on_edit': True,
            'fields': [
                {'key': 'muddemal_record', 'label': 'Select Case / CR Register', 'type': 'register',
                 'required': True, 'store': 'column', 'icon': 'folder_shared'},
            ],
        },
        {
            'key': 'category',
            'title': 'Type of Property',
            'kind': 'fields',
            'fields': [
                {'key': 'category_code', 'label': 'Select Type of Property', 'type': 'category',
                 'required': True, 'store': 'column', 'icon': 'category'},
                {'key': 'other_property_type', 'label': 'Specify Other Property Type', 'type': 'text',
                 'required': True, 'store': 'extra', 'icon': 'edit_note',
                 'show_if': {'field': 'category_code', 'in': ['OTHER']}},
            ],
        },
        {
            'key': 'general',
            'title': 'General and Valuation Details',
            'kind': 'fields',
            'fields': [
                {'key': 'description', 'label': 'Description / Item Title', 'type': 'text',
                 'required': True, 'store': 'column', 'row': 1, 'icon': 'description'},
                {'key': 'quantity', 'label': 'Quantity', 'type': 'decimal', 'required': True,
                 'store': 'column', 'row': 2, 'flex': 3, 'default': '1', 'icon': 'format_list_numbered'},
                {'key': 'unit', 'label': 'Unit', 'type': 'dropdown', 'required': True, 'store': 'column',
                 'row': 2, 'flex': 3, 'options_source': 'measurement_units', 'icon': 'straighten'},
                {'key': 'unit_value', 'label': 'Unit Value (₹)', 'type': 'decimal', 'store': 'column',
                 'row': 2, 'flex': 3, 'default': '0', 'icon': 'currency_rupee'},
                {'key': 'total_item_value', 'label': 'Total Value (₹)', 'type': 'decimal', 'required': True,
                 'store': 'column', 'row': 2, 'flex': 4, 'default': '0', 'compute': 'quantity*unit_value',
                 'hint': 'Quantity x Unit Value or Valuation', 'icon': 'account_balance_wallet'},
                {'key': 'owner_name', 'label': 'Owner Name', 'type': 'text', 'store': 'column',
                 'row': 3, 'icon': 'person'},
                {'key': 'seized_from', 'label': 'Seized / Recovered From', 'type': 'text', 'store': 'column',
                 'row': 3, 'icon': 'location_on'},
                {'key': 'seizure_date', 'label': 'Seizure Date', 'type': 'date', 'store': 'column',
                 'row': 4, 'default': 'today', 'icon': 'calendar_today'},
                {'key': 'property_status', 'label': 'Property Status', 'type': 'dropdown', 'required': True,
                 'store': 'column', 'row': 4, 'options_source': 'property_statuses', 'icon': 'shield'},
                {'key': 'fsl_required', 'type': 'checkbox', 'store': 'column', 'row': 5,
                 'label': 'Forensic Science Laboratory (FSL) examination required for this property'},
            ],
        },
        {
            'key': 'category_fields',
            'title': 'Category-Specific Information',
            'kind': 'category_fields',
        },
        {
            'key': 'remarks',
            'kind': 'fields',
            'fields': [
                {'key': 'remarks', 'label': 'Remarks / Custody Notes', 'type': 'textarea',
                 'store': 'column', 'icon': 'notes'},
            ],
        },
    ],
}


def forwards(apps, schema_editor):
    with schema_editor.connection.cursor() as cursor:
        cursor.execute("SET search_path TO maharashtra, public;")
    MuddemalConfig = apps.get_model('muddemal', 'MuddemalConfig')
    MuddemalConfig.objects.update_or_create(
        config_key='property_form',
        defaults={
            'config_value': PROPERTY_FORM,
            'description': 'Layout of the Add / Edit Property form: sections, fields, labels and buttons',
        },
    )


def backwards(apps, schema_editor):
    with schema_editor.connection.cursor() as cursor:
        cursor.execute("SET search_path TO maharashtra, public;")
    MuddemalConfig = apps.get_model('muddemal', 'MuddemalConfig')
    MuddemalConfig.objects.filter(config_key='property_form').delete()


class Migration(migrations.Migration):

    dependencies = [
        ('muddemal', '0005_muddemal_dynamic_configuration'),
    ]

    operations = [
        migrations.RunPython(forwards, reverse_code=backwards),
    ]
