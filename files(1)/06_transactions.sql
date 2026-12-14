-- =====================================================================
-- Projet 7 : DoualaMarket (e-commerce et performance)
-- Script 06 : trois transactions illustrées (COMMIT / ROLLBACK)
-- SGBD : PostgreSQL. À exécuter avec psql (utilise \gset), après 01 et 02.
--
-- T1 : passer une commande complète            -> COMMIT
-- T2 : commande refusée (stock insuffisant)    -> ROLLBACK, rien n'est enregistré
-- T3 : annulation avec SAVEPOINT               -> ROLLBACK TO SAVEPOINT puis COMMIT
--
-- Propriétés ACID illustrées : atomicité (tout ou rien), cohérence (la contrainte
-- ck_produit_stock empêche un stock négatif), durabilité (après COMMIT).
-- =====================================================================

SET search_path TO doualamarket;

-- Préparation : stocks connus pour la démonstration
UPDATE produit SET stock = 50 WHERE id IN (100, 101);
UPDATE produit SET stock = 3  WHERE id = 102;

-- État avant
SELECT (SELECT max(id) FROM commande) AS derniere_commande,
       (SELECT stock FROM produit WHERE id = 100) AS stock_100,
       (SELECT stock FROM produit WHERE id = 101) AS stock_101,
       (SELECT stock FROM produit WHERE id = 102) AS stock_102;

-- ---------------------------------------------------------------------
-- T1 : le client 1 commande 2 unités du produit 100 et 1 unité du produit 101
-- Les cinq étapes réussissent ou échouent ensemble.
-- ---------------------------------------------------------------------
BEGIN;

INSERT INTO commande (client_id, adresse_id, statut_id) VALUES (1, 1, 2);

INSERT INTO ligne_commande (commande_id, produit_id, quantite, prix_unitaire)
SELECT currval(pg_get_serial_sequence('commande', 'id')), p.id, v.qte, p.prix
FROM (VALUES (100, 2), (101, 1)) AS v(pid, qte)
JOIN produit p ON p.id = v.pid;

UPDATE produit
SET stock = stock - v.qte
FROM (VALUES (100, 2), (101, 1)) AS v(pid, qte)
WHERE produit.id = v.pid;

UPDATE commande
SET montant_total = (SELECT SUM(quantite * prix_unitaire)
                     FROM ligne_commande
                     WHERE commande_id = currval(pg_get_serial_sequence('commande', 'id')))
WHERE id = currval(pg_get_serial_sequence('commande', 'id'));

INSERT INTO paiement (commande_id, mode_id, montant, statut, date_paiement)
SELECT id, 1, montant_total, 'reussi', now()
FROM commande
WHERE id = currval(pg_get_serial_sequence('commande', 'id'));

COMMIT;

-- Mémorise l'identifiant de la commande créée pour T3
SELECT currval(pg_get_serial_sequence('commande', 'id')) AS id_cmd \gset

-- Vérification : la commande, ses lignes, son paiement et les stocks sont enregistrés
SELECT c.id, c.montant_total, count(lc.id) AS nb_lignes, p.statut AS paiement
FROM commande c
JOIN ligne_commande lc ON lc.commande_id = c.id
JOIN paiement p ON p.commande_id = c.id
WHERE c.id = :id_cmd
GROUP BY c.id, c.montant_total, p.statut;

SELECT id, stock FROM produit WHERE id IN (100, 101) ORDER BY id;   -- 48 et 49

-- ---------------------------------------------------------------------
-- T2 : le client 2 veut 5 unités du produit 102, dont le stock est de 3.
-- La contrainte ck_produit_stock déclenche une erreur : on annule tout.
-- ---------------------------------------------------------------------
SELECT max(id) AS derniere_commande_avant FROM commande;

BEGIN;

INSERT INTO commande (client_id, adresse_id, statut_id) VALUES (2, 3, 2);

INSERT INTO ligne_commande (commande_id, produit_id, quantite, prix_unitaire)
SELECT currval(pg_get_serial_sequence('commande', 'id')), id, 5, prix
FROM produit WHERE id = 102;

UPDATE produit SET stock = stock - 5 WHERE id = 102;   -- ERREUR attendue : ck_produit_stock

ROLLBACK;

-- Vérification : aucune trace de la commande, le stock est inchangé (3)
SELECT max(id) AS derniere_commande_apres FROM commande;
SELECT stock FROM produit WHERE id = 102;

-- ---------------------------------------------------------------------
-- T3 : annulation de la commande de T1, avec un point de sauvegarde.
-- Une fausse manœuvre est annulée seule (ROLLBACK TO SAVEPOINT) sans perdre
-- le travail déjà fait dans la transaction.
-- ---------------------------------------------------------------------
BEGIN;

UPDATE commande SET statut_id = 5 WHERE id = :id_cmd;
UPDATE paiement SET statut = 'echoue' WHERE commande_id = :id_cmd;   -- remboursement simulé

SAVEPOINT avant_remise_en_stock;

UPDATE produit SET stock = -1 WHERE id = 100;          -- fausse manœuvre : ERREUR attendue

ROLLBACK TO SAVEPOINT avant_remise_en_stock;           -- on annule seulement la fausse manœuvre

UPDATE produit
SET stock = stock + lc.quantite
FROM ligne_commande lc
WHERE lc.commande_id = :id_cmd AND lc.produit_id = produit.id;   -- remise en stock correcte

COMMIT;

-- Vérification : commande annulée, stocks revenus à 50 et 50
SELECT statut_id FROM commande WHERE id = :id_cmd;                -- 5
SELECT id, stock FROM produit WHERE id IN (100, 101) ORDER BY id;
