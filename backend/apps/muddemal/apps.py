from django.apps import AppConfig


class MuddemalConfig(AppConfig):
    default_auto_field = 'django.db.models.BigAutoField'
    name = 'apps.muddemal'
    verbose_name = 'Digital Muddemal / Property Management'

    def ready(self):
        # Clears the cached settings when one is saved
        from apps.muddemal.services import settings_service  # noqa: F401
