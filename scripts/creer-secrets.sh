#!/usr/bin/env bash
# Crée les Secrets du projet. À lancer avant « make argocd ». Un Secret qui existe
# déjà n'est jamais modifié : tu peux relancer ce script sans risque.
#
# Ils ne passent jamais par Git : ArgoCD ne les connaît pas et n'y touche pas.
# Les mots de passe techniques sont tirés au hasard et ne quittent pas le cluster.
set -euo pipefail

KUBECTL="${KUBECTL:-microk8s kubectl}"

existe() { # existe <namespace> <nom>
    [ -n "$($KUBECTL -n "$1" get secret "$2" --ignore-not-found --output name)" ]
}

creer() { # creer <namespace> <nom>, avec les valeurs sur l'entrée standard
    $KUBECTL create -f - <<EOF
apiVersion: v1
kind: Secret
metadata:
  name: $2
  namespace: $1
stringData:
$(cat)
EOF
}

hasard() { openssl rand -hex "$1"; }

if ! existe produits mysql-secrets; then
    creer produits mysql-secrets <<EOF
  root-password: "$(hasard 24)"
  password: "$(hasard 24)"
EOF
fi

if ! existe produits produits-secrets; then
    creer produits produits-secrets <<EOF
  app-secret: "$(hasard 32)"
EOF
fi

if ! existe keycloak keycloak-db; then
    creer keycloak keycloak-db <<EOF
  username: keycloak
  password: "$(hasard 24)"
EOF
fi

# Le secret partagé entre l'appli et Keycloak : la même valeur dans les deux
# namespaces, donc créés ensemble ou pas du tout.
if existe produits produits-oidc && existe keycloak keycloak-realm; then
    echo "Tous les Secrets existent."
    exit 0
elif existe produits produits-oidc || existe keycloak keycloak-realm; then
    echo "Un seul des deux Secrets « produits-oidc » et « keycloak-realm » existe." >&2
    echo "Supprime-le, puis relance : ils doivent contenir la même valeur." >&2
    exit 1
fi

read -rsp "Mot de passe provisoire d'alice et bob (chacun le changera à la première connexion) : " initial
echo
if [ "${#initial}" -lt 8 ] || [[ "$initial" == *[\"\\\$]* ]]; then
    echo "Il faut au moins 8 caractères, sans guillemet double, antislash ni dollar." >&2
    exit 1
fi

client_secret="$(hasard 32)"
creer keycloak keycloak-realm <<EOF
  client-secret: "$client_secret"
  initial-password: "$initial"
EOF
creer produits produits-oidc <<EOF
  client-secret: "$client_secret"
EOF
