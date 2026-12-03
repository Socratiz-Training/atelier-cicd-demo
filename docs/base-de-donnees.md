# La base de données

Une base PostgreSQL, interrogée en SQL standard (les mêmes requêtes se
transposent sur Snowflake). Données fictives uniquement.

## Les règles

| Règle | Pourquoi |
|---|---|
| La structure de la base ne se modifie **jamais à la main** : on ajoute un fichier dans `migrations/` (`003_….sql`), via une branche et une pull request | Le changement est relu, testé par la CI sur une vraie base, puis appliqué tout seul au déploiement, exactement comme le code |
| On ne modifie jamais une migration déjà en production : on en écrit une nouvelle | Chaque base doit pouvoir être reconstruite à l'identique, dans l'ordre |
| En production, on requête avec le compte **en lecture seule** | Une requête mal comprise ne peut rien effacer |
| Claude écrit les requêtes ; le FDE sait les lire, les vérifier, et écrire lui-même des `SELECT` simples | Comprendre ce qu'on demande à la base, sans dépendre d'un développeur |

## Le modèle

| Table | Contenu |
|---|---|
| `magasins` | 6 magasins fictifs : `id`, `nom`, `ville`, `region`, `ouverture` |
| `ventes` | une ligne par magasin, jour et rayon, du 02/11/2026 au 15/11/2026 (252 lignes) : `magasin_id`, `jour`, `rayon`, `montant_ttc`, `nb_tickets` |
| `deploiements` | le journal des mises en ligne, alimenté par l'application : `version`, `environnement`, `deploye_le` |
| `schema_migrations` | les migrations déjà appliquées (technique, ne pas toucher) |

`ventes.magasin_id` renvoie à `magasins.id` : c'est la jointure de base.

## S'exercer : six questions, du plus simple au plus riche

Chaque question donne la requête et le résultat attendu pour vérifier.

**1. Quels magasins sont en Auvergne-Rhône-Alpes ?** (filtrer)
```sql
SELECT nom, ville
FROM magasins
WHERE region = 'Auvergne-Rhône-Alpes'
ORDER BY nom;
```
Attendu : Grenoble Grand Place, Lyon Part-Dieu.

**2. Quel est le chiffre d'affaires de chaque magasin ?** (joindre, regrouper, trier)
```sql
SELECT m.nom, SUM(v.montant_ttc) AS ca_ttc
FROM ventes v
JOIN magasins m ON m.id = v.magasin_id
GROUP BY m.nom
ORDER BY ca_ttc DESC;
```
Attendu : Grenoble Grand Place en tête avec 92 781,00 €.

**3. Quel rayon vend le plus ?** (regrouper sur une colonne)
```sql
SELECT rayon, SUM(montant_ttc) AS ca_ttc, SUM(nb_tickets) AS tickets
FROM ventes
GROUP BY rayon
ORDER BY ca_ttc DESC;
```
Attendu : Frais, 177 752,00 €.

**4. Quel est le panier moyen par magasin ?** (calculer)
```sql
SELECT m.nom, ROUND(SUM(v.montant_ttc) / SUM(v.nb_tickets), 2) AS panier_moyen
FROM ventes v
JOIN magasins m ON m.id = v.magasin_id
GROUP BY m.nom
ORDER BY panier_moyen DESC;
```
Attendu : Grenoble Grand Place, 26,10 €.

**5. Quels ont été les trois meilleurs jours, tous magasins confondus ?** (limiter)
```sql
SELECT jour, SUM(montant_ttc) AS ca_ttc
FROM ventes
GROUP BY jour
ORDER BY ca_ttc DESC
LIMIT 3;
```
Attendu : 09/11, 08/11 et 07/11.

**6. Quelle version est en ligne, et depuis quand ?** (le lien avec le CI/CD)
```sql
SELECT version, environnement, deploye_le
FROM deploiements
ORDER BY deploye_le DESC
LIMIT 1;
```
Attendu : le commit de la dernière fusion sur `main`.

## Mise en place (administrateur, une fois)

**Sur Azure** (fait le 03/12/2026 par `infra/creer-environnement-formation.sh`) :
un serveur « Azure Database for PostgreSQL – Serveur flexible »,
`socratiz-training-pg`, ouvert aux seuls services Azure. Il contient **une base et
un compte par environnement** : `atelier_staging` pour la recette, `atelier_prod`
pour la production. La recette ne peut donc pas toucher aux données de production.

Les requêtes SQL lancées par le script, pour chaque environnement :

```sql
-- Crée le compte de l'application (mot de passe généré, jamais affiché).
CREATE ROLE atelier_staging LOGIN PASSWORD '<généré>';
-- Permet à l'administrateur de créer une base au nom de ce compte.
GRANT atelier_staging TO CURRENT_USER;
-- Crée la base, dont le compte est propriétaire.
CREATE DATABASE atelier_staging OWNER atelier_staging;
-- (dans la base) Donne au compte le schéma « public », où les migrations créent les tables.
ALTER SCHEMA public OWNER TO atelier_staging;
```

L'adresse complète de chaque base, mot de passe compris, est rangée **uniquement**
dans le Key Vault `socratiz-training-kv` (`database-url-staging`,
`database-url-prod`). La Web App la lit directement depuis le coffre :

```
DATABASE_URL = @Microsoft.KeyVault(SecretUri=https://socratiz-training-kv.vault.azure.net/secrets/database-url-staging/)
```

Le mot de passe n'apparaît ni dans le dépôt, ni dans GitHub, ni dans les réglages de la Web App.

**Le compte en lecture seule** pour les FDE, à créer une fois après le premier
déploiement, dans chaque base. Son mot de passe est choisi par l'administrateur
et rangé dans le Key Vault, jamais dans le dépôt :

```sql
CREATE ROLE fde_lecture LOGIN PASSWORD '<mot de passe>';
GRANT CONNECT ON DATABASE atelier_prod TO fde_lecture;
GRANT USAGE ON SCHEMA public TO fde_lecture;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO fde_lecture;
-- Les tables créées par les prochaines migrations seront lisibles aussi.
-- À lancer avec le compte qui applique les migrations (celui de DATABASE_URL).
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO fde_lecture;
```
