from django.db import migrations

"""
Migration 0283: merge the Preventive texts line with dev's newest migrations (no operations)

0281-0282 of the Preventive branch and 0275-0280 of dev (0280_dacoity_robbery_no_cause_of_death)
both continue from 0274 / 0280_merge_preventive_tadipar_with_dev.
"""


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0282_preventive_list_and_pdf_messages'),
        ('crimetab', '0280_dacoity_robbery_no_cause_of_death'),
    ]

    operations = []
