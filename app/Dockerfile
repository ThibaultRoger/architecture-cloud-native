# Étape 1 : installer les dépendances PHP.
# Composer reste dans cette étape, il n'arrive jamais en production.
FROM composer:2 AS vendor

WORKDIR /app

# Les dépendances d'abord, le code ensuite : tant que composer.lock ne change
# pas, Docker réutilise cette couche et le build prend quelques secondes.
COPY composer.json composer.lock ./
RUN composer install --no-dev --no-autoloader --no-scripts --no-interaction --prefer-dist --ignore-platform-reqs

COPY . .
RUN composer dump-autoload --no-dev --classmap-authoritative --ignore-platform-reqs


# Étape 2 : l'image qui tourne dans Kubernetes.
FROM dunglas/frankenphp:1-php8.5-trixie

RUN install-php-extensions pdo_mysql

# Le binaire d'origine porte une capacité Linux pour écouter sur le port 80.
# On écoute sur 8080 : on la retire, sinon il refuse de démarrer dans un pod
# auquel on a enlevé toutes les capacités.
RUN setcap -r /usr/local/bin/frankenphp \
    && useradd --uid 10001 --no-create-home --shell /usr/sbin/nologin app \
    && mv "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"

COPY docker/app.ini "$PHP_INI_DIR/conf.d/zz-app.ini"
COPY docker/Caddyfile /etc/caddy/Caddyfile

# Le code appartient à root : l'utilisateur de l'appli peut le lire, pas le modifier.
WORKDIR /app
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
    && APP_SECRET=build APP_VERSION=build POD_NAME=build DEMO_PASSWORD_HASH=build \
       DATABASE_URL=mysql://build:build@build/build \
       php bin/console cache:warmup \
    && rm -rf /tmp/cache

# Un numéro plutôt qu'un nom : Kubernetes peut ainsi vérifier que ce n'est pas root.
USER 10001

EXPOSE 8080

# Dans Kubernetes, ce sont les sondes du Deployment qui surveillent l'appli.
HEALTHCHECK NONE

CMD ["frankenphp", "run", "--config", "/etc/caddy/Caddyfile"]
