FROM python:3.13-slim-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends git gcc g++ make libpq-dev postgresql-client
ADD get.sh /
RUN bash /get.sh tortoise https://github.com/tortoise/tortoise-orm a09273419a66e92aff1a98156e465b13536c4cb1 && pip install --no-cache-dir -e "/tortoise[asyncpg,psycopg]" pytest pytest-xdist pytest-asyncio pytest-cov pydantic pytz ptpython asyncclick httpx asgi-lifespan fastapi starlette sanic sanic-testing quart uvicorn tomlkit anyio "psycopg[binary,pool]"
RUN bash /get.sh piccolo https://github.com/piccolo-orm/piccolo 61680ceb8eb11d15cbef9caacd75ef527f3df3d6 && cd /piccolo && python -m venv /piccolo/venv && venv/bin/pip install --no-cache-dir -e . -r requirements/test-requirements.txt -r requirements/extras/postgres.txt -r requirements/extras/orjson.txt
