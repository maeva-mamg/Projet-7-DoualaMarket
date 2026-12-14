-- =====================================================================
-- Projet 7 : DoualaMarket (e-commerce et performance)
-- Script 01 : création des tables, contraintes et données de paramétrage
-- SGBD : PostgreSQL
-- À exécuter en premier. Ordre des scripts : voir README.
--
-- Choix volontaire : aucun index secondaire n'est créé ici.
-- Seuls les index automatiques des PRIMARY KEY et UNIQUE existent.
-- Cela donne l'état initial qui sera mesuré avec EXPLAIN (ANALYZE)
-- avant la phase d'optimisation.
-- =====================================================================

DROP SCHEMA IF EXISTS doualamarket CASCADE;
CREATE SCHEMA doualamarket;
SET search_path TO doualamarket;

-- ---------------------------------------------------------------------
-- Tables de paramétrage
-- ---------------------------------------------------------------------

CREATE TABLE statut_commande (
    id       SMALLINT    GENERATED ALWAYS AS IDENTITY,
    libelle  VARCHAR(30) NOT NULL,
    CONSTRAINT pk_statut_commande PRIMARY KEY (id),
    CONSTRAINT uq_statut_commande_libelle UNIQUE (libelle)
);

CREATE TABLE mode_paiement (
    id       SMALLINT    GENERATED ALWAYS AS IDENTITY,
    libelle  VARCHAR(30) NOT NULL,
    CONSTRAINT pk_mode_paiement PRIMARY KEY (id),
    CONSTRAINT uq_mode_paiement_libelle UNIQUE (libelle)
);

INSERT INTO statut_commande (libelle) VALUES
    ('en attente'), ('payee'), ('expediee'), ('livree'), ('annulee');

INSERT INTO mode_paiement (libelle) VALUES
    ('mobile money'), ('carte bancaire'), ('paiement a la livraison');

-- ---------------------------------------------------------------------
-- Catalogue : catégories, vendeurs, produits
-- ---------------------------------------------------------------------

CREATE TABLE categorie (
    id                   INTEGER      GENERATED ALWAYS AS IDENTITY,
    nom                  VARCHAR(100) NOT NULL,
    categorie_parent_id  INTEGER,
    CONSTRAINT pk_categorie PRIMARY KEY (id),
    CONSTRAINT uq_categorie_nom UNIQUE (nom),
    CONSTRAINT fk_categorie_parent FOREIGN KEY (categorie_parent_id)
        REFERENCES categorie (id)
);

CREATE TABLE vendeur (
    id                INTEGER      GENERATED ALWAYS AS IDENTITY,
    nom_boutique      VARCHAR(100) NOT NULL,
    email             VARCHAR(150) NOT NULL,
    ville             VARCHAR(60)  NOT NULL,
    date_inscription  DATE         NOT NULL DEFAULT CURRENT_DATE,
    statut            VARCHAR(15)  NOT NULL DEFAULT 'actif',
    CONSTRAINT pk_vendeur PRIMARY KEY (id),
    CONSTRAINT uq_vendeur_email UNIQUE (email),
    CONSTRAINT ck_vendeur_statut CHECK (statut IN ('actif', 'suspendu'))
);

CREATE TABLE produit (
    id             INTEGER       GENERATED ALWAYS AS IDENTITY,
    vendeur_id     INTEGER       NOT NULL,
    categorie_id   INTEGER       NOT NULL,
    nom            VARCHAR(150)  NOT NULL,
    description    TEXT,
    prix           NUMERIC(12,2) NOT NULL,
    stock          INTEGER       NOT NULL DEFAULT 0,
    actif          BOOLEAN       NOT NULL DEFAULT TRUE,
    date_creation  TIMESTAMP     NOT NULL DEFAULT now(),
    CONSTRAINT pk_produit PRIMARY KEY (id),
    CONSTRAINT fk_produit_vendeur FOREIGN KEY (vendeur_id)
        REFERENCES vendeur (id),
    CONSTRAINT fk_produit_categorie FOREIGN KEY (categorie_id)
        REFERENCES categorie (id),
    CONSTRAINT ck_produit_prix  CHECK (prix > 0),
    CONSTRAINT ck_produit_stock CHECK (stock >= 0)
);

-- ---------------------------------------------------------------------
-- Clients, adresses, paniers
-- ---------------------------------------------------------------------

CREATE TABLE client (
    id                INTEGER      GENERATED ALWAYS AS IDENTITY,
    nom               VARCHAR(60)  NOT NULL,
    prenom            VARCHAR(60)  NOT NULL,
    email             VARCHAR(150) NOT NULL,
    telephone         VARCHAR(20),
    date_inscription  DATE         NOT NULL DEFAULT CURRENT_DATE,
    CONSTRAINT pk_client PRIMARY KEY (id),
    CONSTRAINT uq_client_email UNIQUE (email)
);

CREATE TABLE adresse (
    id         INTEGER      GENERATED ALWAYS AS IDENTITY,
    client_id  INTEGER      NOT NULL,
    ville      VARCHAR(60)  NOT NULL,
    quartier   VARCHAR(80),
    rue        VARCHAR(120),
    CONSTRAINT pk_adresse PRIMARY KEY (id),
    CONSTRAINT fk_adresse_client FOREIGN KEY (client_id)
        REFERENCES client (id)
);

CREATE TABLE panier (
    id             BIGINT      GENERATED ALWAYS AS IDENTITY,
    client_id      INTEGER     NOT NULL,
    statut         VARCHAR(15) NOT NULL DEFAULT 'ouvert',
    date_creation  TIMESTAMP   NOT NULL DEFAULT now(),
    CONSTRAINT pk_panier PRIMARY KEY (id),
    CONSTRAINT fk_panier_client FOREIGN KEY (client_id)
        REFERENCES client (id),
    CONSTRAINT ck_panier_statut
        CHECK (statut IN ('ouvert', 'converti', 'abandonne'))
);

CREATE TABLE ligne_panier (
    panier_id   BIGINT  NOT NULL,
    produit_id  INTEGER NOT NULL,
    quantite    INTEGER NOT NULL DEFAULT 1,
    CONSTRAINT pk_ligne_panier PRIMARY KEY (panier_id, produit_id),
    CONSTRAINT fk_ligne_panier_panier FOREIGN KEY (panier_id)
        REFERENCES panier (id),
    CONSTRAINT fk_ligne_panier_produit FOREIGN KEY (produit_id)
        REFERENCES produit (id),
    CONSTRAINT ck_ligne_panier_quantite CHECK (quantite > 0)
);

-- ---------------------------------------------------------------------
-- Commandes, lignes, paiements, livraisons
-- ---------------------------------------------------------------------

CREATE TABLE commande (
    id             BIGINT        GENERATED ALWAYS AS IDENTITY,
    client_id      INTEGER       NOT NULL,
    adresse_id     INTEGER       NOT NULL,
    statut_id      SMALLINT      NOT NULL,
    date_commande  TIMESTAMP     NOT NULL DEFAULT now(),
    -- Dénormalisation volontaire : total calculable à partir des lignes,
    -- conservé pour éviter une somme sur ligne_commande à chaque lecture.
    montant_total  NUMERIC(14,2) NOT NULL DEFAULT 0,
    CONSTRAINT pk_commande PRIMARY KEY (id),
    CONSTRAINT fk_commande_client FOREIGN KEY (client_id)
        REFERENCES client (id),
    CONSTRAINT fk_commande_adresse FOREIGN KEY (adresse_id)
        REFERENCES adresse (id),
    CONSTRAINT fk_commande_statut FOREIGN KEY (statut_id)
        REFERENCES statut_commande (id),
    CONSTRAINT ck_commande_montant CHECK (montant_total >= 0)
);

CREATE TABLE ligne_commande (
    id             BIGINT        GENERATED ALWAYS AS IDENTITY,
    commande_id    BIGINT        NOT NULL,
    produit_id     INTEGER       NOT NULL,
    quantite       INTEGER       NOT NULL,
    -- Prix payé à la date de la commande (le prix du produit peut évoluer).
    prix_unitaire  NUMERIC(12,2) NOT NULL,
    CONSTRAINT pk_ligne_commande PRIMARY KEY (id),
    CONSTRAINT uq_ligne_commande_produit UNIQUE (commande_id, produit_id),
    CONSTRAINT fk_ligne_commande_commande FOREIGN KEY (commande_id)
        REFERENCES commande (id),
    CONSTRAINT fk_ligne_commande_produit FOREIGN KEY (produit_id)
        REFERENCES produit (id),
    CONSTRAINT ck_ligne_commande_quantite CHECK (quantite > 0),
    CONSTRAINT ck_ligne_commande_prix     CHECK (prix_unitaire >= 0)
);

CREATE TABLE paiement (
    id             BIGINT        GENERATED ALWAYS AS IDENTITY,
    commande_id    BIGINT        NOT NULL,
    mode_id        SMALLINT      NOT NULL,
    montant        NUMERIC(14,2) NOT NULL,
    statut         VARCHAR(15)   NOT NULL DEFAULT 'en_attente',
    date_paiement  TIMESTAMP,
    CONSTRAINT pk_paiement PRIMARY KEY (id),
    CONSTRAINT fk_paiement_commande FOREIGN KEY (commande_id)
        REFERENCES commande (id),
    CONSTRAINT fk_paiement_mode FOREIGN KEY (mode_id)
        REFERENCES mode_paiement (id),
    CONSTRAINT ck_paiement_montant CHECK (montant > 0),
    CONSTRAINT ck_paiement_statut
        CHECK (statut IN ('en_attente', 'reussi', 'echoue'))
);

CREATE TABLE transporteur (
    id         SMALLINT     GENERATED ALWAYS AS IDENTITY,
    nom        VARCHAR(100) NOT NULL,
    telephone  VARCHAR(20),
    CONSTRAINT pk_transporteur PRIMARY KEY (id),
    CONSTRAINT uq_transporteur_nom UNIQUE (nom)
);

CREATE TABLE livraison (
    id               BIGINT      GENERATED ALWAYS AS IDENTITY,
    commande_id      BIGINT      NOT NULL,
    transporteur_id  SMALLINT    NOT NULL,
    statut           VARCHAR(15) NOT NULL DEFAULT 'preparation',
    date_expedition  TIMESTAMP,
    date_livraison   TIMESTAMP,
    CONSTRAINT pk_livraison PRIMARY KEY (id),
    CONSTRAINT uq_livraison_commande UNIQUE (commande_id),
    CONSTRAINT fk_livraison_commande FOREIGN KEY (commande_id)
        REFERENCES commande (id),
    CONSTRAINT fk_livraison_transporteur FOREIGN KEY (transporteur_id)
        REFERENCES transporteur (id),
    CONSTRAINT ck_livraison_statut
        CHECK (statut IN ('preparation', 'expediee', 'livree', 'retournee')),
    CONSTRAINT ck_livraison_dates
        CHECK (date_livraison >= date_expedition)
);

-- ---------------------------------------------------------------------
-- Avis
-- ---------------------------------------------------------------------

CREATE TABLE avis (
    id           BIGINT      GENERATED ALWAYS AS IDENTITY,
    produit_id   INTEGER     NOT NULL,
    client_id    INTEGER     NOT NULL,
    note         SMALLINT    NOT NULL,
    commentaire  TEXT,
    date_avis    TIMESTAMP   NOT NULL DEFAULT now(),
    CONSTRAINT pk_avis PRIMARY KEY (id),
    CONSTRAINT uq_avis_produit_client UNIQUE (produit_id, client_id),
    CONSTRAINT fk_avis_produit FOREIGN KEY (produit_id)
        REFERENCES produit (id),
    CONSTRAINT fk_avis_client FOREIGN KEY (client_id)
        REFERENCES client (id),
    CONSTRAINT ck_avis_note CHECK (note BETWEEN 1 AND 5)
);

-- ---------------------------------------------------------------------
-- Vérification : doit afficher 15 tables
-- ---------------------------------------------------------------------
SELECT count(*) AS nombre_de_tables
FROM information_schema.tables
WHERE table_schema = 'doualamarket' AND table_type = 'BASE TABLE';
