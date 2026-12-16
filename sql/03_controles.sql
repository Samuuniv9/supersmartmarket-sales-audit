-- =====================================================================
-- SuperSmartMarket — contrôles après chargement (colonne « attendu » : volumes des données de l’exercice, pas de l’exemple)
-- =====================================================================
-- 1. Volumétrie : lignes chargées = lignes du fichier source
SELECT 'calendrier' AS table_name, COUNT(*) AS nb_lignes, 1999 AS attendu FROM calendrier
UNION ALL SELECT 'produit', COUNT(*), 18040  FROM produit
UNION ALL SELECT 'client',  COUNT(*), 2297   FROM client
UNION ALL SELECT 'employe', COUNT(*), 56     FROM employe
UNION ALL SELECT 'vente',   COUNT(*), 41377  FROM vente
UNION ALL SELECT 'logs',    COUNT(*), 207489 FROM logs;

-- 2. Clés étrangères orphelines : 0 attendu partout (les FK l'imposent)
SELECT
  (SELECT COUNT(*) FROM vente v LEFT JOIN produit p ON p.ean = v.ean WHERE p.ean IS NULL)                         AS orph_produit,
  (SELECT COUNT(*) FROM vente v LEFT JOIN client c ON c.customer_id = v.customer_id WHERE c.customer_id IS NULL)   AS orph_client,
  (SELECT COUNT(*) FROM vente v LEFT JOIN employe e ON e.id_employe = v.id_employe WHERE e.id_employe IS NULL)     AS orph_employe;

-- 3. Période : une seule date de vente dans l'extraction (2024-08-14)
SELECT MIN(date_jour) AS premiere_vente, MAX(date_jour) AS derniere_vente FROM vente;

-- 4. Logs : 2 dates (2024-08-14 et 2024-08-15), 3 actions
SELECT date_log, action, COUNT(*) AS nb FROM logs GROUP BY date_log, action ORDER BY date_log, action;

-- 5. Encodage : « Adélie » = 6 caractères et 7 octets (UTF-8) → accent_correct = t
SELECT prenom, length(prenom) AS nb_caracteres, octet_length(prenom) AS nb_octets,
       prenom = 'Ad' || chr(233) || 'lie' AS accent_correct
FROM employe WHERE prenom LIKE 'Ad%lie';
