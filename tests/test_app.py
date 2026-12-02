"""Tests de l'application de démonstration.

Ils tournent en local (``pytest``) et dans GitHub Actions à chaque pull request :
une pull request dont les tests échouent ne doit pas être fusionnée.
"""

from markupsafe import escape

from app import config


def test_accueil_repond(client):
    reponse = client.get("/")
    assert reponse.status_code == 200
    assert "text/html" in reponse.headers["content-type"]


def test_accueil_affiche_le_message(client):
    # La page échappe les caractères spéciaux (une apostrophe devient &#39;).
    assert escape(config.MESSAGE) in client.get("/").text


def test_accueil_est_a_la_charte(client):
    page = client.get("/").text
    assert "charte.css" in page
    assert "socratiz-blanc-mot.png" in page


def test_ressources_de_la_charte_servies(client):
    assert client.get("/static/charte.css").status_code == 200
    assert client.get("/static/socratiz-blanc-mot.png").status_code == 200


def test_sante(client):
    reponse = client.get("/health")
    assert reponse.status_code == 200
    assert reponse.json()["status"] == "ok"


def test_info_donne_la_version(client):
    donnees = client.get("/api/info").json()
    assert donnees["version"] == config.VERSION
    assert set(donnees) == {"version", "version_courte", "environnement", "date_construction"}


def test_sans_base_l_application_fonctionne(client, monkeypatch):
    monkeypatch.delenv("DATABASE_URL", raising=False)
    assert client.get("/health").json()["base"] == "non configurée"
    assert "Base de données : non configurée" in client.get("/").text
