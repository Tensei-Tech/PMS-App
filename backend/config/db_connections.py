"""
How long Django keeps a database connection open for reuse (CONN_MAX_AGE).

Opening a connection to Supabase costs several network round trips (TCP, TLS,
login); with CONN_MAX_AGE=0 every request paid that. Reuse is safe on the
session pooler (port 5432) or a direct connection, where a client keeps its
own server session. On the transaction pooler (port 6543) consecutive queries
can land on different server sessions, so a SET search_path made for one
tenant could apply to another tenant's queries: reuse is forced off there.

Under `manage.py runserver` the default is 0: the dev server handles each
request in a new thread, so a kept connection is never reused, it just holds
one of the team's 30 shared session-pooler slots for up to a minute after the
request (EMAXCONNSESSION "max clients reached"). Gunicorn (Render) keeps a
fixed set of threads and keeps the 60 s reuse. DB_CONN_MAX_AGE still wins.
"""
import os
import sys

DEFAULT_CONN_MAX_AGE = 60
TRANSACTION_POOLER_PORT = '6543'


def _is_runserver(argv):
    return len(argv) > 1 and argv[1] == 'runserver'


def conn_max_age_for(port, env=None, argv=None):
    """Seconds to keep a connection open, from DB_CONN_MAX_AGE (default 60,
    0 under runserver)."""
    env = os.environ if env is None else env
    argv = sys.argv if argv is None else argv
    default = 0 if _is_runserver(argv) else DEFAULT_CONN_MAX_AGE
    raw = str(env.get('DB_CONN_MAX_AGE', default)).strip()
    try:
        age = max(int(raw), 0)
    except ValueError:
        sys.stderr.write(f"DB_CONN_MAX_AGE={raw!r} is not a whole number; using {DEFAULT_CONN_MAX_AGE}\n")
        age = DEFAULT_CONN_MAX_AGE
    if age and str(port).strip() == TRANSACTION_POOLER_PORT:
        sys.stderr.write(
            "Database port 6543 is Supabase's transaction pooler; connection reuse is "
            "turned off to keep tenant search_path isolated. Use the session pooler "
            "(port 5432) for faster requests.\n"
        )
        return 0
    return age


def apply_conn_max_age(databases, env=None, argv=None):
    """Set CONN_MAX_AGE on every PostgreSQL database in a DATABASES dict."""
    for db in databases.values():
        if db.get('ENGINE') == 'django.db.backends.postgresql':
            db['CONN_MAX_AGE'] = conn_max_age_for(db.get('PORT'), env, argv)
    return databases
