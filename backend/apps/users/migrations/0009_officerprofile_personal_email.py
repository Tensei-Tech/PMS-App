from django.db import migrations, models

"""
Migration 0009: an officer's personal email (Create Officers form), besides the
government email they sign in with.

users_officerprofile lives in each state schema (e.g. maharashtra) and in
public, where registration mirrors every officer, so the column is added in
every schema that has the table. Idempotent (ADD COLUMN IF NOT EXISTS).
"""


def add_column(apps, schema_editor):
    if schema_editor.connection.vendor != 'postgresql':
        return
    with schema_editor.connection.cursor() as cursor:
        cursor.execute("SELECT table_schema FROM information_schema.tables WHERE table_name = 'users_officerprofile'")
        for (schema,) in cursor.fetchall():
            cursor.execute(
                f'ALTER TABLE "{schema}".users_officerprofile '
                "ADD COLUMN IF NOT EXISTS personal_email VARCHAR(254) NOT NULL DEFAULT ''"
            )


def drop_column(apps, schema_editor):
    if schema_editor.connection.vendor != 'postgresql':
        return
    with schema_editor.connection.cursor() as cursor:
        cursor.execute("SELECT table_schema FROM information_schema.tables WHERE table_name = 'users_officerprofile'")
        for (schema,) in cursor.fetchall():
            cursor.execute(f'ALTER TABLE "{schema}".users_officerprofile DROP COLUMN IF EXISTS personal_email')


class Migration(migrations.Migration):

    dependencies = [
        ('users', '0008_officerprofile_is_biometric_enabled'),
    ]

    operations = [
        migrations.SeparateDatabaseAndState(
            database_operations=[migrations.RunPython(add_column, reverse_code=drop_column)],
            state_operations=[
                migrations.AddField(
                    model_name='officerprofile',
                    name='personal_email',
                    field=models.EmailField(blank=True, default='', max_length=254),
                ),
            ],
        ),
    ]
