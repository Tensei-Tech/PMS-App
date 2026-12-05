from django.db import migrations


class Migration(migrations.Migration):
    """Joins the Theft / HBT stolen property migration (0270) and the Assault tab changes (0272)."""

    dependencies = [
        ('crimetab', '0270_theft_hbt_stolen_like_robbery'),
        ('crimetab', '0272_assault_no_hurt_injured'),
    ]

    operations = []
