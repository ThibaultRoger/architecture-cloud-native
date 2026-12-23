#!/usr/bin/env bash
# Crée les Secrets du projet. À lancer une seule fois, avant « make argocd ».
# Ils ne passent jamais par Git : ArgoCD ne les connaît pas et n'y touche pas.
# Les mots de passe techniques sont tirés au hasard et ne quittent pas le cluster.
set -euo pipefail

KUBECTL="${KUBECTL:-microk8s kubectl}"
IMAGE="${IMAGE:?Variable IMAGE absente, par exemple IMAGE=produits:locale}"

if $KUBECTL -n produits get secret mysql-secrets >/dev/null 2>&1; then
    echo "Les Secrets existent déjà : rien n'est modifié."
    echo "MySQL garde le mot de passe reçu à son premier démarrage. Pour repartir de zéro : make clean"
    exit 0
fi

read -rsp "Mot de passe pour les comptes de démonstration alice et bob : " demo_password
echo
if [ "${#demo_password}" -lt 8 ]; then
    echo "Il faut au moins 8 caractères." >&2
    exit 1
fi

# Seule l'empreinte part dans le cluster, jamais le mot de passe lui-même.
demo_hash="$(printf '%s' "$demo_password" \
    | docker run --rm -i "$IMAGE" php -r 'echo password_hash(stream_get_contents(STDIN), PASSWORD_BCRYPT);')"

$KUBECTL create -f - <<EOF
apiVersion: v1
kind: Secret
metadata:
  name: produits-secrets
  namespace: produits
stringData:
  app-secret: "$(openssl rand -hex 32)"
  demo-password-hash: '$demo_hash'
---
apiVersion: v1
kind: Secret
metadata:
  name: mysql-secrets
  namespace: produits
stringData:
  root-password: "$(openssl rand -hex 24)"
  password: "$(openssl rand -hex 24)"
EOF
