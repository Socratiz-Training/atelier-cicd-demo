"""Point d'entrée FastAPI.

Trois routes :
- ``/``        la page d'accueil, à la charte Socratiz ;
- ``/health``  l'état de santé, interrogé par la plateforme après un déploiement ;
- ``/api/info`` la version en ligne, pour vérifier que le bon commit est déployé.
"""

from pathlib import Path

from fastapi import FastAPI, Request
from fastapi.responses import HTMLResponse
from fastapi.staticfiles import StaticFiles
from fastapi.templating import Jinja2Templates

from app import config

DOSSIER = Path(__file__).parent

app = FastAPI(title="Atelier CI/CD · Cercle FDE Socratiz")
app.mount("/static", StaticFiles(directory=DOSSIER / "static"), name="static")
templates = Jinja2Templates(directory=DOSSIER / "templates")

ETAPES = [
    ("Code", "Une branche, un commit, une pull request"),
    ("Intégration", "GitHub Actions lance le lint et les tests"),
    ("Livraison", "Après la fusion, une image Docker est publiée"),
    ("Déploiement", "La nouvelle version part en production"),
]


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
    return templates.TemplateResponse(
        request,
        "index.html",
        {"message": config.MESSAGE, "etapes": ETAPES, **infos()},
    )


@app.get("/health")
def sante() -> dict:
    return {"status": "ok", "version": config.VERSION}


@app.get("/api/info")
def info() -> dict:
    return infos()
