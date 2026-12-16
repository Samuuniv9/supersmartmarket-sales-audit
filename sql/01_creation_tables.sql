-- =====================================================================
-- SuperSmartMarket — POC d'audit du cube OLAP (PostgreSQL 18 / pgAdmin 4)
-- Script de création : contraintes nommées, index sur les clés étrangères
-- Schéma : docs/schema_relationnel.jpg
-- Version « constat » : seules les contraintes présentes dans le fichier
--   (clés, non-nullité, unicité). Les contrôles supplémentaires (CHECK,
--   triggers…) seront ajoutés en mission 3 comme mesures correctives.
-- =====================================================================

-- 0. Remise à zéro (ordre inverse des dépendances)
DROP TABLE IF EXISTS logs;
DROP TABLE IF EXISTS vente;
DROP TABLE IF EXISTS produit;
DROP TABLE IF EXISTS client;
DROP TABLE IF EXISTS employe;
DROP TABLE IF EXISTS calendrier;

-- 1. CALENDRIER (dimension temps : un jour) ---------------------------
CREATE TABLE calendrier (
    date_jour     DATE        NOT NULL,
    annee         INTEGER     NOT NULL,
    mois          INTEGER     NOT NULL,
    jour          INTEGER     NOT NULL,
    mois_nom      VARCHAR(20) NOT NULL,
    annee_mois    DATE        NOT NULL,
    jour_semaine  INTEGER     NOT NULL,
    trimestre     VARCHAR(2)  NOT NULL,
    CONSTRAINT pk_calendrier PRIMARY KEY (date_jour)
);

-- 2. PRODUIT (dimension produit : un produit, porte le prix) ----------
CREATE TABLE produit (
    ean              VARCHAR(13)   NOT NULL,
    categorie        VARCHAR(100)  NOT NULL,
    rayon            VARCHAR(100)  NOT NULL,
    libelle_produit  VARCHAR(255)  NOT NULL,
    prix             NUMERIC(10,2) NOT NULL,
    CONSTRAINT pk_produit PRIMARY KEY (ean)
);

-- 3. CLIENT (dimension client) ----------------------------------------
CREATE TABLE client (
    customer_id       VARCHAR(20) NOT NULL,
    date_inscription  DATE        NOT NULL,
    CONSTRAINT pk_client PRIMARY KEY (customer_id)
);

-- 4. EMPLOYE (dimension employé — contient des données personnelles) --
CREATE TABLE employe (
    id_employe  VARCHAR(32)  NOT NULL,
    login       VARCHAR(50)  NOT NULL,
    prenom      VARCHAR(50)  NOT NULL,
    nom         VARCHAR(50)  NOT NULL,
    date_debut  DATE         NOT NULL,
    hash_mdp    VARCHAR(64)  NOT NULL,
    mail        VARCHAR(100) NOT NULL,
    CONSTRAINT pk_employe PRIMARY KEY (id_employe),
    CONSTRAINT uq_employe_login UNIQUE (login),
    CONSTRAINT uq_employe_mail UNIQUE (mail)
);

-- 5. VENTE (table de faits : un article passé en caisse) --------------
CREATE TABLE vente (
    id_bdd       VARCHAR(40) NOT NULL,
    id_ticket    VARCHAR(20) NOT NULL,
    date_jour    DATE        NOT NULL,
    id_employe   VARCHAR(32) NOT NULL,
    customer_id  VARCHAR(20) NOT NULL,
    ean          VARCHAR(13) NOT NULL,
    CONSTRAINT pk_vente PRIMARY KEY (id_bdd),
    CONSTRAINT fk_vente_calendrier FOREIGN KEY (date_jour)   REFERENCES calendrier (date_jour),
    CONSTRAINT fk_vente_employe    FOREIGN KEY (id_employe)  REFERENCES employe (id_employe),
    CONSTRAINT fk_vente_client     FOREIGN KEY (customer_id) REFERENCES client (customer_id),
    CONSTRAINT fk_vente_produit    FOREIGN KEY (ean)         REFERENCES produit (ean)
);

-- 6. LOGS (journal des opérations, PJ4) -------------------------------
-- Pas de FK : id_ligne pointe vers la clé de 4 tables selon table_insert.
CREATE TABLE logs (
    id_log        SERIAL      NOT NULL,
    id_user       VARCHAR(40) NOT NULL,
    date_log      DATE        NOT NULL,
    action        VARCHAR(10) NOT NULL,
    table_insert  VARCHAR(20) NOT NULL,
    id_ligne      VARCHAR(40) NOT NULL,
    champs        VARCHAR(30),
    detail        TEXT,
    col_sans_nom  INTEGER,
    CONSTRAINT pk_logs PRIMARY KEY (id_log)
);

-- Index sur les clés étrangères (jointures des requêtes d'analyse)
CREATE INDEX idx_vente_date     ON vente (date_jour);
CREATE INDEX idx_vente_employe  ON vente (id_employe);
CREATE INDEX idx_vente_client   ON vente (customer_id);
CREATE INDEX idx_vente_produit  ON vente (ean);
-- Index utiles à l'analyse des logs (croisement logs × tables)
CREATE INDEX idx_logs_ligne     ON logs (id_ligne);
