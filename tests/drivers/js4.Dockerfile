FROM node:22-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends postgresql-client
ADD get.sh /
ENV COREPACK_ENABLE_DOWNLOAD_PROMPT=0 NODE_OPTIONS=--max-old-space-size=6000
RUN corepack enable
RUN bash /get.sh postgraphile https://github.com/graphile/crystal d6ed3d50169f47dc2e23634ff51d1715f7b574bd && cd /postgraphile && yarn install --immutable && yarn build
