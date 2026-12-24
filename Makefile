# Raccourcis de l'étape 3. Le README explique ce que fait chaque commande.
# On ne déploie pas d'ici : c'est « git push » qui livre, et ArgoCD qui applique.
KUBECTL ?= microk8s kubectl
IMAGE := produits:locale
TEST := docker compose -f compose.test.yaml
# Les dossiers suivis par ArgoCD.
DOSSIERS := certificats keycloak k8s
# Doit suivre la version de Kubernetes du cluster. Le second emplacement décrit
# les objets ajoutés par cert-manager, Keycloak et Traefik.
KUBECONFORM := ghcr.io/yannh/kubeconform:v0.8.0 -strict -summary -kubernetes-version 1.35.0 \
	-skip CustomResourceDefinition -schema-location default \
	-schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'

export KUBECTL

# Dans « a | b », une erreur de a doit aussi arrêter make.
SHELL := bash
.SHELLFLAGS := -o pipefail -c

.PHONY: help test image manifests verifier namespace secrets argocd sync status logs certificat keycloak-admin argocd-ui clean

help: ## Affiche cette aide
	@grep -hE '^[a-z-]+:.*##' $(MAKEFILE_LIST) | awk -F ':.*## ' '{printf "  make %-15s %s\n", $$1, $$2}'

test: ## Lance les tests, avec une vraie base MySQL
	$(TEST) run --build --rm tests; code=$$?; $(TEST) down --volumes; exit $$code

image: ## Construit l'image et vérifie qu'elle démarre
	docker build -t $(IMAGE) app
	./scripts/tester-image.sh $(IMAGE)

manifests: ## Affiche ce qu'ArgoCD va appliquer (DOSSIERS=keycloak pour un seul)
	@for d in $(DOSSIERS); do $(KUBECTL) kustomize $$d || exit 1; echo "---"; done

verifier: ## Vérifie les manifests
	@for d in $(DOSSIERS); do echo "$$d :"; $(KUBECTL) kustomize $$d | docker run --rm -i $(KUBECONFORM) || exit 1; done

namespace: ## Crée les namespaces (une seule fois)
	$(KUBECTL) apply -f k8s/00-namespace.yaml -f keycloak/00-namespace.yaml

secrets: ## Crée les mots de passe qui manquent
	./scripts/creer-secrets.sh

argocd: ## Confie les trois dossiers à ArgoCD
	$(KUBECTL) apply -f argocd/

sync: ## Demande à ArgoCD de relire Git tout de suite
	$(KUBECTL) -n argocd annotate application $(notdir $(basename $(wildcard argocd/[ck]*.yaml))) produits argocd.argoproj.io/refresh=normal --overwrite

status: ## Montre l'état vu par ArgoCD, puis celui du projet
	$(KUBECTL) -n argocd get applications
	$(KUBECTL) -n keycloak get keycloaks,pods,certificates
	$(KUBECTL) -n produits get pods,jobs,certificates,ingress

logs: ## Suit les logs des pods de l'appli
	$(KUBECTL) -n produits logs -l app=produits -f --prefix --tail=20

certificat: ## Écrit ca-locale.crt, à ajouter dans ton navigateur
	$(KUBECTL) -n cert-manager get secret ca-locale -o jsonpath='{.data.tls\.crt}' | base64 -d > ca-locale.crt
	@openssl x509 -in ca-locale.crt -noout -subject -enddate -fingerprint -sha256

keycloak-admin: ## Affiche le compte administrateur provisoire de Keycloak
	@$(KUBECTL) -n keycloak get secret keycloak-initial-admin \
		-o go-template='{{range $$cle, $$valeur := .data}}{{$$cle}} : {{$$valeur | base64decode}}{{"\n"}}{{end}}'

argocd-ui: ## Ouvre l'accès à l'interface d'ArgoCD, sur https://localhost:8443
	$(KUBECTL) -n argocd port-forward service/argocd-server 8443:443

# Les Applications d'abord : sinon ArgoCD recrée aussitôt ce qu'on supprime.
# Puis le verrou qu'ArgoCD a pu laisser sur la migration, s'il a été interrompu :
# avec lui, le namespace resterait bloqué en « Terminating ».
clean: ## Supprime tout, données de MySQL et comptes Keycloak compris
	$(KUBECTL) -n argocd delete application produits keycloak certificats --ignore-not-found
	@$(KUBECTL) -n produits patch job produits-migration --type=merge -p '{"metadata":{"finalizers":null}}' 2>/dev/null || true
	$(KUBECTL) delete namespace produits --ignore-not-found
	$(KUBECTL) kustomize keycloak | $(KUBECTL) delete --ignore-not-found -f -
	$(KUBECTL) kustomize certificats | $(KUBECTL) delete --ignore-not-found -f -
