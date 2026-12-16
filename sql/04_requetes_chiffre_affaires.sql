-- Besoin 1 : chiffre d'affaires total du 14 aout 2024
SELECT v.date_jour, COUNT(*) AS nb_articles, SUM(p.prix) AS chiffre_affaires
FROM vente v
JOIN produit p ON p.ean = v.ean
WHERE v.date_jour = DATE '2024-08-14'
GROUP BY v.date_jour;

-- Besoin 2 : top 10 des clients par chiffre d'affaires
SELECT v.customer_id, SUM(p.prix) AS chiffre_affaires
FROM vente v
JOIN produit p ON p.ean = v.ean
WHERE v.date_jour = DATE '2024-08-14'
GROUP BY v.customer_id
ORDER BY chiffre_affaires DESC
LIMIT 10;

-- Besoin 3 : part du chiffre d'affaires encaisse par employe
SELECT e.prenom || ' ' || e.nom AS employe,
       SUM(p.prix) AS chiffre_affaires,
       ROUND(100.0 * SUM(p.prix) / SUM(SUM(p.prix)) OVER (), 2) AS part_pct
FROM vente v
JOIN produit p ON p.ean = v.ean
JOIN employe e ON e.id_employe = v.id_employe
WHERE v.date_jour = DATE '2024-08-14'
GROUP BY e.id_employe, e.prenom, e.nom
ORDER BY chiffre_affaires DESC;
