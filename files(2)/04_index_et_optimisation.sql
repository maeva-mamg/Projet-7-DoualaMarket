-- =====================================================================
-- Projet 7 : DoualaMarket (e-commerce et performance)
-- Script 04 : index et optimisation, après la mesure de référence (script 03)
-- SGBD : PostgreSQL. À exécuter après 01, 02 et 03.
--
-- Chaque index répond à une requête critique mesurée : pas d'index « au hasard ».
-- =====================================================================

SET search_path TO doualamarket;

-- Q1 : produits d'une catégorie dans une fourchette de prix, triés par prix.
-- Index composite (catégorie, prix) : l'index fournit déjà l'ordre, le tri disparaît.
-- Index partiel (produits actifs seulement) : plus petit, car la requête ne lit que les actifs.
CREATE INDEX idx_produit_categorie_prix ON produit (categorie_id, prix) WHERE actif;

-- Q2 : recherche par début de nom (LIKE 'abc%').
-- text_pattern_ops permet l'usage de l'index pour LIKE quel que soit le paramétrage régional.
CREATE INDEX idx_produit_nom ON produit (nom text_pattern_ops);

-- Q4 : paniers d'un client, filtrés par statut.
CREATE INDEX idx_panier_client_statut ON panier (client_id, statut);

-- Q5 : dernières commandes d'un client.
-- Index composite (client, date décroissante) : lecture directe des 20 dernières, sans tri.
CREATE INDEX idx_commande_client_date ON commande (client_id, date_commande DESC);

-- Q7 et Q10 : filtres sur une période de dates de commande.
-- INCLUDE ajoute statut_id et montant_total : Q10 peut se passer de lire la table.
CREATE INDEX idx_commande_date ON commande (date_commande) INCLUDE (statut_id, montant_total);

-- Q8 : produits d'un vendeur, puis leurs lignes de commande.
CREATE INDEX idx_produit_vendeur ON produit (vendeur_id);
CREATE INDEX idx_ligne_commande_produit ON ligne_commande (produit_id) INCLUDE (commande_id, quantite, prix_unitaire);

-- Q7 : lecture des lignes d'une commande sans passer par la table (index couvrant).
CREATE INDEX idx_ligne_commande_commande ON ligne_commande (commande_id) INCLUDE (produit_id, quantite);

-- Réglage : coût estimé d'un accès aléatoire. La valeur par défaut (4) suppose un disque dur
-- mécanique ; sur SSD, 1.1 est la valeur courante et le planificateur choisit mieux ses index.
-- Appliqué à la base courante pour les nouvelles connexions.
DO $$ BEGIN
    EXECUTE format('ALTER DATABASE %I SET random_page_cost = 1.1', current_database());
END $$;

-- VACUUM renseigne la « visibility map » : sans elle, un parcours d'index seul
-- (Index Only Scan) doit quand même lire la table. ANALYSE met les statistiques à jour.
VACUUM (ANALYZE) commande;
VACUUM (ANALYZE) ligne_commande;
VACUUM (ANALYZE) produit;
VACUUM (ANALYZE) panier;

-- ---------------------------------------------------------------------
-- Q7 réécrite : on agrège d'abord les lignes par produit, puis on ne joint
-- la table produit que pour les 10 premiers (et non pour les ~50 000 produits vendus).
-- ---------------------------------------------------------------------
-- EXPLAIN (ANALYZE, BUFFERS)
-- SELECT p.id, p.nom, t.total_vendu
-- FROM (
--     SELECT lc.produit_id, SUM(lc.quantite) AS total_vendu
--     FROM ligne_commande lc
--     JOIN commande c ON c.id = lc.commande_id
--     WHERE c.date_commande >= now() - interval '30 days'
--     GROUP BY lc.produit_id
--     ORDER BY total_vendu DESC
--     LIMIT 10
-- ) t
-- JOIN produit p ON p.id = t.produit_id
-- ORDER BY t.total_vendu DESC;

-- ---------------------------------------------------------------------
-- Taille des index créés (leur coût en espace disque)
-- ---------------------------------------------------------------------
SELECT indexrelname AS index, pg_size_pretty(pg_relation_size(indexrelid)) AS taille
FROM pg_stat_user_indexes
WHERE schemaname = 'doualamarket' AND indexrelname LIKE 'idx_%'
ORDER BY pg_relation_size(indexrelid) DESC;
