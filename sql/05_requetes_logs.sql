-- =====================================================================
-- SuperSmartMarket — Mission 2 : analyse des logs (PJ4) par croisement SQL
-- Base : supersmartmarket (PostgreSQL 18). Résultats attendus en commentaire.
-- =====================================================================

-- Q1. Que contiennent les logs ? Nombre d'opérations par jour, action et table
-- Attendu : 14/08 → INSERT Ventes 199 990, INSERT Client 20, UPDATE Produits 575,
--           UPDATE Employé 7, DELETE Employé 2 ; 15/08 → INSERT Ventes 6 895
SELECT date_log, action, table_insert, COUNT(*) AS nb_operations
FROM logs
GROUP BY date_log, action, table_insert
ORDER BY date_log, action, table_insert;

-- Q2. Une vente = combien de lignes de log ? (une ligne par champ inséré)
-- Attendu : 5 champs (CUSTUMER_ID, id_employe, EAN, Date, ID ticket)
SELECT champs, COUNT(*) AS nb
FROM logs
WHERE table_insert = 'Ventes'
GROUP BY champs;

-- Q3. CAUSE DE L'ÉCART : chiffre d'affaires du 14/08 selon le jour d'insertion
-- Attendu : inséré le 14/08 → 39 998 articles, 275 186,59 € (chiffre vu le 14/08)
--           inséré le 15/08 → 1 379 articles,   9 057,29 € (ajoutés magasins fermés)
--           total 284 243,88 € (chiffre vu le 16/08)
SELECT l.date_log              AS jour_insertion,
       l.col_sans_nom,
       COUNT(*)                AS nb_articles,
       SUM(p.prix)             AS chiffre_affaires
FROM vente v
JOIN logs l    ON l.id_ligne = v.id_bdd
              AND l.table_insert = 'Ventes'
              AND l.champs = 'Date'
JOIN produit p ON p.ean = v.ean
WHERE v.date_jour = DATE '2024-08-14'
GROUP BY l.date_log, l.col_sans_nom
ORDER BY l.date_log;

-- Q4. Les ventes ajoutées le 15/08 portent-elles la date du 14/08 ?
-- Attendu : oui, champ Date = 45518 (numéro de série Excel du 14/08/2024)
SELECT date_log, detail AS date_ecrite, COUNT(*) AS nb
FROM logs
WHERE table_insert = 'Ventes' AND champs = 'Date'
GROUP BY date_log, detail;

-- Q5. Ces articles complètent-ils des tickets déjà existants le 14/08 ?
-- Attendu : 700 tickets touchés le 15/08, tous déjà présents le 14/08
WITH t15 AS (
  SELECT DISTINCT v.id_ticket FROM vente v
  JOIN logs l ON l.id_ligne = v.id_bdd AND l.champs = 'Date' AND l.date_log = DATE '2024-08-15'),
t14 AS (
  SELECT DISTINCT v.id_ticket FROM vente v
  JOIN logs l ON l.id_ligne = v.id_bdd AND l.champs = 'Date' AND l.date_log = DATE '2024-08-14')
SELECT (SELECT COUNT(*) FROM t15) AS tickets_modifies_le_15,
       (SELECT COUNT(*) FROM t15 JOIN t14 USING (id_ticket)) AS deja_presents_le_14;

-- Q6. Qui a fait les opérations ? (utilisateur connu ou non dans EMPLOYE)
-- Attendu : 08c8…az (absent de EMPLOYE) → 207 469 opérations ; 18 employés → 1 ou 2 chacun
SELECT l.id_user,
       e.login,
       (e.id_employe IS NOT NULL) AS employe_connu,
       COUNT(*)                   AS nb_operations
FROM logs l
LEFT JOIN employe e ON e.id_employe = l.id_user
GROUP BY l.id_user, e.login, e.id_employe
ORDER BY nb_operations DESC;

-- Q7. Prix modifiés le 14/08 : valeur écrite et prix actuel
-- Attendu : 575 UPDATE ; 439 prix numériques = prix actuel ; 136 dates écrites dans le champ prix
SELECT (l.detail ~ '^[0-9]+(\.[0-9]+)?$')               AS valeur_numerique,
       COUNT(*)                                          AS nb,
       SUM(CASE WHEN l.detail ~ '^[0-9]+(\.[0-9]+)?$'
                 AND p.prix = l.detail::numeric THEN 1 ELSE 0 END) AS egal_prix_actuel
FROM logs l
JOIN produit p ON p.ean = l.id_ligne
WHERE l.table_insert = 'Produits'
GROUP BY 1;

-- Q8. Poids des produits repricés dans le chiffre d'affaires du 14/08
-- Attendu : 1 303 articles vendus, 8 796,42 € calculés au prix ACTUEL (pas au prix du jour)
SELECT COUNT(*) AS nb_articles, SUM(p.prix) AS ca_au_prix_actuel
FROM vente v
JOIN produit p ON p.ean = v.ean
WHERE v.ean IN (SELECT id_ligne FROM logs WHERE table_insert = 'Produits');

-- Q9. Table EMPLOYE : mots de passe modifiés et suppressions
-- Attendu : 7 UPDATE hash_mdp (hash actuel différent du hash loggé) ;
--           2 DELETE sur des identifiants inexistants (33 caractères)
SELECT l.action, l.id_ligne, length(l.id_ligne) AS longueur_id,
       e.login, (e.hash_mdp = l.detail) AS hash_identique
FROM logs l
LEFT JOIN employe e ON e.id_employe = l.id_ligne
WHERE l.table_insert = 'Employé'
ORDER BY l.action;
