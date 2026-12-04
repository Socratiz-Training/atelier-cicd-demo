# Déploiement (CD) — Azure App Service

Décision du 02/12/2026 : déploiement sur **Azure App Service**, base
**Azure Database for PostgreSQL**. Mise en place le 03/12/2026.

## Le chemin d'un changement

```
pull request ──► CI (lint + tests) ──► fusion sur main
    ──► recette : image construite, poussée dans l'ACR, déployée sur training-staging
    ──► approbation humaine dans GitHub (environnement « prod »)
    ──► production : la MÊME image, déployée sur training-prod
```

Chaque déploiement se termine par une vérification : le workflow attend que
`/api/info` annonce le commit fusionné. Sinon, il passe au rouge.

| Environnement | Adresse | Valeur de `ENVIRONNEMENT` |
|---|---|---|
| recette | https://training-staging.azurewebsites.net | `recette` |
| production | https://training-prod.azurewebsites.net | `production` |

## Principe

Une fois formé, un FDE ne touche ni au code ni au portail Azure : il donne ses
instructions à Claude, relit la pull request et la fusionne, puis approuve le
passage en production. La configuration Azure ci-dessous a été faite **une fois,
par un administrateur**, avec `infra/creer-environnement-formation.sh`.

## Ce qui existe dans Azure

Tout est dans le groupe de ressources `training-rg` (tenant Socratiz,
abonnement « Azure subscription 1 »), étiqueté `project=training`.

| Ressource | Nom | Rôle |
|---|---|---|
| Plan App Service | `training-plan` (B1 Linux) | **partagé** par toutes les Web Apps de la formation, stagiaires compris |
| Web Apps | `training-staging`, `training-prod` | l'application, en conteneur |
| Registre d'images | `socratiztrainingacr` | les images construites par la CI (`atelier-cicd-demo:<commit>`) |
| Coffre de secrets | `socratiz-training-kv` | **tous** les secrets : `database-url-staging`, `database-url-prod`, `pg-admin-password` |
| PostgreSQL | `socratiz-training-pg` (B1ms, France Sud) | une base et un compte par environnement : `atelier_staging`, `atelier_prod` |
| Identité des Web Apps | `training-webapps-id` | tire les images de l'ACR et lit les secrets du coffre |
| Identités GitHub Actions | `training-gha-staging`, `training-gha-prod` | utilisées par la CI, via OIDC |

Les noms `trainingacr`, `training-kv` et `training-pg` étaient déjà pris
ailleurs dans Azure (ces noms sont uniques au monde), d'où le préfixe `socratiz`.

Le plan, l'ACR, le coffre et PostgreSQL portent un verrou « ne-pas-supprimer ».

### Les secrets

- La Web App lit `DATABASE_URL` **directement dans le Key Vault** (référence
  `@Microsoft.KeyVault(...)`). Le mot de passe n'est ni dans le dépôt, ni dans GitHub.
- GitHub ne contient que le strict minimum pour OIDC. Ce ne sont pas des mots de
  passe, juste des identifiants : `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`,
  `AZURE_SUBSCRIPTION_ID`, en secrets de chaque environnement.
- Les autres réglages sont des variables : `AZURE_ACR_NAME` sur le dépôt,
  `AZURE_WEBAPP_NAME` dans chaque environnement.

### La connexion GitHub → Azure (OIDC)

GitHub présente à Azure un jeton signé qui dit « je suis le dépôt
`Socratiz-Training/atelier-cicd-demo`, environnement `staging` » (ou `prod`). Azure
ne fait confiance qu'à ce jeton précis : aucun autre dépôt, aucune autre branche.

| Identité | Accepte le jeton de | Peut faire |
|---|---|---|
| `training-gha-staging` | environnement `staging` | pousser une image dans l'ACR ; changer l'image de `training-staging` et la redémarrer |
| `training-gha-prod` | environnement `prod` | changer l'image de `training-prod` et la redémarrer, rien d'autre |

Le rôle `training-webapp-deployer` ne donne pas accès aux identifiants Kudu.

### Les environnements GitHub

| Environnement | Branche autorisée | Règle |
|---|---|---|
| `staging` | `main` uniquement | déploiement automatique après fusion |
| `prod` | `main` uniquement | **approbation obligatoire** (relecteur : PaulChvlr) |

## Le rôle des consultants : `training-fde`

Les consultants en formation sont ajoutés au groupe Entra **`training-fde`**. Ce
groupe a les rôles *training-fde* et *Reader* sur `training-rg`, et rien d'autre.

Le rôle `training-fde` ne peut être attribué **que sur `training-rg`**
(`assignableScopes`). En dehors de ce groupe de ressources, un FDE ne voit rien
et ne peut rien faire.

| Un FDE peut | Un FDE ne peut pas |
|---|---|
| créer, configurer, redémarrer, supprimer des Web Apps sur `training-plan` | modifier ou supprimer le plan, l'ACR, le coffre ou PostgreSQL |
| leur attacher l'identité `training-webapps-id` (accès ACR + coffre) | écrire ou supprimer un secret |
| voir les logs, ouvrir Kudu, régler les app settings | pousser une image dans l'ACR |
| lire les secrets du coffre | donner un rôle à quelqu'un, retirer un verrou |
| | créer une identité ou une connexion GitHub (OIDC) |
| | voir ou toucher un autre groupe de ressources |

Ces règles ont été vérifiées le 03/12/2026 avec un compte de test, supprimé ensuite.

**Ajouter un consultant** (administrateur) :

```bash
az ad group member add --group training-fde --member-id <id de l'utilisateur>
```

### Une Web App pour un stagiaire

Dans le portail, ou avec Claude : Web App Linux « conteneur » sur `training-plan`,
identité `training-webapps-id`, image `socratiztrainingacr.azurecr.io/...`, réglage
`WEBSITES_PORT=8000`. Pour que l'image soit tirée avec l'identité :
`acrUseManagedIdentityCreds=true` et `acrUserManagedIdentityID=<clientId de training-webapps-id>`.

## Questions tranchées

1. **Dépôts publics ou privés ?** Ce dépôt est public : l'approbation obligatoire
   avant la production n'est disponible qu'à cette condition avec GitHub Free.
2. **Une identité par stagiaire ou une commune ?** Une identité de déploiement par
   environnement de ce dépôt. Les Web Apps des stagiaires partagent
   `training-webapps-id` pour l'accès à l'ACR et au coffre.
