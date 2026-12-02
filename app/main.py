"""Point d'entrée FastAPI.

Trois routes :
- ``/``        la page d'accueil, à la charte Socratiz ;
- ``/health``  l'état de santé, interrogé par la plateforme après un déploiement ;
- ``/api/info`` la version en ligne, pour vérifier que le bon commit est déployé.

Au démarrage, si une base est configurée, l'application applique les
migrations SQL puis note sa version dans le journal des déploiements.
"""

import logging
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI, Request
from fastapi.responses import HTMLResponse
from fastapi.staticfiles import StaticFiles
from fastapi.templating import Jinja2Templates

from app import config, db

DOSSIER = Path(__file__).parent
journal = logging.getLogger("atelier")


def preparer_base() -> None:
    """Migrations puis journal du déploiement. Une base en panne n'empêche pas de démarrer."""
    if not db.adresse():
        journal.info("Pas de DATABASE_URL : l'application démarre sans base.")
        return
    try:
        with db.connecter() as conn:
            appliquees = db.appliquer_migrations(conn)
            db.enregistrer_deploiement(conn, config.VERSION, config.ENVIRONNEMENT)
        journal.info("Base prête, migrations appliquées : %s", appliquees or "aucune")
    except Exception:
        journal.exception("Base indisponible au démarrage.")


@asynccontextmanager
async def cycle_de_vie(_: FastAPI):
    preparer_base()
    yield


app = FastAPI(title="Atelier CI/CD · Cercle FDE Socratiz", lifespan=cycle_de_vie)
app.mount("/static", StaticFiles(directory=DOSSIER / "static"), name="static")
templates = Jinja2Templates(directory=DOSSIER / "templates")

ETAPES = [
    ("Code", "Une branche, un commit, une pull request"),
    ("Intégration", "GitHub Actions lance le lint et les tests"),
    ("Livraison", "Après la fusion, une image Docker est publiée"),
    ("Déploiement", "La nouvelle version part en production"),
]


def etat_base() -> tuple[str, list[dict]]:
    """Renvoie l'état de la base (« ok », « non configurée », « indisponible ») et le journal."""
    if not db.adresse():
        return "non configurée", []
    try:
        with db.connecter() as conn:
            return "ok", db.derniers_deploiements(conn)
    except Exception:
        journal.exception("Lecture de la base impossible.")
        return "indisponible", []


def infos() -> dict:
    """Ce que l'application sait d'elle-même."""
    return {
        "version": config.VERSION,
        "version_courte": config.VERSION[:7],
        "environnement": config.ENVIRONNEMENT,
        "date_construction": config.DATE_CONSTRUCTION,
    }


@app.get("/", response_class=HTMLResponse)
def accueil(request: Request) -> HTMLResponse:
    base, deploiements = etat_base()
    return templates.TemplateResponse(
        request,
        "index.html",
        {
            "message": config.MESSAGE,
            "etapes": ETAPES,
            "base": base,
            "deploiements": deploiements,
            **infos(),
        },
    )


@app.get("/health")
def sante() -> dict:
    base, _ = etat_base()
    return {"status": "ok", "version": config.VERSION, "base": base}


@app.get("/api/info")
def info() -> dict:
    return infos()
