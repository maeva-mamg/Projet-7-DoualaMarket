-- =====================================================================
-- Projet 7 : DoualaMarket (e-commerce et performance)
-- Script 03 : les 10 requêtes critiques et leur mesure de référence
-- SGBD : PostgreSQL. À exécuter après 01 et 02.
--
-- Méthode de mesure (à appliquer de la même façon avant et après chaque
-- optimisation, pour que les chiffres soient comparables) :
--   1. SET max_parallel_workers_per_gather = 0;  (désactive le parallélisme)
--   2. Exécuter chaque EXPLAIN (ANALYZE, BUFFERS) 4 fois ;
--      ignorer la 1re exécution (cache froid) et retenir la médiane des 3 autres.
--   3. Relever « Execution Time » et le type de parcours (Seq Scan, Index Scan...).
--
-- Aucun index secondaire n'existe à ce stade : c'est l'état initial.
-- =====================================================================

SET search_path TO doualamarket;
SET max_parallel_workers_per_gather = 0;

-- ---------------------------------------------------------------------
-- Q1 Recherche de produits par catégorie et prix
-- Besoin métier : Un visiteur cherche des produits d'une catégorie dans une fourchette de prix
-- ---------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, nom, prix FROM produit WHERE categorie_id = 50 AND actif AND prix BETWEEN 5000 AND 20000 ORDER BY prix LIMIT 20;

-- ---------------------------------------------------------------------
-- Q2 Recherche de produits par préfixe de nom
-- Besoin métier : Un visiteur tape le début du nom d'un produit
-- ---------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, nom, prix FROM produit WHERE nom LIKE 'Produit 12345%';

-- ---------------------------------------------------------------------
-- Q3 Contenu d'un panier
-- Besoin métier : Affichage du panier d'un client
-- ---------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT p.nom, lp.quantite, p.prix FROM ligne_panier lp JOIN produit p ON p.id = lp.produit_id WHERE lp.panier_id = 150000;

-- ---------------------------------------------------------------------
-- Q4 Paniers ouverts d'un client
-- Besoin métier : Retrouver le panier ouvert d'un client à sa connexion
-- ---------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, date_creation FROM panier WHERE client_id = 12345 AND statut = 'ouvert';

-- ---------------------------------------------------------------------
-- Q5 Historique des commandes d'un client
-- Besoin métier : Page « mes commandes » : les 20 dernières commandes d'un client
-- ---------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, date_commande, montant_total, statut_id FROM commande WHERE client_id = 12345 ORDER BY date_commande DESC LIMIT 20;

-- ---------------------------------------------------------------------
-- Q6 Détail d'une commande
-- Besoin métier : Page de détail d'une commande
-- ---------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT p.nom, lc.quantite, lc.prix_unitaire FROM ligne_commande lc JOIN produit p ON p.id = lc.produit_id WHERE lc.commande_id = 500000;

-- ---------------------------------------------------------------------
-- Q7 Meilleures ventes des 30 derniers jours
-- Besoin métier : Page d'accueil : les 10 produits les plus vendus du mois
-- ---------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT p.id, p.nom, SUM(lc.quantite) AS total_vendu FROM ligne_commande lc JOIN commande c ON c.id = lc.commande_id JOIN produit p ON p.id = lc.produit_id WHERE c.date_commande >= now() - interval '30 days' GROUP BY p.id, p.nom ORDER BY total_vendu DESC LIMIT 10;

-- ---------------------------------------------------------------------
-- Q8 Chiffre d'affaires mensuel d'un vendeur
-- Besoin métier : Tableau de bord vendeur : chiffre d'affaires par mois
-- ---------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT date_trunc('month', c.date_commande) AS mois, SUM(lc.quantite * lc.prix_unitaire) AS ca FROM produit p JOIN ligne_commande lc ON lc.produit_id = p.id JOIN commande c ON c.id = lc.commande_id WHERE p.vendeur_id = 42 AND c.statut_id <> 5 GROUP BY 1 ORDER BY 1;

-- ---------------------------------------------------------------------
-- Q9 Note moyenne d'un produit
-- Besoin métier : Fiche produit : nombre d'avis et note moyenne
-- ---------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) AS nb_avis, round(avg(note), 2) AS moyenne FROM avis WHERE produit_id = 5;

-- ---------------------------------------------------------------------
-- Q10 Commandes par statut sur 90 jours
-- Besoin métier : Tableau de bord interne : commandes par statut sur 90 jours
-- ---------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT statut_id, count(*) AS nb, SUM(montant_total) AS total FROM commande WHERE date_commande >= now() - interval '90 days' GROUP BY statut_id ORDER BY statut_id;
