-- =====================================================================
-- SuperSmartMarket — Mission 3 : mesures correctives dans le prototype
-- À exécuter APRÈS 01 → 03 (base chargée). PostgreSQL 18 / pgAdmin 4 (PSQL).
-- Chaque bloc répond à un constat du rapport d'audit (C1 à C6).
-- Le tout s'exécute dans une transaction : tout est appliqué, ou rien (ACID).
-- =====================================================================
BEGIN;

-- ---------------------------------------------------------------------
-- M1 (C4) Qualité : rendre aux EAN leurs zéros initiaux perdus (EAN = 13 chiffres)
--    La FK de VENTE suit automatiquement (ON UPDATE CASCADE).
-- ---------------------------------------------------------------------
ALTER TABLE vente DROP CONSTRAINT fk_vente_produit;
ALTER TABLE vente ADD CONSTRAINT fk_vente_produit
      FOREIGN KEY (ean) REFERENCES produit (ean) ON UPDATE CASCADE;
UPDATE produit SET ean = lpad(ean, 13, '0') WHERE length(ean) < 13;   -- attendu : 1806 lignes

-- ---------------------------------------------------------------------
-- M2 (C4) Contraintes CHECK : la base refuse les valeurs impossibles
-- ---------------------------------------------------------------------
ALTER TABLE produit  ADD CONSTRAINT ck_produit_prix  CHECK (prix > 0);
ALTER TABLE produit  ADD CONSTRAINT ck_produit_ean   CHECK (ean ~ '^[0-9]{13}$');
ALTER TABLE client   ADD CONSTRAINT ck_client_id     CHECK (customer_id ~ '^CUST-[A-Z0-9]{12}$');
ALTER TABLE employe  ADD CONSTRAINT ck_employe_id    CHECK (id_employe ~ '^[0-9a-f]{32}$');
ALTER TABLE employe  ADD CONSTRAINT ck_employe_mail  CHECK (mail LIKE '%@supersmartmarket.fr');
ALTER TABLE logs     ADD CONSTRAINT ck_logs_action   CHECK (action IN ('INSERT','UPDATE','DELETE'));

-- ---------------------------------------------------------------------
-- M3 (C2) Historiser le prix : la vente garde le prix du jour
--    Le CA ne dépend plus des changements de prix ultérieurs.
-- ---------------------------------------------------------------------
ALTER TABLE vente ADD COLUMN prix_unitaire NUMERIC(10,2);
UPDATE vente v SET prix_unitaire = p.prix FROM produit p WHERE p.ean = v.ean;  -- reprise : meilleur prix connu
ALTER TABLE vente ALTER COLUMN prix_unitaire SET NOT NULL;
ALTER TABLE vente ADD CONSTRAINT ck_vente_prix CHECK (prix_unitaire > 0);

CREATE OR REPLACE FUNCTION fn_vente_prix_du_jour() RETURNS trigger AS $$
BEGIN
  IF NEW.prix_unitaire IS NULL THEN
    SELECT prix INTO NEW.prix_unitaire FROM produit WHERE ean = NEW.ean;
  END IF;
  RETURN NEW;
END $$ LANGUAGE plpgsql;

CREATE TRIGGER trg_b_vente_prix_du_jour
  BEFORE INSERT ON vente FOR EACH ROW EXECUTE FUNCTION fn_vente_prix_du_jour();

-- ---------------------------------------------------------------------
-- M4 (C1) Clôture des journées : un jour clôturé ne peut plus être modifié
--    (cause directe de l'écart : 1 379 ventes ajoutées le 15/08 au 14/08)
-- ---------------------------------------------------------------------
CREATE TABLE periode_cloturee (
    date_jour   DATE        NOT NULL,
    cloture_le  TIMESTAMPTZ NOT NULL DEFAULT now(),
    cloture_par TEXT        NOT NULL DEFAULT current_user,
    CONSTRAINT pk_periode_cloturee PRIMARY KEY (date_jour),
    CONSTRAINT fk_periode_calendrier FOREIGN KEY (date_jour) REFERENCES calendrier (date_jour)
);

CREATE OR REPLACE FUNCTION fn_vente_periode_cloturee() RETURNS trigger AS $$
DECLARE d DATE;
BEGIN
  -- seule la procédure corriger_vente peut écrire dans un jour clôturé
  IF current_setting('ssm.correction', true) = 'on' THEN
    RETURN COALESCE(NEW, OLD);
  END IF;
  FOREACH d IN ARRAY ARRAY[CASE WHEN TG_OP <> 'INSERT' THEN OLD.date_jour END,
                           CASE WHEN TG_OP <> 'DELETE' THEN NEW.date_jour END] LOOP
    IF d IS NOT NULL AND EXISTS (SELECT 1 FROM periode_cloturee WHERE date_jour = d) THEN
      RAISE EXCEPTION 'Journée % clôturée : % refusé. Utiliser la procédure corriger_vente avec un motif.', d, TG_OP;
    END IF;
  END LOOP;
  RETURN COALESCE(NEW, OLD);
END $$ LANGUAGE plpgsql;

CREATE TRIGGER trg_a_vente_periode_cloturee
  BEFORE INSERT OR UPDATE OR DELETE ON vente
  FOR EACH ROW EXECUTE FUNCTION fn_vente_periode_cloturee();

-- ---------------------------------------------------------------------
-- M5 (C3) Journal d'audit automatique : qui, quand, quoi, avant/après
--    Rempli par la base elle-même : l'utilisateur ne peut pas être inventé.
-- ---------------------------------------------------------------------
CREATE TABLE journal_audit (
    id_audit     BIGSERIAL   NOT NULL,
    horodatage   TIMESTAMPTZ NOT NULL DEFAULT now(),
    utilisateur  TEXT        NOT NULL DEFAULT current_user,
    table_nom    TEXT        NOT NULL,
    action       TEXT        NOT NULL,
    cle          TEXT        NOT NULL,
    avant        JSONB,
    apres        JSONB,
    motif        TEXT,
    CONSTRAINT pk_journal_audit PRIMARY KEY (id_audit),
    CONSTRAINT ck_audit_action CHECK (action IN ('INSERT','UPDATE','DELETE'))
);

CREATE OR REPLACE FUNCTION fn_audit() RETURNS trigger AS $$
DECLARE r JSONB := to_jsonb(COALESCE(NEW, OLD));
BEGIN
  INSERT INTO journal_audit (table_nom, action, cle, avant, apres, motif)
  VALUES (TG_TABLE_NAME, TG_OP, r ->> TG_ARGV[0],
          CASE WHEN TG_OP <> 'INSERT' THEN to_jsonb(OLD) END,
          CASE WHEN TG_OP <> 'DELETE' THEN to_jsonb(NEW) END,
          NULLIF(current_setting('ssm.motif', true), ''));
  RETURN NULL;
END $$ LANGUAGE plpgsql;

CREATE TRIGGER trg_audit_vente   AFTER INSERT OR UPDATE OR DELETE ON vente   FOR EACH ROW EXECUTE FUNCTION fn_audit('id_bdd');
CREATE TRIGGER trg_audit_produit AFTER INSERT OR UPDATE OR DELETE ON produit FOR EACH ROW EXECUTE FUNCTION fn_audit('ean');
CREATE TRIGGER trg_audit_client  AFTER INSERT OR UPDATE OR DELETE ON client  FOR EACH ROW EXECUTE FUNCTION fn_audit('customer_id');
CREATE TRIGGER trg_audit_employe AFTER INSERT OR UPDATE OR DELETE ON employe FOR EACH ROW EXECUTE FUNCTION fn_audit('id_employe');

-- ---------------------------------------------------------------------
-- M6 (C1) Procédure stockée : seule voie de correction d'un jour clôturé
--    Motif obligatoire, tracé dans le journal d'audit, dans une transaction.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE corriger_vente(
    p_id_bdd VARCHAR, p_id_ticket VARCHAR, p_date DATE, p_id_employe VARCHAR,
    p_customer_id VARCHAR, p_ean VARCHAR, p_motif TEXT)
LANGUAGE plpgsql AS $$
BEGIN
  IF p_motif IS NULL OR length(trim(p_motif)) < 10 THEN
    RAISE EXCEPTION 'Motif obligatoire (10 caractères minimum)';
  END IF;
  PERFORM set_config('ssm.correction', 'on', true);
  PERFORM set_config('ssm.motif', p_motif, true);
  INSERT INTO vente (id_bdd, id_ticket, date_jour, id_employe, customer_id, ean)
  VALUES (p_id_bdd, p_id_ticket, p_date, p_id_employe, p_customer_id, p_ean);
  PERFORM set_config('ssm.correction', 'off', true);
  PERFORM set_config('ssm.motif', '', true);
END $$;

-- ---------------------------------------------------------------------
-- M7 (C2) Vues de chiffre d'affaires stables (calculées sur le prix du jour)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ca_journalier AS
  SELECT date_jour, COUNT(*) AS nb_articles, SUM(prix_unitaire) AS chiffre_affaires
  FROM vente GROUP BY date_jour;

CREATE OR REPLACE VIEW v_ca_client AS
  SELECT date_jour, customer_id, SUM(prix_unitaire) AS chiffre_affaires
  FROM vente GROUP BY date_jour, customer_id;

CREATE OR REPLACE VIEW v_ca_employe AS
  SELECT v.date_jour, e.prenom || ' ' || e.nom AS employe, SUM(v.prix_unitaire) AS chiffre_affaires,
         ROUND(100.0 * SUM(v.prix_unitaire) / SUM(SUM(v.prix_unitaire)) OVER (PARTITION BY v.date_jour), 2) AS part_pct
  FROM vente v JOIN employe e ON e.id_employe = v.id_employe
  GROUP BY v.date_jour, e.id_employe, e.prenom, e.nom;

-- ---------------------------------------------------------------------
-- M8 (C5) Données personnelles : vue minimisée (sans e-mail ni mot de passe)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_employe_public AS
  SELECT id_employe, login, prenom, nom, date_debut FROM employe;

-- ---------------------------------------------------------------------
-- M9 (C3, C5) Rôles et droits : chacun n'a que ce dont il a besoin
-- ---------------------------------------------------------------------
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'ssm_lecture_bi') THEN CREATE ROLE ssm_lecture_bi NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'ssm_caisse')     THEN CREATE ROLE ssm_caisse     NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'ssm_auditeur')   THEN CREATE ROLE ssm_auditeur   NOLOGIN; END IF;
END $$;

REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC;
-- BI (Power BI) : lecture seule, uniquement les vues et les dimensions non sensibles
GRANT USAGE ON SCHEMA public TO ssm_lecture_bi, ssm_caisse, ssm_auditeur;
GRANT SELECT ON v_ca_journalier, v_ca_client, v_ca_employe, v_employe_public,
               calendrier, produit, client TO ssm_lecture_bi;
-- Caisse : ajoute des ventes du jour, ne modifie ni ne supprime
GRANT SELECT ON produit, client, calendrier TO ssm_caisse;
GRANT INSERT ON vente TO ssm_caisse;
-- Audit : lit le journal et les logs
GRANT SELECT ON journal_audit, logs, periode_cloturee TO ssm_auditeur;

COMMIT;
