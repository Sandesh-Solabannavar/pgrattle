FROM php:8.4-cli-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends git unzip libpq-dev postgresql-client libzip-dev && docker-php-ext-install pgsql pdo_pgsql zip
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer
ADD get.sh /
RUN bash /get.sh orm https://github.com/doctrine/orm 2153ccb10d3891fb2d8c25fab5c625b7621717bb && cd /orm && COMPOSER_ALLOW_SUPERUSER=1 COMPOSER_ROOT_VERSION=3.6.0 composer install --no-interaction
