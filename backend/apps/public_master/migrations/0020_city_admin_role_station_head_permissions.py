from django.db import migrations

# City Admins (police commissionerates) were onboarded with role_id
# 'city_admin', but that role had no row and no permissions, so every
# permission check failed for them. It now exists at district level with the
# District Admin's permissions.
#
# Every Station Head is onboarded as 'station_head', which had 10 permissions;
# the older 'station_admin' role (unused) had the station-level ones it lacks
# (station data, station cases, creating officers, IO reminders, reports).
# 'station_head' gets those as well.
#
# Only adds rows and grants; nothing is removed, and running it twice changes
# nothing.


def forwards(apps, schema_editor):
    Role = apps.get_model('public_master', 'Role')
    RolePermission = apps.get_model('public_master', 'RolePermission')

    def grant(role, permission_ids):
        for pid in permission_ids:
            rp, created = RolePermission.objects.get_or_create(
                role=role, permission_id=pid, defaults={'is_granted': True})
            if not created and not rp.is_granted:
                rp.is_granted = True
                rp.save(update_fields=['is_granted'])

    def granted(role_id):
        return list(RolePermission.objects.filter(role_id=role_id, is_granted=True)
                    .values_list('permission_id', flat=True))

    if Role.objects.filter(id='district_admin').exists():
        city, _ = Role.objects.get_or_create(id='city_admin', defaults={
            'name': 'City Admin',
            'level': 'district',
            'description': 'Police commissionerate (city) leadership (CP, Jt.CP, Addl. CP) '
                           'managing the city\'s data, divisions and station heads.',
        })
        grant(city, granted('district_admin'))

    head = Role.objects.filter(id='station_head').first()
    if head and Role.objects.filter(id='station_admin').exists():
        grant(head, granted('station_admin'))


class Migration(migrations.Migration):

    dependencies = [
        ('public_master', '0019_remove_placeholder_divisions'),
    ]

    operations = [
        migrations.RunPython(forwards, migrations.RunPython.noop),
    ]
