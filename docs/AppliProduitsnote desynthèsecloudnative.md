# Appli Produits : note de synthèse cloud native

25 déc. 2026 · @Thibault

> Étape en cours : **3, Keycloak et HTTPS**. Les notes des étapes 1 et 2 sont archivées à côté de celle-ci, avec les suffixes `-etape-1` et `-etape-2`.

## L’essentiel

Les étapes 1 et 2 sur 5 sont terminées : l’appli Symfony et MySQL tournent sur MicroK8s, sur le PC de Thibault, et un `git push` suffit pour livrer. L’étape 3 est en service depuis le 24 décembre : Keycloak gère les comptes, et tout passe en HTTPS.

- **But** : apprendre l’architecture cloud native et Kubernetes, en commençant avec MicroK8s sur un PC Ubuntu.
- **Appli** : des utilisateurs se connectent, saisissent des produits dans un formulaire et consultent la liste.
- **Demandé par Thibault** : PHP, MySQL, un dump quotidien vers un bucket S3, le code sur GitHub, Keycloak pour les identités et Dagster pour les jobs. Les autres choix de cette note sont des recommandations de Claude.
- **Prochaine action** : terminer l’étape 3, avec la connexion d’alice dans le navigateur puis les exercices 3, 4 et 7 du README.

## Cloud native : la définition à retenir

Une application cloud native est conçue pour exploiter l’élasticité, l’automatisation et les ressources jetables du cloud. Ce n’est pas une application pensée pour un serveur fixe, puis déplacée telle quelle.

| Pilier | Principe | Dans ce projet |
| --- | --- | --- |
| Conteneurs | Le même paquet, du poste de dev à la prod | Une image FrankenPHP pour l’appli |
| Orchestration | Kubernetes place, redémarre et multiplie les pods | MicroK8s, deux pods pour l’appli |
| Services découplés | Des composants reliés par le réseau, remplaçables | Appli, bases, identités et jobs séparés |
| Infrastructure déclarative | On décrit l’état voulu, sans rien patcher à la main | Manifests YAML dans Git, appliqués par ArgoCD |
| CI/CD | Des livraisons petites, fréquentes et réversibles | GitHub Actions pour livrer, `git revert` pour revenir en arrière |
| Observabilité | Logs, métriques et traces prévus dès le départ | Logs JSON et sondes de santé |
| Conception pour la panne | Sans état, contrôles de santé, arrêt propre | Sessions dans MySQL, arrêt progressif des pods |

Trois idées fausses à écarter :

- **« Hébergé dans le cloud » suffit.** Un monolithe posé sur une VM n’est pas cloud native, alors qu’une appli sur un MicroK8s local peut l’être.
- **Il faut des microservices.** Un monolithe modulaire, sans état et déployé automatiquement remplit déjà presque tous les critères.
- **C’est toujours mieux.** Le gain en souplesse se paie en complexité, souvent excessive pour une petite appli à charge stable.

Le bon test : si une instance disparaît en pleine journée, le système se répare-t-il seul, sans que les utilisateurs le remarquent ?

## L’architecture cible sur MicroK8s

Tout tourne dans un seul cluster, sur le PC. L’appli ne garde rien sur son disque : les données vivent dans les bases et dans le bucket.

*Diagram: L’étape 3 ajoute Keycloak, sa base et les certificats (Architecture cible sur MicroK8s, par étape)*

+ Cluster MicroK8s
  + Ingress Traefik · Porte d’entrée HTTPS du cluster · Étape 1 (Livré à l’étape 1)
  + ArgoCD · Applique le dépôt · Étape 2 (Livré à l’étape 2)
  + cert-manager · Crée et renouvelle les certificats · Étape 3 (En cours)
  + Opérateur Keycloak · Installe et répare Keycloak · Étape 3 (En cours)
  + Keycloak · Comptes, connexion · Étape 3 (En cours)
  + Appli PHP · Symfony, deux pods · Étape 1 (Livré à l’étape 1)
  + Dagster · Planifie les jobs · Étape 4 (À venir, ou extérieur au cluster)
  + PostgreSQL · Base de Dagster · Étape 4 (À venir, ou extérieur au cluster)
  + PostgreSQL · Base de Keycloak · Étape 3 (En cours)
  + MySQL · Produits, sessions · Étape 1 (Livré à l’étape 1)
  + Job de dump · Un pod par dump · Étape 4 (À venir, ou extérieur au cluster)
  + SeaweedFS · Bucket S3 local · Étape 4 (À venir, ou extérieur au cluster)
+ Navigateur · Les utilisateurs sur produits.test (À venir, ou extérieur au cluster)
+ GitHub · Code et images · Étape 2 (Livré à l’étape 2, extérieur au cluster)
+ Navigateur → Ingress Traefik
+ ArgoCD → GitHub (ArgoCD vient lire le dépôt)
+ ArgoCD → Appli PHP, MySQL, opérateur Keycloak et PostgreSQL
+ Opérateur Keycloak → Keycloak
+ cert-manager → Ingress Traefik et Keycloak (certificats)
+ Ingress Traefik → Keycloak
+ Ingress Traefik → Appli PHP
+ Ingress Traefik → Dagster
+ Appli PHP → Keycloak (en direct, sans repasser par l’ingress)
+ Dagster → PostgreSQL · Base de Dagster
+ Keycloak → PostgreSQL · Base de Keycloak
+ Appli PHP → MySQL
+ Dagster → Job de dump
+ MySQL → Job de dump
+ Job de dump → SeaweedFS

Une visite entre par l’ingress et arrive sur l’un des deux pods de l’appli. Si la personne n’est pas connectée, l’appli l’envoie chez Keycloak, qui la renvoie avec un code à usage unique. L’appli échange ce code contre l’identité, et ne voit jamais le mot de passe. Chaque jour, Dagster lancera un job qui lit MySQL et dépose le dump dans le bucket.

Une livraison suit un autre chemin. Un `git push` déclenche GitHub Actions, qui teste, publie l’image et écrit sa version dans Git. ArgoCD lit ce changement et met le cluster à jour. GitHub n’a donc jamais accès au cluster.

## Les choix et leurs raisons

Le fil conducteur : rester simple partout où la complexité n’apprend rien. Keycloak et Dagster sont surdimensionnés pour cette appli, mais ils font partie de ce que Thibault veut apprendre.

| Sujet | Choix | Raison |
| --- | --- | --- |
| Découpage | Une seule appli Symfony | Des microservices n’apporteraient ici que de la complexité |
| Serveur PHP | FrankenPHP | Le serveur web et PHP dans un seul conteneur, sans duo Nginx et PHP-FPM |
| Framework | Symfony 8.2 | Version récente, mais [maintenue seulement jusqu’en juillet 2027](https://symfony.com/releases/8.2) : prévoir la 8.3 |
| Sessions | Dans MySQL | Deux pods les partagent, et un redéploiement ne déconnecte personne |
| Schéma de la base | Un Job de migration séparé | Au démarrage de l’appli, les migrations se lanceraient une fois par pod |
| Dépôt | Un seul, pour le code et les manifests | Plus simple à suivre seul ; deux dépôts servent surtout à séparer les droits de deux équipes |
| Branches | Une par étape, et `main` pour la dernière étape terminée | Chaque étape reste consultable et comparable ; ArgoCD suit la branche en cours |
| Version de l’image | Le numéro du commit | Depuis le bas de page, on retrouve le code exact |
| Manifests | Kustomize | Intégré à kubectl et à ArgoCD ; la version s’écrit à un seul endroit |
| Ordre du déploiement | Les vagues d’ArgoCD : MySQL, migration, appli | Une migration ratée bloque la nouvelle version, l’ancienne continue de servir |
| Tests | Dans des conteneurs, avec une vraie base MySQL | Le même résultat sur le PC et dans GitHub Actions |
| Images | GHCR, en public | Le code est déjà public, et le cluster n’a besoin d’aucun mot de passe |
| Bases de données | MySQL pour l’appli, PostgreSQL pour Keycloak et Dagster | Chaque service possède sa base |
| Entrée du cluster | Traefik | C’est [l’ingress de MicroK8s depuis la version 1.35](https://canonical.com/microk8s/docs/addon-ingress) |
| Installation de Keycloak | Son opérateur officiel, version 26.8.4 | On déclare « un Keycloak », l’opérateur crée et répare les pods |
| Connexion dans l’appli | `oidc_login`, intégré à Symfony 8.2 | Aucune dépendance tierce à suivre |
| Certificats | cert-manager, avec une autorité locale limitée à nos noms | Let’s Encrypt ne peut pas vérifier `produits.test` ; en production, seul l’émetteur changerait |
| Identifiant des utilisateurs | Le nom d’utilisateur de Keycloak | Les produits déjà créés par alice restent à son nom |
| Découpage dans ArgoCD | Une `Application` par dossier : `certificats`, `keycloak`, `produits` | Keycloak et l’appli évoluent à des rythmes différents |
| S3 local | SeaweedFS | Le dépôt communautaire de MinIO est [archivé depuis avril 2026](https://contabo.com/blog/minio-alternatives/) |
| Dump quotidien | Un Job planifié, hors de l’appli | Un cron dans le conteneur PHP se lancerait une fois par pod |

Pour une mise en production plus tard, garder MySQL en service managé, hors du cluster. Sans cluster existant sur AWS, viser ECS Express Mode plutôt qu’App Runner, [fermé aux nouveaux clients](https://docs.aws.amazon.com/apprunner/latest/dg/apprunner-availability-change.html).

## Étape 1 : terminée

L’appli et MySQL ont été déployées à la main sur MicroK8s 1.35.6, avec les images officielles, puis une version 0.2.0 a été livrée. Le détail est dans la note archivée, et le code sur la branche Git `etape-1`.

## Étape 2 : terminée

Un `git push` déclenche les tests, publie l’image et met à jour la version dans Git, puis ArgoCD déploie. Deux modifications ont été livrées ainsi, la seconde sans aucun clic. Le détail est dans la note archivée, et le code sur la branche Git `etape-2`.

## Étape 3 : en service, pas encore terminée

Le dépôt contient maintenant l’autorité locale, Keycloak avec son opérateur et sa base, la connexion OIDC dans l’appli et un README avec sept exercices. GitHub Actions et ArgoCD ont tout installé sur MicroK8s le 24 décembre, et l’appli redirige bien vers Keycloak.

**Vérifié sur le PC et sur des clusters k3s jetables**, avec les mêmes versions de Traefik, de cert-manager et d’ArgoCD que dans MicroK8s :

- Le parcours complet d’alice : redirection, mauvais mot de passe refusé, changement obligatoire du mot de passe provisoire, ajout d’un produit à son nom, déconnexion des deux côtés.
- Le passage de l’étape 2 à l’étape 3 par ArgoCD en 13 secondes, images déjà téléchargées : aucune coupure mesurée, même pod MySQL.
- L’installation de Keycloak par ArgoCD, dans le bon ordre, en une minute.
- Une panne de Keycloak : les personnes connectées continuent, les nouvelles connexions attendent 30 à 45 secondes.
- L’isolation réseau : depuis un autre namespace, Keycloak et les deux bases sont injoignables.
- La suppression d’un certificat, la remise à zéro des comptes et `make clean`.

**Pas encore vérifié** :

- Le parcours complet d’alice sur MicroK8s, avec ArgoCD et Keycloak ensemble : faute de mémoire, les clusters jetables les ont testés séparément.
- L’import de l’autorité dans Firefox ou Chromium, et la console de Keycloak à la souris.

**Mesuré** : Keycloak occupe environ 600 Mo, son opérateur 200 Mo, et l’import des comptes 500 à 600 Mo de plus pendant une demi-minute.

### Les deux pannes du 25 décembre

Les fichiers de l’étape 3 ne sont pas en cause, mais la mémoire que prend Keycloak rend la seconde plus probable. Le README explique comment les reconnaître et les réparer.

| | 14 h 51 | 17 h 32 |
|---|---|---|
| Dans le navigateur | « La connexion a échoué » partout | `Bad Gateway` chez Keycloak |
| Cause | Le PC sort de veille et change d’adresse IP. MicroK8s redémarre, puis reste arrêté après un plantage de `containerd` | Le cluster se fige, très probablement faute de mémoire. Keycloak est arrêté pour être relancé, mais le kubelet se bloque avant de le faire |
| Réparation | `microk8s start` | `microk8s stop`, puis `microk8s start` |
| Prévention | Le fichier `no-cert-reissue`, à confirmer à la prochaine sortie de veille | Surveiller la mémoire, arrêter MicroK8s quand il ne sert pas |

**La leçon** : l’état d’un pod n’est que la dernière nouvelle donnée par le kubelet. S’il se tait, `Running` et `Healthy` peuvent être faux, et seul un test de l’adresse elle-même dit la vérité.

## La feuille de route en cinq étapes

Chaque étape ajoute une brique à un système qui marche déjà. Les deux premières sont terminées, la troisième est en cours. Chaque étape a sa branche `etape-X`, et le README comme cette note sont archivés avec le suffixe `-etape-X`.

1. **Les bases (terminée).** L’appli et MySQL, avec des manifests écrits à la main : c’est là qu’on apprend le plus sur Kubernetes.
2. **GitOps (terminée).** GitHub Actions teste, construit l’image, la pousse sur GHCR et met à jour la version dans Git. ArgoCD vient chercher le changement, donc le PC n’est pas exposé sur Internet.
3. **Keycloak (en cours).** Installation par son opérateur, avec sa base PostgreSQL et HTTPS. Le formulaire de connexion et le mot de passe commun disparaissent.
4. **Le dump quotidien.** Pour les deux bases, MySQL et PostgreSQL. D’abord un `CronJob` Kubernetes, puis Dagster, pour voir ce que l’orchestrateur apporte : historique, relances et alertes.
5. **La casse volontaire.** Supprimer des pods, déployer une version défectueuse, restaurer un dump.

## Les pièges à garder en tête

Les premiers viennent des étapes 2 et 3, les suivants attendent à l’étape 4.

**GitOps et ArgoCD**

- ArgoCD ne lit que les dépôts Git au format SHA-1. Un dépôt GitHub créé en SHA-256 reste `Unknown`, et il faut le [recréer](https://github.com/argoproj/argo-cd/issues/19462).
- La synchronisation est automatique, mais pas immédiate : ArgoCD relit Git toutes les 3 à 4 minutes.
- Un Job créé à la main sous le même nom que la migration est pris pour un intrus : ArgoCD le supprime et saute la première migration. Il faut donc le supprimer avant.
- Pendant une migration, l’ancienne version de l’appli tourne encore. Une migration doit donc rester compatible avec elle : ajouter une colonne d’abord, supprimer l’ancienne à la livraison suivante.
- Revenir en arrière avec `git revert` ramène l’ancienne appli, pas l’ancien schéma de la base.
- Sans adresse IP publique, un ingress reste `Progressing` pour ArgoCD. Une annotation lui dit de l’ignorer.
- Un pod tout neuf peut être refusé par une `NetworkPolicy` pendant une seconde. La migration attend donc que MySQL réponde.

**MicroK8s**

- Il redémarre dès que les adresses IP du PC changent, donc à chaque sortie de veille, et à chaque réseau Docker créé ou supprimé, même par un autre projet. Les pods reviennent en général seuls en une minute environ, mais pas toujours : le 25 décembre, MicroK8s est resté arrêté. Le fichier `no-cert-reissue`, décrit dans le README, devrait l’éviter.
- Quand la mémoire manque, le kubelet peut se bloquer sans que rien ne l’indique : les pods restent affichés `Running`, même arrêtés.

**Keycloak et HTTPS**

- Son adresse publique est écrite dans tous les jetons : elle doit être la même pour tout le monde. Les pods, eux, lui parlent par son adresse interne, grâce à l’option `hostname.backchannelDynamic`.
- Symfony refuse de parler à un fournisseur d’identité en HTTP simple, même à l’intérieur du cluster. Le certificat de Keycloak couvre donc aussi son adresse interne.
- La ressource `KeycloakRealmImport` [crée un realm, mais ne le met jamais à jour](https://www.keycloak.org/operator/realm-import). Ensuite, les comptes et les réglages vivent dans la base de Keycloak, pas dans Git.
- Dans cet import, `temporary: true` ne force pas le changement du mot de passe. Il faut `requiredActions: [UPDATE_PASSWORD]`.
- L’opérateur ne déclare pas les restrictions qu’exige un namespace `restricted`. Elles sont ajoutées par un patch pour lui, et par `unsupported.podTemplate` pour Keycloak : à revérifier à chaque mise à jour.
- Ses définitions dépassent 256 Ko, la limite d’un `kubectl apply` classique. ArgoCD les applique avec `ServerSideApply=true`.
- Changer le type d’utilisateur casse les sessions déjà ouvertes. Le cookie de session a donc changé de nom.
- Désactiver un compte dans Keycloak ne ferme pas une session déjà ouverte dans l’appli.

**Dagster et les sauvegardes**

- [Chaque exécution démarre dans son propre Job Kubernetes](https://dagster.io/docs/integrations/libraries/k8s/dagster-k8s) : l’image utilisée doit contenir `mysqldump`.
- L’interface open source n’a pas de connexion. La placer derrière `oauth2-proxy`, relié à Keycloak.
- Un dump par jour peut faire perdre jusqu’à 24 h de saisie. Sur le même disque que la base, ce n’est pas une vraie sauvegarde.
- Une sauvegarde ne vaut que si la restauration a été testée.

**Kubernetes**

- Un Secret est encodé, pas chiffré : jamais en clair dans Git. Sealed Secrets règle ce point.
- MySQL ne lit son mot de passe qu’au tout premier démarrage. Changer le Secret ensuite ne change rien à la base.
- `make clean` supprime tout le projet, données MySQL comprises.
- Sur un seul PC, les pods se réparent, mais il n’y a pas de haute disponibilité : si la machine tombe, tout tombe.

Pour aller plus loin : [les 12 facteurs](https://12factor.net/fr/), la meilleure porte d’entrée côté développeur.
