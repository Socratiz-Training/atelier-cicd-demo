# atelier-cicd-demo

Atelier FDE Socratiz : de l'idée à la mise en production. Intégration et
déploiement continus (CI/CD) assistés par IA.

Une petite application web, à la charte Socratiz, sert de fil rouge : un
stagiaire modifie le message d'accueil, ouvre une pull request, la CI vérifie,
la fusion publie une nouvelle image, et la page en ligne affiche le nouveau
commit.

## Le chemin d'un changement

```
branche ──► pull request ──► CI (lint + tests) ──► fusion sur main ──► image ACR ──► recette ──► approbation ──► production
                               ▲ bloque si rouge                                      (training-staging)          (training-prod)
```

## Lancer en local

```bash
python -m venv .venv && source .venv/bin/activate
pip install -r requirements-dev.txt
uvicorn app.main:app --reload        # http://localhost:8000
pytest                               # les tests (ceux de la base demandent DATABASE_URL)
ruff check . && ruff format --check .  # le lint
```

## Les routes

| Route | Rôle |
|---|---|
| `/` | page d'accueil à la charte |
| `/health` | état de santé, utilisé après un déploiement |
| `/api/info` | version (commit) et environnement en ligne |

## Le premier exercice

Dans `app/config.py`, changer `MESSAGE`, puis : branche, commit, pull request,
CI au vert, fusion. Après le déploiement, la page affiche le nouveau message et
le nouveau numéro de version.

## Organisation

| Dossier | Contenu |
|---|---|
| `app/` | l'application FastAPI, son gabarit et la charte (`static/charte.css`) |
| `tests/` | les tests, joués par la CI à chaque pull request |
| `.github/workflows/ci.yml` | la CI, la publication de l'image et le déploiement |
| `infra/` | la création de l'environnement Azure de formation et ses rôles (administrateur) |
| `migrations/` | la structure de la base, en fichiers SQL numérotés |
| `docs/base-de-donnees.md` | le modèle, les règles et six requêtes pour s'exercer |
| `docs/deploiement.md` | le déploiement sur Azure App Service, les rôles et les secrets |

Application de formation : données fictives uniquement, aucun secret dans le dépôt.
