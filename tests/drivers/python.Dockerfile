FROM python:3.13-slim-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends git gcc g++ make libpq-dev gdal-bin libmemcached-dev locales postgresql-client
RUN pip install --no-cache-dir "psycopg[binary,pool,test]==3.3.11" psycopg2-binary asyncpg greenlet pytest pytest-xdist pytest-asyncio anyio mypy argon2-cffi bcrypt docutils jinja2 numpy pillow pytz pyyaml sqlparse tblib tzdata aiosmtpd asgiref geoip2 selenium python-memcached redis pywatchman pymemcache distro pytest-timeout && pip uninstall -y pytest-randomly pytest-cov
ADD get.sh /
RUN bash /get.sh django https://github.com/django/django f38c858cdb3cb15fc47d1cde5ead505d30f01f6b && pip install --no-cache-dir -e /django
RUN bash /get.sh sqlalchemy https://github.com/sqlalchemy/sqlalchemy 8ef6936594120ae4009bd12b60870924988c927f && pip install --no-cache-dir -e /sqlalchemy
RUN bash /get.sh psycopg https://github.com/psycopg/psycopg 96b0d4b07a059950d5ee211225c8847b3fe62c3a
RUN bash /get.sh asyncpg https://github.com/MagicStack/asyncpg 13b01910da3fe01b8241c31cc86eccb1301a2d39
