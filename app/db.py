"""Accès à la base PostgreSQL.

- L'adresse de la base vient de la variable d'environnement ``DATABASE_URL`` :
  aucun mot de passe dans le dépôt.
- La structure de la base est décrite par les fichiers SQL de ``migrations/``,
  numérotés et appliqués dans l'ordre, une seule fois chacun. On ne modifie
  jamais une migration déjà en production : on en ajoute une nouvelle.
- Sans ``DATABASE_URL``, l'application fonctionne quand même et l'indique.
"""

import os
from pathlib import Path
from zoneinfo import ZoneInfo

import psycopg

DOSSIER_MIGRATIONS = Path(__file__).parent.parent / "migrations"

# Verrou partagé : si deux instances démarrent ensemble, une seule migre.
VERROU_MIGRATIONS = 4_242_001

# La base stocke les dates en UTC ; on les affiche à l'heure de Paris.
FUSEAU = ZoneInfo("Europe/Paris")


def adresse() -> str | None:
    return os.getenv("DATABASE_URL") or None


def connecter() -> psycopg.Connection:
    return psycopg.connect(adresse(), connect_timeout=5)


def appliquer_migrations(conn: psycopg.Connection) -> list[str]:
    """Applique les migrations manquantes et renvoie leurs noms."""
    with conn.transaction():
        conn.execute("SELECT pg_advisory_xact_lock(%s)", (VERROU_MIGRATIONS,))
        conn.execute(
            "CREATE TABLE IF NOT EXISTS schema_migrations ("
            " fichier TEXT PRIMARY KEY,"
            " appliquee_le TIMESTAMPTZ NOT NULL DEFAULT now())"
        )
        deja = {ligne[0] for ligne in conn.execute("SELECT fichier FROM schema_migrations")}
        appliquees = []
        for fichier in sorted(DOSSIER_MIGRATIONS.glob("*.sql")):
            if fichier.name in deja:
                continue
            # Sans paramètre, plusieurs instructions SQL peuvent partir d'un coup.
            conn.execute(fichier.read_text(encoding="utf-8"))
            conn.execute("INSERT INTO schema_migrations (fichier) VALUES (%s)", (fichier.name,))
            appliquees.append(fichier.name)
    return appliquees


def enregistrer_deploiement(conn: psycopg.Connection, version: str, environnement: str) -> None:
    """Note la version en ligne ; un redémarrage de la même version ne crée pas de doublon."""
    with conn.transaction():
        conn.execute(
            "INSERT INTO deploiements (version, environnement) VALUES (%s, %s)"
            " ON CONFLICT (version, environnement) DO NOTHING",
            (version, environnement),
        )


def derniers_deploiements(conn: psycopg.Connection, nombre: int = 5) -> list[dict]:
    lignes = conn.execute(
        "SELECT version, environnement, deploye_le FROM deploiements"
        " ORDER BY deploye_le DESC, id DESC LIMIT %s",
        (nombre,),
    ).fetchall()
    return [
        {
            "version": v[:7],
            "environnement": e,
            "deploye_le": d.astimezone(FUSEAU).strftime("%d/%m/%Y %H:%M"),
        }
        for v, e, d in lignes
    ]
