#!/usr/bin/env bash
# Démarre l'image avec les mêmes restrictions que dans Kubernetes (lecture seule,
# aucune capacité, utilisateur non root) et vérifie qu'elle répond.
set -euo pipefail

IMAGE="${1:?Indique une image, par exemple : $0 produits:locale}"

conteneur="$(docker run --detach --read-only --tmpfs /tmp:mode=1777 \
    --cap-drop ALL --security-opt no-new-privileges \
    --env APP_SECRET=test --env POD_NAME=test --env DEMO_PASSWORD_HASH=test \
    --env DATABASE_URL=mysql://test:test@absente:3306/test \
    --publish 127.0.0.1::8080 "$IMAGE")"
trap 'docker rm --force "$conteneur" >/dev/null' EXIT

adresse="$(docker port "$conteneur" 8080/tcp)"
for _ in $(seq 20); do
    if curl --silent --fail --max-time 2 "http://$adresse/health/live" >/dev/null; then
        echo "L'image $IMAGE démarre et répond."
        exit 0
    fi
    sleep 1
done

echo "L'image $IMAGE ne répond pas. Ses logs :" >&2
docker logs "$conteneur" >&2
exit 1
