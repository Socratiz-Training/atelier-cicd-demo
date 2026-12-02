-- Journal des déploiements : une ligne par version mise en ligne dans un environnement.
-- L'application l'alimente toute seule à son premier démarrage dans une nouvelle version.
CREATE TABLE deploiements (
    id            SERIAL PRIMARY KEY,
    version       TEXT        NOT NULL,
    environnement TEXT        NOT NULL,
    deploye_le    TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (version, environnement)
);
