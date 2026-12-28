FROM php:8.4-cli-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends postgresql-client libpq-dev libzip-dev unzip git && docker-php-ext-install pdo_pgsql pgsql zip pcntl
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer
ADD get.sh /
RUN bash /get.sh laravel https://github.com/laravel/framework c784622ee7ca60c909fe97bd02acbd26bc1df6ac && cd /laravel && composer config version 13.x-dev && COMPOSER_ALLOW_SUPERUSER=1 composer update --ignore-platform-req=ext-ftp --ignore-platform-req=ext-gmp --prefer-stable --prefer-dist --no-interaction --no-progress
