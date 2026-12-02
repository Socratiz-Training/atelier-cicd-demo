# Consignes pour Claude — atelier-cicd-demo

Dépôt de formation du Cercle FDE Socratiz (atelier CI/CD).

- Langue : tout en français (code commenté, messages de commit, pull requests, docs).
- Charte Socratiz : les couleurs et la police passent uniquement par les variables
  de `app/static/charte.css` (bleu #1A4C7D, cyan #66BED2, police Bahnschrift).
  Aucune couleur en dur dans les gabarits. Pas de police ni de ressource externe (CDN).
- Jamais de commit direct sur `main` : une branche, une pull request, la CI au vert.
- Avant toute pull request : `ruff check .`, `ruff format --check .` et `pytest`.
- Tout changement visible de la page s'accompagne d'un test.
- Aucun secret dans le dépôt : configuration par variables d'environnement.
- Données fictives uniquement.
