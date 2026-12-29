FROM node:22-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends postgresql-client socat unixodbc libpq-dev
ADD get.sh /
ENV COREPACK_ENABLE_DOWNLOAD_PROMPT=0 NODE_OPTIONS=--max-old-space-size=6000
RUN corepack enable
RUN bash /get.sh kysely https://github.com/kysely-org/kysely 1706527d02b12f5e4e70ec3c6736422801f9019b && cd /kysely && pnpm install --frozen-lockfile && npx tsc && npx tsc -p test/node
RUN bash /get.sh sequelize https://github.com/sequelize/sequelize a68aa8af2f0ab9e5839b2becd99752784e7e9e9f && cd /sequelize && yarn install --immutable
# What sqlite3 comes with needs a newer glibc.
RUN cd /sequelize/node_modules/sqlite3 && npx --yes node-gyp rebuild && cd /sequelize && yarn build
RUN bash /get.sh drizzle https://github.com/drizzle-team/drizzle-orm 3bcb6a27ec1f4f1602aeeb0af2f5aec61010d72d && cd /drizzle && pnpm install --frozen-lockfile && pnpm build:orm
