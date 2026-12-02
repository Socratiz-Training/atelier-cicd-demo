-- Données fictives pour s'exercer au SQL : 6 magasins et leurs ventes
-- par rayon sur deux semaines (du 02/11/2026 au 15/11/2026).
-- Les montants sont calculés, pas tirés au hasard : chacun obtient les mêmes résultats.

CREATE TABLE magasins (
    id        SERIAL PRIMARY KEY,
    nom       TEXT NOT NULL,
    ville     TEXT NOT NULL,
    region    TEXT NOT NULL,
    ouverture DATE NOT NULL
);

CREATE TABLE ventes (
    id          SERIAL PRIMARY KEY,
    magasin_id  INTEGER       NOT NULL REFERENCES magasins (id),
    jour        DATE          NOT NULL,
    rayon       TEXT          NOT NULL,
    montant_ttc NUMERIC(10,2) NOT NULL,
    nb_tickets  INTEGER       NOT NULL,
    UNIQUE (magasin_id, jour, rayon)
);

INSERT INTO magasins (nom, ville, region, ouverture) VALUES
    ('Lyon Part-Dieu',      'Lyon',     'Auvergne-Rhône-Alpes', '2015-03-12'),
    ('Nantes Beaulieu',     'Nantes',   'Pays de la Loire',     '2018-09-01'),
    ('Lille Euralille',     'Lille',    'Hauts-de-France',      '2012-05-23'),
    ('Bordeaux Mériadeck',  'Bordeaux', 'Nouvelle-Aquitaine',   '2020-11-04'),
    ('Rennes Alma',         'Rennes',   'Bretagne',             '2016-02-17'),
    ('Grenoble Grand Place','Grenoble', 'Auvergne-Rhône-Alpes', '2019-06-28');

INSERT INTO ventes (magasin_id, jour, rayon, montant_ttc, nb_tickets)
SELECT
    m.id,
    d::date,
    r.rayon,
    round((800 + m.id * 150 + r.coef * 300
           + ((extract(day FROM d)::int * 37 + m.id * 11) % 400))::numeric, 2),
    40 + m.id * 5 + ((extract(day FROM d)::int * 7 + r.coef * 3) % 30)
FROM magasins m
CROSS JOIN generate_series('2026-11-02'::date, '2026-11-15'::date, interval '1 day') AS d
CROSS JOIN (VALUES ('Épicerie', 1), ('Frais', 2), ('Bazar', 0)) AS r (rayon, coef);
