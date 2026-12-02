"""Outils partagés par les tests.

Les tests de base de données ont besoin d'une vraie base PostgreSQL, indiquée
par ``DATABASE_URL`` : la CI en démarre une ; sans elle, ces tests sont sautés.
"""

import os

import psycopg
import pytest
from fastapi.testclient import TestClient

from app.main import app


@pytest.fixture
def client():
    # Le « with » déclenche le démarrage de l'application (migrations, journal).
    with TestClient(app) as c:
        yield c


@pytest.fixture
def base_vide():
    """Une base remise à zéro avant le test : on repart toujours du même état."""
    adresse = os.getenv("DATABASE_URL")
    if not adresse:
        pytest.skip("pas de DATABASE_URL : tests de base sautés")
    with psycopg.connect(adresse, autocommit=True) as conn:
        conn.execute("DROP SCHEMA public CASCADE")
        conn.execute("CREATE SCHEMA public")
    return adresse
