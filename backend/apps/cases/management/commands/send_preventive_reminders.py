from django.core.management.base import BaseCommand
from django.db import transaction

from apps.cases import preventive_reminders as R
from apps.core.tenancy import TenantContext


class Command(BaseCommand):
    help = ('Send the scheduled Preventive reminders to the Investigating Officer of each pending '
            'Preventive case (milestone days, then daily), as the database config '
            'preventive / reminder_config says. Default: every active state.')

    def add_arguments(self, parser):
        parser.add_argument('--schema', action='append', dest='schemas',
                            help='State schema (repeatable). Default: every active state.')

    def handle(self, *args, schemas=None, **options):
        if not schemas:
            from apps.core.state_schema import active_state_schemas
            schemas = active_state_schemas()
        total = 0
        for schema in schemas:
            with TenantContext(schema), transaction.atomic():
                total += R.send_due_reminders()
        self.stdout.write(self.style.SUCCESS(f'Successfully sent {total} Preventive reminders.'))
