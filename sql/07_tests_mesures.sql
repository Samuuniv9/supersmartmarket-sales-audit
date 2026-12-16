-- =====================================================================
-- SuperSmartMarket — Mission 3 : tests des mesures correctives
-- Rejoue les incidents des logs et montre la réaction du prototype.
-- Tout est annulé à la fin (ROLLBACK) : la base reste propre et le test rejouable.
-- Lire les lignes NOTICE : « OK » = comportement attendu.
-- =====================================================================
BEGIN;

-- T1 (M1) EAN : tous à 13 chiffres → attendu 0
SELECT COUNT(*) AS ean_pas_13_chiffres FROM produit WHERE ean !~ '^[0-9]{13}$';

-- T2 (M2) Les 136 « dates écrites dans le prix » et un prix négatif sont refusés
DO $$ BEGIN
  UPDATE produit SET prix = -1 WHERE ean = (SELECT ean FROM produit LIMIT 1);
  RAISE NOTICE 'ÉCHEC T2a : prix négatif accepté';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK T2a : prix négatif refusé (%)', SQLERRM;
END $$;
DO $$ BEGIN
  EXECUTE 'UPDATE produit SET prix = ''2024-08-02 00:00:00'' WHERE ean = (SELECT ean FROM produit LIMIT 1)';
  RAISE NOTICE 'ÉCHEC T2b : date acceptée dans le prix';
EXCEPTION WHEN others THEN RAISE NOTICE 'OK T2b : date refusée dans le prix (%)', SQLERRM;
END $$;

-- T3 (M3, M7) Le CA du 14/08 ne bouge plus quand un prix change
SELECT chiffre_affaires AS ca_avant FROM v_ca_journalier WHERE date_jour = DATE '2024-08-14';  -- 284243.88
UPDATE produit SET prix = prix * 2;                                                             -- tous les prix doublent
SELECT (SELECT chiffre_affaires FROM v_ca_journalier WHERE date_jour = DATE '2024-08-14') AS ca_vue_stable,      -- 284243.88
       (SELECT SUM(p.prix) FROM vente v JOIN produit p ON p.ean = v.ean WHERE v.date_jour = DATE '2024-08-14')
                                                                                            AS ca_ancien_calcul; -- 568487.76

-- T4 (M4) Rejouer l'incident du 15/08 : on clôture le 14/08 puis on ajoute une vente datée du 14/08
INSERT INTO periode_cloturee (date_jour) VALUES (DATE '2024-08-14');
DO $$ BEGIN
  INSERT INTO vente (id_bdd, id_ticket, date_jour, id_employe, customer_id, ean)
  SELECT 'TEST0000000000000000000000000000001', id_ticket, date_jour, id_employe, customer_id, ean FROM vente LIMIT 1;
  RAISE NOTICE 'ÉCHEC T4 : vente ajoutée à une journée clôturée';
EXCEPTION WHEN raise_exception THEN RAISE NOTICE 'OK T4 : %', SQLERRM;
END $$;
DO $$ BEGIN
  DELETE FROM vente WHERE id_bdd = (SELECT id_bdd FROM vente LIMIT 1);
  RAISE NOTICE 'ÉCHEC T4b : suppression acceptée';
EXCEPTION WHEN raise_exception THEN RAISE NOTICE 'OK T4b : %', SQLERRM;
END $$;

-- T5 (M6, M5) Correction légitime : passe par la procédure, avec motif tracé
-- Les identifiants viennent des données chargées : aucune valeur réelle n'est écrite ici.
DO $$ DECLARE e VARCHAR; c VARCHAR; p VARCHAR; BEGIN
  SELECT id_employe, customer_id, ean INTO e, c, p FROM vente LIMIT 1;
  CALL corriger_vente('TEST0000000000000000000000000000002', 't_9999', DATE '2024-08-14', e, c, p, 'oubli');
  RAISE NOTICE 'ÉCHEC T5a : motif trop court accepté';
EXCEPTION WHEN raise_exception THEN RAISE NOTICE 'OK T5a : %', SQLERRM;
END $$;
DO $$ DECLARE e VARCHAR; c VARCHAR; p VARCHAR; BEGIN
  SELECT id_employe, customer_id, ean INTO e, c, p FROM vente LIMIT 1;
  CALL corriger_vente('TEST0000000000000000000000000000002', 't_9999', DATE '2024-08-14', e, c, p,
                      'Ticket papier saisi en retard, validé par le responsable');
  RAISE NOTICE 'OK T5b : correction acceptée avec un motif';
END $$;
SELECT table_nom, action, cle, utilisateur, motif, apres ->> 'prix_unitaire' AS prix_du_jour
FROM journal_audit WHERE table_nom = 'vente' ORDER BY id_audit DESC LIMIT 1;

-- T6 (M9, M8) Droits : la BI lit les vues, ne voit pas les mots de passe, n'écrit pas
DO $$ BEGIN
  SET LOCAL ROLE ssm_lecture_bi;
  PERFORM 1 FROM v_ca_journalier LIMIT 1;
  RAISE NOTICE 'OK T6a : la BI lit le chiffre d''affaires';
  BEGIN
    PERFORM hash_mdp FROM employe LIMIT 1;
    RAISE NOTICE 'ÉCHEC T6b : la BI lit les mots de passe';
  EXCEPTION WHEN insufficient_privilege THEN RAISE NOTICE 'OK T6b : mots de passe inaccessibles à la BI';
  END;
  BEGIN
    DELETE FROM vente WHERE false;
    RAISE NOTICE 'ÉCHEC T6c : la BI peut supprimer';
  EXCEPTION WHEN insufficient_privilege THEN RAISE NOTICE 'OK T6c : la BI ne peut pas supprimer de ventes';
  END;
  RESET ROLE;
END $$;
DO $$ BEGIN
  SET LOCAL ROLE ssm_caisse;
  BEGIN
    UPDATE produit SET prix = prix WHERE false;
    RAISE NOTICE 'ÉCHEC T6d : la caisse peut changer un prix';
  EXCEPTION WHEN insufficient_privilege THEN RAISE NOTICE 'OK T6d : la caisse ne peut pas changer un prix';
  END;
  RESET ROLE;
END $$;

-- T7 (ACID) Un ticket de 2 articles dont le 2e est faux : rien n'est enregistré
DO $$ BEGIN
  INSERT INTO vente (id_bdd, id_ticket, date_jour, id_employe, customer_id, ean)
  VALUES ('TEST0000000000000000000000000000003', 't_8888', DATE '2024-08-16',
          (SELECT id_employe FROM employe LIMIT 1), (SELECT customer_id FROM client LIMIT 1), (SELECT ean FROM produit LIMIT 1)),
         ('TEST0000000000000000000000000000004', 't_8888', DATE '2024-08-16',
          (SELECT id_employe FROM employe LIMIT 1), 'CUST-INEXISTANT00', (SELECT ean FROM produit LIMIT 1));
  RAISE NOTICE 'ÉCHEC T7';
EXCEPTION WHEN foreign_key_violation THEN RAISE NOTICE 'OK T7 : ticket refusé en entier (atomicité)';
END $$;
SELECT COUNT(*) AS lignes_ticket_t_8888 FROM vente WHERE id_ticket = 't_8888';   -- attendu 0

ROLLBACK;   -- annule tous les tests
