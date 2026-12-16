#syntax=docker/dockerfile:1

# Two images from one file:
#   dev  (the default, last stage): what compose.yaml runs, with the checkout bind-mounted over /app.
#   prod (`docker build --target prod`): the app and the built frontend inside the image, run as www-data.

# Pinned to the PHP minor the locked dependencies support. `latest` moved to
# PHP 8.6, which lcobucci/jwt 5.6 (via symfony/mercure-bundle) rejects, so
# `composer install` failed in the entrypoint and the app never started.
# Bump the PHP minor here together with composer.lock.
FROM dunglas/frankenphp:1-php8.5 AS base

RUN install-php-extensions pdo_pgsql intl zip opcache

# The upstream image lags Debian's security updates; upgrading here keeps every build current.
RUN apt-get update \
	&& apt-get upgrade -y --no-install-recommends \
	&& rm -rf /var/lib/apt/lists/*

COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

WORKDIR /app

ENV SERVER_NAME=:80

# ---------------------------------------------------------------------------
# Frontend build: the static SPA in frontend/dist.
# ---------------------------------------------------------------------------
FROM node:25-alpine AS frontend_builder

WORKDIR /app/frontend

COPY frontend/package.json frontend/pnpm-lock.yaml ./
RUN corepack enable && pnpm install --frozen-lockfile

COPY frontend/ ./
RUN pnpm build

# ---------------------------------------------------------------------------
# Prod builder: vendor/ without dev dependencies and an authoritative autoloader.
# ---------------------------------------------------------------------------
FROM base AS prod_builder

ENV APP_ENV=prod \
	COMPOSER_ALLOW_SUPERUSER=1

COPY composer.json composer.lock symfony.lock ./
RUN composer install --no-dev --no-autoloader --no-scripts --no-progress --no-interaction

COPY . .

RUN mkdir -p var/cache var/log var/share \
	&& composer dump-autoload --classmap-authoritative --no-dev \
	&& chmod -R g=u var

# ---------------------------------------------------------------------------
# Prod image. Configuration comes from the environment (APP_SECRET, DATABASE_URL, MERCURE_*…): the image holds
# only the placeholders of .env, which App\Security\ProductionReadiness refuses. Migrations are a deploy step:
# `php bin/console doctrine:migrations:migrate --no-interaction` in a one-off container of this image.
# ---------------------------------------------------------------------------
FROM base AS prod

ENV APP_ENV=prod

COPY --from=prod_builder /app /app
COPY --from=frontend_builder /app/frontend/dist /app/frontend/dist
COPY docker/Caddyfile.prod /etc/frankenphp/Caddyfile

# Validate the Caddyfile at build time, so a syntax error fails the image build.
RUN frankenphp adapt --config /etc/frankenphp/Caddyfile --adapter caddyfile >/dev/null

# The release passes its version (`--build-arg APP_VERSION=v1.2.3`); a local build says "dev". Readable from outside
# at /version.txt and inside the container as APP_VERSION.
ARG APP_VERSION=dev
ENV APP_VERSION=${APP_VERSION}
LABEL org.opencontainers.image.version=${APP_VERSION}
RUN printf '%s\n' "${APP_VERSION}" > /app/frontend/dist/version.txt

# Run as www-data (uid 33), not root. FrankenPHP keeps the right to bind port 80 through a file capability; what the
# process writes at runtime belongs to www-data: Caddy's state (/data, /config) and Symfony's var/. setuid/setgid bits
# are dropped.
RUN apt-get update \
	&& apt-get install -y --no-install-recommends libcap2-bin \
	&& setcap cap_net_bind_service=+ep /usr/local/bin/frankenphp \
	&& apt-get purge -y libcap2-bin \
	&& rm -rf /var/lib/apt/lists/* \
	&& mkdir -p /data/caddy /config/caddy /app/var \
	&& chown -R www-data:www-data /data /config /app/var \
	&& (find / -xdev -perm /6000 -type f -exec chmod a-s {} + 2>/dev/null || true)

# Numeric, so a runtime can verify runAsNonRoot.
USER 33

# Caddy answering a static file. A worker or scheduler that runs this image with another command overrides it.
HEALTHCHECK --interval=30s --timeout=5s --start-period=30s --retries=3 \
	CMD ["php", "-r", "exit(false === @file_get_contents('http://localhost/version.txt', context: stream_context_create(['http' => ['timeout' => 3]])) ? 1 : 0);"]

CMD ["frankenphp", "run", "--config", "/etc/frankenphp/Caddyfile"]

# ---------------------------------------------------------------------------
# Dev image: last, so a plain `docker build .` and compose.yaml (`build: .`) get it. Nothing of the app is copied:
# compose.yaml bind-mounts the checkout over /app and the entrypoint installs vendor/ on first start.
# ---------------------------------------------------------------------------
FROM base AS dev

COPY docker/entrypoint.sh /usr/local/bin/nubit-entrypoint.sh
RUN chmod +x /usr/local/bin/nubit-entrypoint.sh

ENTRYPOINT ["/usr/local/bin/nubit-entrypoint.sh"]
# Setting a new ENTRYPOINT clears any CMD inherited from the base image —
# restated here so the container still boots FrankenPHP the same way it did
# before this entrypoint wrapper existed.
CMD ["--config", "/etc/frankenphp/Caddyfile", "--adapter", "caddyfile"]
