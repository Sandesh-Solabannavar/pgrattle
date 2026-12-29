FROM python:3.13-slim-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends git gcc g++ make libpq-dev postgresql-client
ADD get.sh /
RUN bash /get.sh peewee https://github.com/coleifer/peewee 9f39aa8de6bbcac21e4ff93e3e2a5844585428aa && pip install --no-cache-dir "psycopg[binary]" psycopg2-binary -e /peewee
