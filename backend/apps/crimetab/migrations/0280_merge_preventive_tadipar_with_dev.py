from django.db import migrations

"""
Migration 0280: merge the two lines of crimetab migrations (no operations)

0256-0279 of the Preventive / Tadipar branch and 0256-0274 of dev both start at 0255.
"""


class Migration(migrations.Migration):

    dependencies = [
        ('crimetab', '0274_theft_fewer_investigation_checks'),
        ('crimetab', '0279_preventive_case_pdf_report'),
    ]

    operations = []
