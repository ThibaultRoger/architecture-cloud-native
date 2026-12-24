# Étape « vendor » : installer les dépendances PHP.
# Composer reste dans cette étape, il n'arrive jamais en production.
FROM composer:2 AS vendor

WORKDIR /app

# Les dépendances d'abord, le code ensuite : tant que composer.lock ne change
# pas, Docker réutilise cette couche et le build prend quelques secondes.
COPY composer.json composer.lock ./
RUN composer install --no-dev --no-autoloader --no-scripts --no-interaction --prefer-dist --ignore-platform-reqs

# Dossier par dossier, pour que les tests n'arrivent jamais en production.
COPY bin bin
COPY config config
COPY migrations migrations
COPY public public
COPY src src
COPY templates templates
RUN composer dump-autoload --no-dev --classmap-authoritative --ignore-platform-reqs


# Étape « vendor-test » : la même chose, plus PHPUnit et les tests.
FROM vendor AS vendor-test

COPY phpunit.xml ./
COPY tests tests
RUN composer install --no-scripts --no-interaction --prefer-dist --ignore-platform-reqs


# Étape « base » : PHP et le serveur web, communs aux tests et à la production.
FROM dunglas/frankenphp:1-php8.5-trixie AS base

RUN install-php-extensions pdo_mysql

# Le binaire d'origine porte une capacité Linux pour écouter sur le port 80.
# On écoute sur 8080 : on la retire, sinon il refuse de démarrer dans un pod
# auquel on a enlevé toutes les capacités.
RUN setcap -r /usr/local/bin/frankenphp \
    && useradd --uid 10001 --no-create-home --shell /usr/sbin/nologin app \
    && mv "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"

COPY docker/app.ini "$PHP_INI_DIR/conf.d/zz-app.ini"

WORKDIR /app


# Étape « test » : construite seulement par « make test » (--target test).
FROM base AS test

COPY --from=vendor-test /app /app
RUN echo "<?php return ['APP_ENV' => 'test'];" > .env.local.php

ENV APP_ENV=test \
    APP_BUILD_DIR=/tmp/build \
    APP_CACHE_DIR=/tmp/cache

USER 10001

CMD ["sh", "-c", "php bin/console doctrine:migrations:migrate --no-interaction && php vendor/bin/phpunit"]


# Dernière étape, donc celle que Docker construit par défaut : l'image qui
# tourne dans Kubernetes.
FROM base AS prod

COPY docker/Caddyfile /etc/caddy/Caddyfile

# Le code appartient à root : l'utilisateur de l'appli peut le lire, pas le modifier.
COPY --from=vendor /app /app

# Le conteneur tourne en lecture seule, sauf /tmp. Symfony distingue ce qui est
# calculé une fois au build (BUILD) de ce qu'il écrit en marche (CACHE).
ENV APP_ENV=prod \
    APP_DEBUG=0 \
    APP_BUILD_DIR=/app/var/build \
    APP_CACHE_DIR=/tmp/cache \
    XDG_CONFIG_HOME=/tmp/config \
    XDG_DATA_HOME=/tmp/data

# .env.local.php remplace le fichier .env, absent de l'image. Les valeurs « build »
# ne servent qu'à préchauffer le cache : elles ne sont pas conservées dans l'image.
RUN echo "<?php return ['APP_ENV' => 'prod'];" > .env.local.php \
    && APP_SECRET=build APP_VERSION=build POD_NAME=build \
       DATABASE_URL=mysql://build:build@build/build \
       OIDC_PROVIDER_URI=https://build OIDC_DISCOVERY_URI=https://build \
       OIDC_CLIENT_ID=build OIDC_CLIENT_SECRET=build OIDC_CA_FILE=/build \
       php bin/console cache:warmup \
    && rm -rf /tmp/cache

# La version est gravée dans l'image : l'image et son numéro ne peuvent plus se
# contredire. En dernier, car elle change à chaque build et invalide le cache.
ARG APP_VERSION=locale
ENV APP_VERSION=$APP_VERSION
# Relie l'image au dépôt sur GitHub.
LABEL org.opencontainers.image.source="https://github.com/ThibaultRoger/architecture-cloud-native"

# Un numéro plutôt qu'un nom : Kubernetes peut ainsi vérifier que ce n'est pas root.
USER 10001

EXPOSE 8080

# Dans Kubernetes, ce sont les sondes du Deployment qui surveillent l'appli.
HEALTHCHECK NONE

CMD ["frankenphp", "run", "--config", "/etc/caddy/Caddyfile"]
