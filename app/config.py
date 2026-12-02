"""Paramètres de l'application.

Tout ce qui change d'un environnement à l'autre vient des variables
d'environnement : rien n'est écrit en dur, aucun secret n'est versionné.
"""

import os

# Le message affiché en page d'accueil. C'est la ligne que les stagiaires
# modifient pendant l'atelier pour voir leur changement arriver en production.
MESSAGE = "Bienvenue dans l'atelier CI/CD du Cercle FDE"

# Renseignées par le pipeline au moment de la construction de l'image.
VERSION = os.getenv("VERSION_DEPLOYEE", "locale")
DATE_CONSTRUCTION = os.getenv("DATE_CONSTRUCTION", "")

# Renseignée par la plateforme d'hébergement (recette, production...).
ENVIRONNEMENT = os.getenv("ENVIRONNEMENT", "poste local")
