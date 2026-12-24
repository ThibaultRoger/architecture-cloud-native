# Produits, étape 2 : livrer avec Git

> **Archive de l'étape 2.** Son code est sur la branche `etape-2`. L'étape en cours est dans [README.md](README.md).

À l'étape 1, tu déployais depuis ton PC avec `make`. Maintenant, **Git décrit ce qui doit tourner, et ArgoCD s'en charge**. C'est le principe du GitOps : pour livrer, tu fais un `git push`, et tu ne touches plus au cluster.

> Chaque étape a sa branche. Documentation de l'étape précédente : [étape 1](README-etape-1.md).

```
git push ──> GitHub Actions ──────────────────────> Git <────── ArgoCD ──> MicroK8s
             1. teste                               la version   lit le dépôt et
             2. construit et publie l'image         en service   applique les écarts
             3. écrit la version dans Git
```

GitHub n'accède jamais à ton cluster : c'est ArgoCD qui vient lire Git. Ton PC n'a donc pas besoin d'être exposé sur Internet.

| | Étape 1 | Étape 2 |
|---|---|---|
| Construire l'image | `make image` sur ton PC | GitHub Actions |
| La transporter | `make import` | GHCR, le registre d'images de GitHub |
| Choisir la version | `make version V=0.2.0` | Le numéro du commit, automatiquement |
| Migrer la base | `make migrate` | ArgoCD, avant chaque nouvelle version |
| Déployer | `make app` | ArgoCD |
| Revenir en arrière | `kubectl rollout undo` | `git revert` |

## Les fichiers à lire

Lis-les dans cet ordre, ils sont commentés.

```
app/tests/                       Les tests : connexion, ajout, doublons, sondes
compose.test.yaml                Les tests avec une vraie base MySQL
.github/workflows/appli.yml      Tests, image, version dans Git
.github/workflows/manifests.yml  La vérification des manifests
k8s/kustomization.yaml           Ce qui est déployé, et dans quelle version
k8s/25-migration.yaml            La migration, lancée par ArgoCD entre MySQL et l'appli
argocd/application.yaml          Le lien entre le dépôt et le cluster
```

## Passer de l'étape 1 à l'étape 2

Il faut MicroK8s démarré, l'étape 1 déployée, ArgoCD installé dans le cluster et un dépôt GitHub au format SHA-1, celui par défaut (`git rev-parse --show-object-format` pour vérifier). Tes produits et tes mots de passe sont conservés.

Les commandes `kubectl` de ce README supposent cet alias, à créer une seule fois. Sans lui, `kubectl` cherche un cluster sur `localhost:8080` et échoue :

```bash
echo "alias kubectl='microk8s kubectl'" >> ~/.bashrc && source ~/.bashrc
```

**1. Vérifie tout sur ton PC**

```bash
make test        # les tests, avec une vraie base
make image       # l'image se construit et démarre
make verifier    # les manifests sont valides
```

**2. Pousse sur GitHub**

```bash
git push -u origin etape-1   # l'étape 1, telle qu'elle est aujourd'hui sur main
git add -A                   # tu es sur la branche etape-2
git commit -m "feat: livre avec GitHub Actions et ArgoCD (étape 2)"
git push -u origin etape-2
```

Suis les trois jobs dans l'onglet [Actions](https://github.com/ThibaultRoger/architecture-cloud-native/actions).

**3. Rends l'image publique**

GHCR crée toujours les images en privé, et ArgoCD ne donne pas de mot de passe au cluster. Dans les [réglages de l'image](https://github.com/users/ThibaultRoger/packages/container/architecture-cloud-native%2Fproduits/settings), en bas : *Change visibility*, puis *Public*. C'est définitif, mais l'image ne contient que du code déjà public et aucun secret.

**4. Récupère la version écrite par GitHub Actions**

```bash
git pull
grep newTag k8s/kustomization.yaml      # sha-… au lieu de pas-encore-publiee
```

**5. Confie le projet à ArgoCD**

```bash
kubectl -n produits delete job produits-migration
make argocd
make status
```

La première ligne supprime le Job créé à la main à l'étape 1. Sinon, ArgoCD le prend pour un intrus et saute la première migration.

C'est réussi quand `make status` affiche `Synced` et `Healthy`, et que le bas de page de <http://produits.test> montre une version `sha-…`.

**Voir ArgoCD.** Lance `make argocd-ui`, puis ouvre <https://localhost:8443> (l'avertissement du navigateur est normal). L'utilisateur est `admin`. Si tu n'as jamais changé le mot de passe, le voici :

```bash
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
```

## Livrer, au quotidien

```bash
git pull                     # GitHub Actions a peut-être écrit une version
# … modifie le code …
make test
git commit -am "feat: …" && git push
```

Compte jusqu'à 6 minutes entre ton push et la nouvelle version, sans rien faire : environ 2 minutes pour GitHub Actions, 3 à 4 au plus avant qu'ArgoCD relise Git, puis le déploiement. `make sync` évite l'attente du milieu.

Pour savoir qui a lancé chaque déploiement :

```bash
kubectl -n argocd get application produits \
  -o jsonpath='{range .status.history[*]}{.deployedAt}{" "}{.revision}{" "}{.initiatedBy}{"\n"}{end}'
```

`"automated":true` désigne ArgoCD, `"username":"admin"` désigne un clic sur *Sync*.

## Les branches

| Branche | Contenu | Déployée par ArgoCD |
|---|---|---|
| `etape-1` | L'étape 1, figée | Non |
| `etape-2` | L'étape en cours : tu travailles ici | Oui |
| `main` | La dernière étape terminée, celle que GitHub affiche en premier | Non |

Pour voir tout ce qu'une étape a changé : `git diff etape-1 etape-2`.

Quand l'étape 2 est finie, `main` la rejoint et l'étape 3 part de là :

```bash
git switch etape-2 && git pull
git switch main && git pull && git merge --ff-only etape-2 && git push
git switch -c etape-3
```

Dans la branche `etape-3`, il suffira de changer `targetRevision` dans `argocd/application.yaml`, de pousser, puis de relancer `make argocd` : le cluster passera d'une étape à l'autre.

## Exercices

Garde l'interface d'ArgoCD ouverte à côté.

**1. Livrer sans toucher au cluster.** Change un texte dans `app/templates/`, puis commit et push. Suis les jobs dans GitHub, puis la mise à jour dans ArgoCD. Le bas de page affiche le numéro de ton commit : compare avec `git log --oneline`.

**2. Modifier le cluster à la main.**

```bash
kubectl -n produits scale deployment/produits --replicas=5
kubectl -n produits scale statefulset/mysql --replicas=0
```

En quelques secondes, tout revient comme avant. À l'étape 1, Kubernetes réparait ce que tu avais déclaré. Maintenant, ArgoCD protège aussi la déclaration elle-même. Pour avoir vraiment 3 pods, change `replicas` dans `k8s/30-app-deployment.yaml` et pousse.

**3. Revenir en arrière.** Après l'exercice 1 :

```bash
git pull
git log --oneline -3                 # repère « deploy: produits sha-… »
git revert --no-edit <ce commit>
git push && make sync
```

L'ancienne version revient sans rien reconstruire, car son image est toujours dans GHCR. Et l'historique Git dit qui a changé quoi, et quand.

**4. Laisser la CI bloquer une erreur.** Travaille sur une branche :

```bash
git switch -c essai-casse
sed -i 's/SELECT 1/SELECT rien/' app/src/Controller/HealthController.php
git commit -am "test: casse la sonde" && git push -u origin essai-casse
```

Ouvre une pull request vers `etape-2` (GitHub propose `main` par défaut) : les tests échouent, aucune image n'est publiée et le site ne bouge pas. Ferme-la ensuite, puis `git switch etape-2`.

**5. Protéger MySQL, uniquement par Git.** Pour l'instant, n'importe quel pod du cluster peut joindre la base. Vérifie-le :

```bash
kubectl run sonde --rm -i --restart=Never --image=busybox:1.37 -- \
  sh -c "sleep 1; nc -z -w 3 mysql.produits 3306 && echo joignable || echo bloqué"
```

Crée `k8s/21-mysql-acces.yaml`, ajoute-le à la liste de `k8s/kustomization.yaml`, lance `make verifier`, puis pousse :

```yaml
# Seuls l'appli et sa migration peuvent joindre MySQL.
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: mysql
  namespace: produits
spec:
  podSelector:
    matchLabels:
      app: mysql
  policyTypes: [Ingress]
  ingress:
    - from:
        - podSelector:
            matchExpressions:
              - key: app
                operator: In
                values: [produits, produits-migration]
      ports:
        - port: 3306
```

Relance la sonde : elle est bloquée, et l'appli fonctionne toujours. À l'étape 3, ce fichier est déjà fourni.

## Quand ça coince

```bash
make status                                                # Que voit ArgoCD ?
kubectl -n argocd describe application produits            # Pourquoi ? Lis la fin.
kubectl -n produits logs job/produits-migration            # Et la migration ?
```

| Symptôme | Cause probable |
|---|---|
| `git push` est refusé (`fetch first`) | GitHub Actions a écrit une version entre-temps : `git pull --rebase`, puis `git push`. |
| `ImagePullBackOff` avec `unauthorized` ou `denied` | L'image est encore privée : étape 3 ci-dessus. |
| `ImagePullBackOff` avec `not found` | La version est encore `pas-encore-publiee` : attends la fin de GitHub Actions, puis `make sync`. |
| La nouvelle version n'arrive pas | Vérifie que GitHub Actions a fini, puis patiente 4 minutes ou lance `make sync`. |
| ArgoCD affiche `Unknown` avec `failed to list refs` et `object-format=sha256` | Le dépôt GitHub a été créé en SHA-256, qu'ArgoCD ne sait pas lire. Il faut le recréer en SHA-1 : GitHub ne permet pas de convertir un dépôt. |
| ArgoCD reste en échec après une migration cassée | Pousse un correctif : ArgoCD relit Git à chaque nouvel essai. |
| `CreateContainerConfigError` | Les Secrets manquent : `make secrets`. |
| Des namespaces supprimés reviennent | Une autre `Application` ArgoCD les recrée. Supprime d'abord cette `Application`, et celle qui la crée s'il y en a une (`root`, par exemple). |
| Tous les pods redémarrent d'un coup | MicroK8s redémarre quand les adresses IP du PC changent : à la sortie de veille, ou quand un `docker compose up` ou `down` d'un autre projet crée ou supprime un réseau. Tout revient seul en une minute environ. |

## Repartir de zéro

`make clean` supprime tout, **y compris les données de MySQL**. Pour réinstaller :

```bash
make namespace
make secrets       # avant ArgoCD : les Secrets ne sont pas dans Git
make argocd
```

## Ce qui manque volontairement

- **HTTPS et de vrais comptes** : étape 3, avec Keycloak.
- **Des sauvegardes** : étape 4. D'ici là, n'y mets rien d'important.
- **Les Secrets dans Git** : ils sont toujours créés à la main, car un Secret est encodé, pas chiffré. Sealed Secrets permettrait de les versionner chiffrés.
- **L'analyse des failles et la signature de l'image** : ton dépôt `ci-cd` montre comment les ajouter.
