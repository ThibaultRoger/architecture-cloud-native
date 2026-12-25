# Produits, étape 3 : de vrais comptes, en HTTPS

Jusqu'ici, l'appli vérifiait elle-même le mot de passe de deux comptes écrits dans sa configuration. Maintenant, **Keycloak s'occupe des comptes, et l'appli ne voit plus jamais un mot de passe**. Tout passe en HTTPS.

> Chaque étape a sa branche : tu es sur `etape-3`. Documentation des étapes précédentes : [étape 1](README-etape-1.md), [étape 2](README-etape-2.md).

```
             1. « je veux la liste »
Navigateur ───────────────────────────> Appli (https://produits.test)
    │      <─────────────────────────── 2. « va d'abord te connecter »
    │
    │        3. identifiant et mot de passe
    ├─────────────────────────────────> Keycloak (https://auth.produits.test)
    │      <─────────────────────────── 4. un code, valable une seule fois
    │
    │        5. le code
    └─────────────────────────────────> Appli ── 6. échange le code ──> Keycloak
           <─────────────────────────── 7. la liste, au nom d'alice
```

Le code de l'étape 4 passe par le navigateur, mais il ne sert à rien si on le vole : pour l'échanger, il faut aussi le secret que seuls l'appli et Keycloak connaissent. Ce protocole s'appelle OpenID Connect (OIDC).

| | Étape 2 | Étape 3 |
|---|---|---|
| Adresse | `http://produits.test` | `https://produits.test` |
| Comptes | Deux, dans la configuration | Dans Keycloak, avec une console pour les gérer |
| Mot de passe | Vérifié par l'appli, le même pour tous | Vérifié par Keycloak, chacun choisit le sien |
| Déconnexion | De l'appli | De l'appli et de Keycloak |
| `Application` ArgoCD | 1 | 3 : `certificats`, `keycloak`, `produits` |

## Les fichiers à lire

Lis-les dans cet ordre, ils sont commentés.

```
certificats/autorite.yaml          Notre autorité, qui signe les certificats
keycloak/10-postgres.yaml          La base de Keycloak
keycloak/operateur/                L'opérateur officiel, lu chez Keycloak
keycloak/30-keycloak.yaml          « Je veux un Keycloak » : l'opérateur fait le reste
keycloak/40-realm.yaml             Les comptes de départ, et l'appli vue de Keycloak
k8s/22-certificat.yaml             Le certificat de produits.test
k8s/32-app-ingress.yaml            HTTPS, et la redirection du port 80
app/config/packages/security.yaml  La connexion, vue de l'appli
argocd/                            Une Application par dossier
```

**Un opérateur**, c'est un programme qui étend Kubernetes. Tu déclares un objet `Keycloak`, et il crée le StatefulSet, le Service et les sondes à ta place. cert-manager fonctionne pareil avec les objets `Certificate`.

## Passer de l'étape 2 à l'étape 3

Il faut l'étape 2 en service, et environ 2 Go de mémoire disponible (`free -h`, colonne « disponible »). Ferme des onglets si besoin. Tes produits sont conservés, et ceux d'alice restent à son nom.

**1. Termine l'étape 2**

```bash
git push origin main           # main contient déjà l'étape 2, sur ton PC
```

**2. Prépare le PC**

```bash
microk8s enable cert-manager
echo "127.0.0.1 auth.produits.test" | sudo tee -a /etc/hosts
```

cert-manager crée les certificats et les renouvelle tout seul.

**3. Vérifie tout sur ton PC**

```bash
make test
make image
make verifier
```

**4. Pousse, puis attends l'image**

```bash
git add -A                     # tu es sur la branche etape-3
git commit -m "feat: connexion avec Keycloak et HTTPS (étape 3)"
git push -u origin etape-3
```

Quand les trois jobs sont verts dans l'onglet [Actions](https://github.com/ThibaultRoger/architecture-cloud-native/actions) :

```bash
git pull
git log --oneline -1           # « deploy: produits sha-… »
```

N'avance pas avant : l'image de l'étape 2 ne sait pas parler à Keycloak.

**5. Crée les mots de passe**

```bash
make namespace
make secrets
```

Choisis un mot de passe provisoire pour alice et bob. Les Secrets de l'étape 2 ne sont pas modifiés.

**6. Confie le tout à ArgoCD**

```bash
make argocd
make status                    # à relancer jusqu'à Synced et Healthy partout
```

Compte une à deux minutes, plus le téléchargement des images. Keycloak démarre d'abord, puis un Job `produits` importe les comptes : la connexion marche quand il est `Completed` dans le namespace `keycloak`.

**7. Fais accepter l'autorité par ton navigateur**

```bash
make certificat                # écrit ca-locale.crt
```

- **Firefox** : Paramètres, Vie privée et sécurité, Certificats, *Afficher les certificats*, onglet *Autorités*, *Importer*. Coche la confiance pour les sites web.
- **Chromium** : `chrome://certificate-manager`, certificats locaux, puis importe dans les certificats de confiance.

Cette autorité ne peut signer que des noms en `produits.test` et des noms internes au cluster : même volée, elle ne permettrait pas d'imiter un autre site.

**8. Connecte-toi**

Ouvre <https://produits.test>. Tu arrives chez Keycloak : entre `alice` et le mot de passe provisoire, puis choisis le tien.

## La console de Keycloak

```bash
make keycloak-admin            # le compte administrateur provisoire
```

Ouvre <https://auth.produits.test/admin>. Keycloak te conseille de remplacer ce compte provisoire : dans le realm `master`, crée ton propre utilisateur, donne-lui un mot de passe et le rôle `admin`, reconnecte-toi avec, puis supprime `temp-admin`.

Choisis ensuite le realm `Produits` pour gérer les comptes de l'appli.

> **Exception au GitOps.** `40-realm.yaml` sert une seule fois, à la création. Ensuite, les comptes et les réglages vivent dans la base de Keycloak, pas dans Git. Modifier ce fichier ne change plus rien.

## Exercices

**1. Suivre la redirection.** Sans te connecter :

```bash
curl -s --cacert ca-locale.crt -o /dev/null -w '%{redirect_url}\n' https://produits.test/ | tr '&?' '\n\n'
```

Retrouve `client_id`, `redirect_uri` et `code_challenge`. Dans le navigateur, l'onglet Réseau des outils de développement montre la suite, jusqu'au `code` renvoyé à `/oidc/callback`.

**2. Créer un compte sans toucher au code.** Dans la console, ajoute `carol` au realm `Produits`, avec un mot de passe temporaire. Connecte-toi avec elle dans une fenêtre privée et ajoute un produit : il porte son nom.

**3. Couper Keycloak.** Connecte-toi avec alice, puis :

```bash
kubectl -n keycloak delete pod keycloak-0
```

Recharge la liste : alice continue de travailler, car sa session est dans MySQL. Dans une fenêtre privée, en revanche, personne ne peut se connecter pendant 30 à 45 secondes. Un second Keycloak (`instances: 2`) prendrait le relais, au prix d'environ 600 Mo de mémoire.

**4. Trouver qui répare.**

```bash
kubectl -n keycloak scale statefulset/keycloak --replicas=0
kubectl -n keycloak get statefulset keycloak
```

Le nombre revient à 1 aussitôt, même si Keycloak redémarre. Cette fois, ce n'est pas ArgoCD : ce StatefulSet n'est pas dans Git. C'est l'opérateur, qui compare sans arrêt le cluster à l'objet `Keycloak`.

**5. Perdre un certificat.**

```bash
kubectl -n produits delete secret produits-tls
kubectl -n produits get secret produits-tls
```

cert-manager en a déjà fabriqué un autre. Regarde ses dates avec `kubectl -n produits describe certificate produits`.

**6. Essayer d'entrer par la fenêtre.** Depuis un pod quelconque :

```bash
kubectl run sonde --rm -i --restart=Never --image=busybox:1.37 -- sh -c '
  sleep 1
  for c in "keycloak-service.keycloak 8443" "postgres.keycloak 5432" "mysql.produits 3306"; do
    nc -z -w 3 $c && echo "$c joignable" || echo "$c bloqué"
  done'
```

Tout est bloqué. Cherche quel fichier bloque quoi : deux règles sont dans des `NetworkPolicy`, la troisième dans `30-keycloak.yaml`.

**7. Repartir des comptes de départ.** Dans la console, supprime le realm `Produits`, puis :

```bash
kubectl -n keycloak delete keycloakrealmimport produits
```

ArgoCD recrée cet objet, et l'opérateur réimporte le realm. Si tu oublies de supprimer le realm d'abord, l'import se termine sans rien changer.

## Quand ça coince

```bash
make status
kubectl -n keycloak get keycloak keycloak -o jsonpath='{.status.conditions}'; echo
kubectl -n keycloak logs keycloak-0 --tail=30
kubectl -n keycloak logs job/produits --tail=30       # l'import des comptes
make logs                                             # l'appli
```

| Symptôme | Cause probable |
|---|---|
| Le navigateur affiche un avertissement de sécurité | L'autorité n'est pas importée : étape 7 ci-dessus. |
| `auth.produits.test` est introuvable | La ligne manque dans `/etc/hosts`. |
| « La connexion a échoué » sur toutes les adresses | MicroK8s est arrêté : `microk8s start`, puis attends deux minutes. |
| `no available server` | Keycloak démarre ou redémarre, et Kubernetes le sait : attends 30 à 60 secondes. |
| `Bad Gateway` pendant plus d'une minute | Keycloak est arrêté, et Kubernetes ne le sait pas : [voir ci-dessous](#bad-gateway-alors-que-tout-semble-aller-bien). |
| « Client introuvable » ou « page introuvable » chez Keycloak | L'import des comptes n'est pas fini : attends le Job `produits`. |
| Keycloak refuse l'adresse de redirection | L'adresse doit être exactement `https://produits.test`. |
| « Connexion impossible » dans l'appli | `make logs`. Le plus souvent, le secret de l'appli diffère de celui de Keycloak : le realm a été importé avec un autre Secret. Fais l'exercice 7. |
| `no matches for kind "Certificate"` dans ArgoCD | cert-manager n'est pas installé : étape 2 ci-dessus, puis `make sync`. |
| `CreateContainerConfigError` | Les Secrets manquent : `make secrets`. |
| Les nouveaux pods de l'appli plantent juste après `make argocd` | L'image de l'étape 3 n'est pas encore publiée : étape 4 ci-dessus. |
| Tout devient lent, des pods redémarrent | Le PC manque de mémoire : `free -h`, puis ferme des onglets. |
| Tous les pods redémarrent d'un coup | MicroK8s redémarre quand les adresses IP du PC changent : à la sortie de veille, ou quand un projet Docker Compose crée ou supprime un réseau. [Un réglage](#microk8s-redémarre-à-la-sortie-de-veille) devrait l'éviter. |
| `argocd-applicationset-controller` redémarre sans fin | Il manque sa définition, trop grosse pour un `apply` classique : `kubectl apply --server-side -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.4.5/manifests/crds/applicationset-crd.yaml` |

Les commandes `kubectl` supposent l'alias `kubectl='microk8s kubectl'`, dans ton `~/.bashrc`.

### Bad Gateway alors que tout semble aller bien

Traefik répond, mais Keycloak est arrêté derrière lui. Pourtant, `make status` affiche `keycloak-0` en `1/1 Running`, et ArgoCD le dit `Healthy`.

C'est le **kubelet** qui est bloqué. Cet agent de Kubernetes surveille les conteneurs du PC : il relance ceux qui s'arrêtent et met à jour l'état des pods. Sans lui, Keycloak n'est pas relancé, et l'état affiché date d'avant la panne.

Pour le confirmer, compte ses erreurs des deux dernières minutes :

```bash
journalctl -u snap.microk8s.daemon-kubelite --since "-2 min" | grep -c 'Error updating node status'
```

`0` : le kubelet va bien, cherche ailleurs. Une dizaine : il est bloqué. Redémarre alors MicroK8s :

```bash
microk8s stop
microk8s start                 # seul, sans le stop, il ne change rien
make status                    # après deux minutes
```

Tous les pods redémarrent, et les données sont conservées. Keycloak peut échouer une première fois, le temps que le réseau interne réponde : il repart seul.

La cause est très probablement un manque de mémoire, qui fige tout le cluster pendant une minute ou deux. Pour l'éviter, garde un œil sur `free -h`, ferme des onglets, et lance `microk8s stop` quand tu ne travailles pas sur le projet.

### MicroK8s redémarre à la sortie de veille

Quand l'adresse IP du PC change, MicroK8s refait son certificat et redémarre tout. Il arrive qu'il ne s'en relève pas : plus aucune adresse ne répond, jusqu'à `microk8s start`. Un fichier vide lui demande de ne plus réagir :

```bash
touch /var/snap/microk8s/current/var/lock/no-cert-reissue
```

Pour revenir en arrière, supprime ce fichier. Il ne convient pas si tu pilotes le cluster depuis un autre PC : le certificat ne suivrait plus ta nouvelle adresse.

> **À confirmer.** Ce réglage est en place depuis le 25 décembre 2026, mais aucune sortie de veille ne l'a encore mis à l'épreuve.

## Livrer, et changer d'étape

Pour livrer, rien ne change : `git pull`, tes modifications, `make test`, puis `git push`. Tout est expliqué dans le [README de l'étape 2](README-etape-2.md#livrer-au-quotidien).

| Branche | Contenu | Déployée par ArgoCD |
|---|---|---|
| `etape-1`, `etape-2` | Les étapes passées, figées | Non |
| `etape-3` | L'étape en cours : tu travailles ici | Oui |
| `main` | La dernière étape terminée | Non |

Pour voir tout ce que l'étape 3 a changé : `git diff etape-2 etape-3`.

## Repartir de zéro

`make clean` supprime tout, **y compris les produits et les comptes Keycloak**. L'autorité, elle, reste dans le cluster : pas besoin de la réimporter dans le navigateur. Pour réinstaller :

```bash
make namespace
make secrets
make argocd
```

## Ce qui manque volontairement

- **Des sauvegardes** : étape 4. Il y a maintenant deux bases à sauvegarder, celle des produits et celle des comptes.
- **Des rôles** : tous les utilisateurs ont les mêmes droits. Keycloak sait gérer des rôles et des groupes, l'appli ne les lit pas encore.
- **Une déconnexion immédiate partout** : si tu désactives un compte dans Keycloak, une session déjà ouverte dans l'appli continue jusqu'à son expiration. La déconnexion *back-channel* règle ce point.
- **Un certificat reconnu par tous** : avec un vrai nom de domaine, Let's Encrypt remplacerait notre autorité. Seul l'émetteur changerait.
- **Les Secrets dans Git** : toujours créés à la main.
