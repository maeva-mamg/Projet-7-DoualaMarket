-- =====================================================================
-- Projet 7 : DoualaMarket (e-commerce et performance)
-- Script 08 : profils d'utilisateurs et droits (GRANT / REVOKE)
-- SGBD : PostgreSQL. À exécuter avec un compte administrateur, après 01, 02 et 05
-- (la vue v_tableau_bord_vendeur du script 05 est utilisée).
--
-- Quatre profils :
--   administrateur   : propriétaire des tables (compte postgres), tous les droits
--   role_analyste    : lecture seule, sans les données personnelles des clients
--   role_vendeur     : ne voit et ne modifie que SES produits, et son tableau de bord
--   role_application : le service applicatif (commandes, paniers, paiements), sans DELETE
-- Les mots de passe ci-dessous sont des exemples : à changer.
-- =====================================================================

SET search_path TO doualamarket;

-- Nettoyage pour pouvoir rejouer le script
DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'role_analyste')
       AND EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'role_vendeur')
       AND EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'role_application') THEN
        DROP OWNED BY role_analyste, role_vendeur, role_application;
    END IF;
END $$;
-- Création des rôles seulement s'ils n'existent pas (le script peut être rejoué)
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'role_analyste')    THEN CREATE ROLE role_analyste;    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'role_vendeur')     THEN CREATE ROLE role_vendeur;     END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'role_application') THEN CREATE ROLE role_application; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'u_analyste')    THEN CREATE ROLE u_analyste    LOGIN PASSWORD 'ChangeMe_analyste';    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'u_vendeur')     THEN CREATE ROLE u_vendeur     LOGIN PASSWORD 'ChangeMe_vendeur';     END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'u_application') THEN CREATE ROLE u_application LOGIN PASSWORD 'ChangeMe_application'; END IF;
END $$;
GRANT role_analyste    TO u_analyste;
GRANT role_vendeur     TO u_vendeur;
GRANT role_application TO u_application;

-- Par défaut, personne n'a rien : on retire tout puis on accorde au cas par cas
REVOKE ALL ON ALL TABLES IN SCHEMA doualamarket FROM PUBLIC;
GRANT USAGE ON SCHEMA doualamarket TO role_analyste, role_vendeur, role_application;

-- ---------------------------------------------------------------------
-- role_analyste : lecture seule ; pour client, seulement les colonnes non personnelles
-- ---------------------------------------------------------------------
GRANT SELECT ON categorie, vendeur, produit, adresse, panier, ligne_panier,
                commande, ligne_commande, paiement, transporteur, livraison, avis,
                statut_commande, mode_paiement
      TO role_analyste;
GRANT SELECT (id, date_inscription) ON client TO role_analyste;   -- ni nom, ni e-mail, ni téléphone

-- ---------------------------------------------------------------------
-- role_application : écrit les commandes, ne supprime rien, ne modifie pas la structure
-- ---------------------------------------------------------------------
GRANT SELECT ON categorie, vendeur, produit, client, adresse, transporteur,
                statut_commande, mode_paiement TO role_application;
GRANT SELECT, INSERT, UPDATE ON panier, ligne_panier, commande, ligne_commande,
                                paiement, livraison, avis TO role_application;
GRANT UPDATE (stock) ON produit TO role_application;
-- Les identifiants sont générés automatiquement : le droit sur les séquences est nécessaire
GRANT USAGE ON ALL SEQUENCES IN SCHEMA doualamarket TO role_application;

-- ---------------------------------------------------------------------
-- role_vendeur : ses produits et son tableau de bord, rien d'autre
-- Le vendeur est identifié par le paramètre de session app.vendeur_id,
-- que l'application renseigne à la connexion : SET app.vendeur_id = '42';
-- ---------------------------------------------------------------------
GRANT SELECT ON categorie TO role_vendeur;
GRANT SELECT ON produit TO role_vendeur;
GRANT UPDATE (prix, stock, actif, description) ON produit TO role_vendeur;

-- Sécurité au niveau des lignes : chaque profil ne voit que les lignes autorisées
ALTER TABLE produit ENABLE ROW LEVEL SECURITY;

CREATE POLICY produit_vendeur ON produit TO role_vendeur
    USING      (vendeur_id = NULLIF(current_setting('app.vendeur_id', true), '')::int)
    WITH CHECK (vendeur_id = NULLIF(current_setting('app.vendeur_id', true), '')::int);

CREATE POLICY produit_lecture_complete ON produit TO role_analyste, role_application
    USING (true);

-- Vue limitée au vendeur connecté (la vue v_tableau_bord_vendeur contient tous les vendeurs)
CREATE OR REPLACE VIEW v_mon_tableau_bord AS
SELECT * FROM v_tableau_bord_vendeur
WHERE vendeur_id = NULLIF(current_setting('app.vendeur_id', true), '')::int;

GRANT SELECT ON v_mon_tableau_bord TO role_vendeur;

-- Les tests des droits sont dans 08b_tests_securite.sql.
