"""Tests de l'application de démonstration.

Ils tournent en local (``pytest``) et dans GitHub Actions à chaque pull request :
une pull request dont les tests échouent ne doit pas être fusionnée.
"""

from fastapi.testclient import TestClient
from markupsafe import escape

from app import config
from app.main import app

client = TestClient(app)


def test_accueil_repond():
    reponse = client.get("/")
    assert reponse.status_code == 200
    assert "text/html" in reponse.headers["content-type"]


def test_accueil_affiche_le_message():
    # La page échappe les caractères spéciaux (une apostrophe devient &#39;).
    assert escape(config.MESSAGE) in client.get("/").text


def test_accueil_est_a_la_charte():
    page = client.get("/").text
    assert "charte.css" in page
    assert "socratiz-blanc-mot.png" in page


def test_ressources_de_la_charte_servies():
    assert client.get("/static/charte.css").status_code == 200
    assert client.get("/static/socratiz-blanc-mot.png").status_code == 200


def test_sante():
    reponse = client.get("/health")
    assert reponse.status_code == 200
    assert reponse.json()["status"] == "ok"


def test_info_donne_la_version():
    donnees = client.get("/api/info").json()
    assert donnees["version"] == config.VERSION
    assert set(donnees) == {"version", "version_courte", "environnement", "date_construction"}
