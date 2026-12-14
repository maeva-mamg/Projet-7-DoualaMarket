-- =====================================================================
-- Projet 7 : DoualaMarket (e-commerce et performance)
-- Script 07 : protocole de test de concurrence, à jouer à la main
-- avec DEUX fenêtres psql ouvertes sur la même base (session A et session B).
-- C'est la version « démonstration en direct » de test_concurrence.py.
--
-- Scénario : deux clients achètent en même temps la dernière unité du produit 100.
-- Les étapes sont numérotées : respecter l'ordre exact, en alternant les fenêtres.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Préparation (une seule fenêtre) : une seule unité en stock
-- ---------------------------------------------------------------------
SET search_path TO doualamarket;
UPDATE produit SET stock = 1 WHERE id = 100;

-- =====================================================================
-- CAS 1 : lecture puis écriture sans verrou  ->  ANOMALIE (2 ventes pour 1 unité)
-- Niveau d'isolation par défaut : READ COMMITTED
-- =====================================================================
-- 1. [A] BEGIN;
-- 2. [A] SELECT stock FROM produit WHERE id = 100;          -- 1
-- 3. [B] BEGIN;
-- 4. [B] SELECT stock FROM produit WHERE id = 100;          -- 1 (B ne voit pas encore la vente de A)
-- 5. [A] UPDATE produit SET stock = 0 WHERE id = 100;       -- A vend la dernière unité
-- 6. [A] COMMIT;
-- 7. [B] UPDATE produit SET stock = 0 WHERE id = 100;       -- B vend la MÊME unité : aucune erreur
-- 8. [B] COMMIT;
-- Constat : deux ventes acceptées, une seule unité. C'est une mise à jour perdue.

-- Remise à zéro avant le cas suivant :  UPDATE produit SET stock = 1 WHERE id = 100;

-- =====================================================================
-- CAS 2 : UPDATE atomique conditionnel  ->  CORRECT
-- La condition « stock >= 1 » est vérifiée au moment même de l'écriture.
-- =====================================================================
-- 1. [A] BEGIN;
-- 2. [A] UPDATE produit SET stock = stock - 1 WHERE id = 100 AND stock >= 1;   -- UPDATE 1
-- 3. [B] BEGIN;
-- 4. [B] UPDATE produit SET stock = stock - 1 WHERE id = 100 AND stock >= 1;   -- B reste BLOQUÉE
-- 5. [A] COMMIT;                                            -- B se débloque
-- 6. [B] (résultat affiché)                                 -- UPDATE 0 : vente refusée, stock épuisé
-- 7. [B] COMMIT;
-- Constat : une seule vente. Pendant l'attente, vérifier le verrou depuis une 3e fenêtre :
--   SELECT pid, wait_event_type, wait_event, state, left(query, 60) AS requete
--   FROM pg_stat_activity WHERE datname = current_database() AND wait_event_type = 'Lock';

-- Variante avec verrou explicite : remplacer l'étape 2 par
--   SELECT stock FROM produit WHERE id = 100 FOR UPDATE;
-- et l'étape 4 par la même requête : B attend, puis lit stock = 0 après le COMMIT de A.

-- Remise à zéro :  UPDATE produit SET stock = 1 WHERE id = 100;

-- =====================================================================
-- CAS 3 : niveau REPEATABLE READ  ->  l'erreur protège, il faut rejouer
-- =====================================================================
-- 1. [A] BEGIN ISOLATION LEVEL REPEATABLE READ;
-- 2. [A] SELECT stock FROM produit WHERE id = 100;          -- 1
-- 3. [B] BEGIN ISOLATION LEVEL REPEATABLE READ;
-- 4. [B] SELECT stock FROM produit WHERE id = 100;          -- 1
-- 5. [A] UPDATE produit SET stock = 0 WHERE id = 100;
-- 6. [A] COMMIT;
-- 7. [B] UPDATE produit SET stock = 0 WHERE id = 100;
--        -- ERREUR : could not serialize access due to concurrent update
-- 8. [B] ROLLBACK;                                          -- B rejoue : elle lira stock = 0 et refusera
-- Constat : le même scénario que le cas 1, mais la base empêche l'anomalie.
-- Le niveau SERIALIZABLE donne le même résultat sur ce scénario.
-- Contrepartie : l'application doit prévoir de rejouer la transaction en cas d'erreur 40001.

-- Remise en état finale :  UPDATE produit SET stock = 50 WHERE id = 100;
