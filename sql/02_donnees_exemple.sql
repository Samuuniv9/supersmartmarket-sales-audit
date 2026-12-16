-- =====================================================================
-- SuperSmartMarket — données d'exemple, entièrement inventées
-- Remplacent les données de l'exercice, qui ne sont pas publiées.
-- Elles rejouent l'incident en petit : 400 articles vendus et saisis le
-- 14/08/2024, puis 14 articles ajoutés le 15/08 avec la date du 14/08.
-- =====================================================================
BEGIN;

INSERT INTO calendrier
SELECT d, extract(year FROM d), extract(month FROM d), extract(day FROM d),
       (ARRAY['janvier','février','mars','avril','mai','juin','juillet','août',
              'septembre','octobre','novembre','décembre'])[extract(month FROM d)::int],
       date_trunc('month', d)::date, extract(dow FROM d) + 1, 'Q' || extract(quarter FROM d)
FROM generate_series(DATE '2024-08-01', DATE '2024-08-31', INTERVAL '1 day') AS g(d);

-- 50 produits ; 5 codes ont perdu leurs zéros initiaux, comme dans le constat C4
INSERT INTO produit
SELECT CASE WHEN n <= 5 THEN (90000000000 + n)::text ELSE (2000000000000 + n)::text END,
       'Catégorie ' || (n % 5 + 1), 'Rayon ' || (n % 10 + 1), 'Produit exemple ' || n,
       round((1 + n * 0.37)::numeric, 2)
FROM generate_series(1, 50) AS n;

INSERT INTO client
SELECT 'CUST-' || lpad(n::text, 12, '0'), DATE '2024-01-01' + n
FROM generate_series(1, 30) AS n;

INSERT INTO employe
SELECT md5('employe' || n), 'employe' || n, CASE WHEN n = 1 THEN 'Adélie' ELSE 'Prénom' || n END,
       'Exemple' || n, DATE '2023-01-01' + n, md5('exemple' || n), 'employe' || n || '@supersmartmarket.fr'
FROM generate_series(1, 5) AS n;

INSERT INTO vente
SELECT 'VENTE' || lpad(n::text, 8, '0'), 't_' || lpad((n % 100 + 1)::text, 4, '0'), DATE '2024-08-14',
       md5('employe' || (n % 5 + 1)), 'CUST-' || lpad((n % 30 + 1)::text, 12, '0'),
       (SELECT ean FROM produit ORDER BY ean OFFSET n % 50 LIMIT 1)
FROM generate_series(1, 414) AS n;

-- Journal : 5 lignes par vente ; les 14 dernières ventes sont saisies le 15/08
INSERT INTO logs (id_user, date_log, action, table_insert, id_ligne, champs, detail, col_sans_nom)
SELECT 'compte_inconnu', CASE WHEN right(v.id_bdd, 8)::int > 400 THEN DATE '2024-08-15' ELSE DATE '2024-08-14' END,
       'INSERT', 'Ventes', v.id_bdd, c.champ, c.valeur,
       CASE WHEN right(v.id_bdd, 8)::int > 400 THEN NULL ELSE 0 END
FROM vente v
CROSS JOIN LATERAL (VALUES ('CUSTUMER_ID', v.customer_id), ('id_employe', v.id_employe), ('EAN', v.ean),
                           ('Date', '45518'), ('ID ticket', v.id_ticket)) AS c(champ, valeur);

-- Prix modifiés : 8 valeurs correctes et 2 dates écrites dans le champ prix
INSERT INTO logs (id_user, date_log, action, table_insert, id_ligne, champs, detail)
SELECT 'compte_inconnu', DATE '2024-08-14', 'UPDATE', 'Produits', ean, 'prix',
       CASE WHEN rang > 8 THEN '2024-08-02 00:00:00' ELSE prix::text END
FROM (SELECT ean, prix, row_number() OVER (ORDER BY ean) AS rang FROM produit) p WHERE rang <= 10;

-- Un mot de passe modifié et la suppression d'un employé inexistant
INSERT INTO logs (id_user, date_log, action, table_insert, id_ligne, champs, detail) VALUES
  ('compte_inconnu', DATE '2024-08-14', 'UPDATE', 'Employé', md5('employe2'), 'hash_mdp', md5('ancien')),
  ('compte_inconnu', DATE '2024-08-14', 'DELETE', 'Employé', 'identifiant_inexistant', NULL, NULL);

COMMIT;
