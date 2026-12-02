"""Tests de la base de données, joués sur une vraie base PostgreSQL."""

import psycopg
from fastapi.testclient import TestClient

from app import config, db
from app.main import app


def test_migrations_creent_les_tables(base_vide):
    with psycopg.connect(base_vide) as conn:
        assert db.appliquer_migrations(conn) == [
            "001_deploiements.sql",
            "002_magasins_ventes.sql",
        ]
        tables = {
            ligne[0]
            for ligne in conn.execute(
                "SELECT table_name FROM information_schema.tables WHERE table_schema = 'public'"
            )
        }
    assert {"schema_migrations", "deploiements", "magasins", "ventes"} <= tables


def test_migrations_ne_sont_jouees_qu_une_fois(base_vide):
    with psycopg.connect(base_vide) as conn:
        db.appliquer_migrations(conn)
        assert db.appliquer_migrations(conn) == []


def test_donnees_fictives_completes(base_vide):
    with psycopg.connect(base_vide) as conn:
        db.appliquer_migrations(conn)
        assert conn.execute("SELECT count(*) FROM magasins").fetchone()[0] == 6
        # 6 magasins × 14 jours × 3 rayons
        assert conn.execute("SELECT count(*) FROM ventes").fetchone()[0] == 252


def test_un_redemarrage_ne_duplique_pas_le_deploiement(base_vide):
    with psycopg.connect(base_vide) as conn:
        db.appliquer_migrations(conn)
        db.enregistrer_deploiement(conn, "abc1234def", "recette")
        db.enregistrer_deploiement(conn, "abc1234def", "recette")
        assert conn.execute("SELECT count(*) FROM deploiements").fetchone()[0] == 1


def test_le_demarrage_note_la_version_et_la_page_l_affiche(base_vide):
    with TestClient(app) as client:
        assert client.get("/health").json()["base"] == "ok"
        page = client.get("/").text
    assert 'data-testid="journal"' in page
    assert config.VERSION[:7] in page
