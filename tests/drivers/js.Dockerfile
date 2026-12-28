FROM node:22-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends postgresql-client socat libpq-dev
ADD get.sh /
RUN bash /get.sh node-postgres https://github.com/brianc/node-postgres 1bff52c7df55bb1851e6fc22ff34304183389fb9 && cd /node-postgres && corepack enable && yarn install --frozen-lockfile && yarn build
RUN bash /get.sh postgres.js https://github.com/porsager/postgres 16e660a5445b4a48323403dfb8d39624da4b7bd5 && cd /postgres.js && npm install
RUN bash /get.sh knex https://github.com/knex/knex e25d54bcb707714a17f5a5744eba5c4246bb4d1d && cd /knex && npm install --ignore-scripts && npm run build
