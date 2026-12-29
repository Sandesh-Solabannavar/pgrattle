FROM node:22-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends postgresql-client
ADD get.sh /
ENV COREPACK_ENABLE_DOWNLOAD_PROMPT=0
RUN corepack enable
RUN bash /get.sh typeorm https://github.com/typeorm/typeorm 908d33f52c3d0f214fad71bb3e0f32da2401a20b && cd /typeorm && pnpm install --frozen-lockfile
RUN bash /get.sh mikro-orm https://github.com/mikro-orm/mikro-orm b093249b06701d5339bd51e4ec3168e9d02b6bcd && cd /mikro-orm && yarn install
RUN cd /typeorm/packages/typeorm && echo '[{"skip":false,"type":"postgres","host":"localhost","port":5432,"username":"postgres","password":"x","database":"typeorm","logging":false}]' > ormconfig.json && npm run compile
