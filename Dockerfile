# Pinned to the PHP minor the locked dependencies support. `latest` moved to
# PHP 8.6, which lcobucci/jwt 5.6 (via symfony/mercure-bundle) rejects, so
# `composer install` failed in the entrypoint and the app never started.
# Bump the PHP minor here together with composer.lock.
FROM dunglas/frankenphp:1-php8.5

RUN install-php-extensions pdo_pgsql intl zip opcache

COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

WORKDIR /app

COPY docker/entrypoint.sh /usr/local/bin/nubit-entrypoint.sh
RUN chmod +x /usr/local/bin/nubit-entrypoint.sh

ENTRYPOINT ["/usr/local/bin/nubit-entrypoint.sh"]
# Setting a new ENTRYPOINT clears any CMD inherited from the base image —
# restated here so the container still boots FrankenPHP the same way it did
# before this entrypoint wrapper existed.
CMD ["--config", "/etc/frankenphp/Caddyfile", "--adapter", "caddyfile"]

ENV SERVER_NAME=:80
