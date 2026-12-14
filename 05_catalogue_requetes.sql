-- =====================================================================
-- Projet 7 : DoualaMarket (e-commerce et performance)
-- Script 05 : catalogue de 15 requêtes avancées
-- SGBD : PostgreSQL. À exécuter après 01, 02 et 04 (les index accélèrent plusieurs requêtes).
--
-- Pour chaque requête : le besoin métier, les notions SQL utilisées, la requête,
-- puis un extrait du résultat (obtenu sur ma machine de test : les valeurs liées aux
-- dates, aux montants ou aux durées seront différentes chez vous, les données étant
-- générées avec la date du jour).
--
-- Notions couvertes : jointures multiples, sous-requêtes (FROM, corrélée, NOT EXISTS),
-- GROUP BY / HAVING, CTE (dont récursive), fonctions de fenêtrage (LAG, RANK, NTILE),
-- vue.
-- =====================================================================

SET search_path TO doualamarket;

-- ---------------------------------------------------------------------
-- Requête 1 : Meilleurs vendeurs par chiffre d'affaires
-- Besoin métier : La direction veut identifier les 10 vendeurs qui génèrent le plus de chiffre d'affaires (commandes annulées exclues).
-- Notions : jointures multiples (4 tables), GROUP BY
-- ---------------------------------------------------------------------
SELECT v.id, v.nom_boutique, v.ville,
       COUNT(DISTINCT c.id)                AS nb_commandes,
       SUM(lc.quantite * lc.prix_unitaire) AS chiffre_affaires
FROM vendeur v
JOIN produit p         ON p.vendeur_id = v.id
JOIN ligne_commande lc ON lc.produit_id = p.id
JOIN commande c        ON c.id = lc.commande_id
WHERE c.statut_id <> 5
GROUP BY v.id, v.nom_boutique, v.ville
ORDER BY chiffre_affaires DESC
LIMIT 10;

-- Résultat (extrait, 13.0 s sur ma machine) :
--     id  | nom_boutique  |   ville   | nb_commandes | chiffre_affaires 
--   ------+---------------+-----------+--------------+------------------
--    1683 | Boutique 1683 | Kribi     |         1754 |     546860341.00
--     151 | Boutique 151  | Buea      |         1805 |     447943589.00
--    1532 | Boutique 1532 | Garoua    |         1863 |     385653300.00
--     474 | Boutique 474  | Bafoussam |         1897 |     375393157.00
--    1402 | Boutique 1402 | Bafoussam |         1437 |     374509658.00
--     720 | Boutique 720  | Douala    |         1600 |     341227812.00
--     386 | Boutique 386  | Bafoussam |         1423 |     333161874.00
--    1676 | Boutique 1676 | Garoua    |         1462 |     328521087.00
--   (extrait : suite non reproduite)

-- ---------------------------------------------------------------------
-- Requête 2 : Clients fidèles
-- Besoin métier : Le marketing veut les clients qui ont passé au moins 10 commandes (hors annulées), pour leur proposer un programme de fidélité.
-- Notions : jointure, GROUP BY, HAVING
-- ---------------------------------------------------------------------
SELECT cl.id, cl.nom, cl.prenom,
       COUNT(*)           AS nb_commandes,
       SUM(c.montant_total) AS total_depense
FROM client cl
JOIN commande c ON c.client_id = cl.id
WHERE c.statut_id <> 5
GROUP BY cl.id, cl.nom, cl.prenom
HAVING COUNT(*) >= 10
ORDER BY total_depense DESC
LIMIT 10;

-- Résultat (extrait, 1.2 s sur ma machine) :
--      id   |    nom    | prenom | nb_commandes | total_depense 
--   --------+-----------+--------+--------------+---------------
--     85731 | Kamga     | Grace  |           13 |    9577117.00
--     86097 | Tagne     | Brice  |           13 |    9241771.00
--     99258 | Tchouassi | Paul   |           13 |    8902851.00
--    126627 | Fotso     | Marie  |           13 |    8528992.00
--    185286 | Ndzana    | Grace  |           12 |    8463153.00
--     55077 | Nkoulou   | Carine |           13 |    8243689.00
--     38217 | Ngono     | Joel   |           11 |    7922565.00
--     83236 | Mbouda    | Eric   |           10 |    7896634.00
--   (extrait : suite non reproduite)

-- ---------------------------------------------------------------------
-- Requête 3 : Produits jamais commandés
-- Besoin métier : Le catalogue contient-il des produits qui ne se vendent jamais ? Le total apparaît sur chaque ligne.
-- Notions : sous-requête corrélée (NOT EXISTS), fonction de fenêtrage
-- ---------------------------------------------------------------------
SELECT p.id, p.nom, p.prix,
       COUNT(*) OVER () AS total_produits_jamais_commandes
FROM produit p
WHERE NOT EXISTS (SELECT 1 FROM ligne_commande lc WHERE lc.produit_id = p.id)
ORDER BY p.id
LIMIT 10;

-- Résultat (extrait, 0.4 s sur ma machine) :
--     id   |      nom      |   prix    | total_produits_jamais_commandes 
--   -------+---------------+-----------+---------------------------------
--    69954 | Produit 69954 |  62378.00 |                            1373
--    76864 | Produit 76864 |   1042.00 |                            1373
--    77208 | Produit 77208 | 100295.00 |                            1373
--    81794 | Produit 81794 |   9293.00 |                            1373
--    82429 | Produit 82429 |  84487.00 |                            1373
--    84781 | Produit 84781 |  92140.00 |                            1373
--    85443 | Produit 85443 |  52412.00 |                            1373
--    88990 | Produit 88990 |  22944.00 |                            1373
--   (extrait : suite non reproduite)

-- ---------------------------------------------------------------------
-- Requête 4 : Produits anormalement chers pour leur catégorie
-- Besoin métier : Repérer les produits dont le prix dépasse 3 fois le prix moyen de leur catégorie (erreur de saisie possible).
-- Notions : sous-requête dans FROM, agrégation
-- ---------------------------------------------------------------------
SELECT p.id, p.nom, p.prix, ROUND(m.prix_moyen_categorie, 0) AS prix_moyen_categorie
FROM produit p
JOIN (SELECT categorie_id, AVG(prix) AS prix_moyen_categorie
      FROM produit
      GROUP BY categorie_id) m ON m.categorie_id = p.categorie_id
WHERE p.prix > 3 * m.prix_moyen_categorie
ORDER BY p.prix DESC
LIMIT 10;

-- Résultat (extrait, 0.3 s sur ma machine) :
--      id   |      nom       |   prix    | prix_moyen_categorie 
--   --------+----------------+-----------+----------------------
--    280723 | Produit 280723 | 200499.00 |                50812
--    283360 | Produit 283360 | 200498.00 |                50206
--    190431 | Produit 190431 | 200493.00 |                52298
--    194712 | Produit 194712 | 200490.00 |                52373
--     46071 | Produit 46071  | 200489.00 |                49089
--     64435 | Produit 64435  | 200483.00 |                52298
--    279714 | Produit 279714 | 200479.00 |                50821
--    266344 | Produit 266344 | 200477.00 |                51223
--   (extrait : suite non reproduite)

-- ---------------------------------------------------------------------
-- Requête 5 : Chiffre d'affaires mensuel et variation
-- Besoin métier : Suivre le chiffre d'affaires de chaque mois et son évolution par rapport au mois précédent.
-- Notions : expression de table (CTE), fonction de fenêtrage LAG
-- ---------------------------------------------------------------------
WITH mensuel AS (
    SELECT date_trunc('month', date_commande) AS mois,
           SUM(montant_total)                 AS ca
    FROM commande
    WHERE statut_id <> 5
    GROUP BY 1
)
SELECT mois::date,
       ca,
       LAG(ca) OVER (ORDER BY mois) AS ca_mois_precedent,
       ROUND((ca - LAG(ca) OVER (ORDER BY mois))
             / NULLIF(LAG(ca) OVER (ORDER BY mois), 0) * 100, 1) AS variation_pct
FROM mensuel
ORDER BY mois DESC
LIMIT 12;

-- Résultat (extrait, 0.4 s sur ma machine) :
--       mois    |       ca       | ca_mois_precedent | variation_pct 
--   ------------+----------------+-------------------+---------------
--    2026-11-01 | 11506126693.00 |    14518364493.00 |         -20.7
--    2026-10-01 | 14518364493.00 |    13988634239.00 |           3.8
--    2026-09-01 | 13988634239.00 |    14628542831.00 |          -4.4
--    2026-08-01 | 14628542831.00 |    14463368582.00 |           1.1
--    2026-07-01 | 14463368582.00 |    13941086635.00 |           3.7
--    2026-06-01 | 13941086635.00 |    14539081390.00 |          -4.1
--    2026-05-01 | 14539081390.00 |    14198074686.00 |           2.4
--    2026-04-01 | 14198074686.00 |    14681698791.00 |          -3.3
--   (extrait : suite non reproduite)

-- ---------------------------------------------------------------------
-- Requête 6 : Panier moyen par ville de livraison
-- Besoin métier : Comparer le montant moyen d'une commande selon la ville de livraison, pour cibler les campagnes locales.
-- Notions : jointure, GROUP BY, AVG
-- ---------------------------------------------------------------------
SELECT a.ville,
       COUNT(*)                     AS nb_commandes,
       ROUND(AVG(c.montant_total), 0) AS panier_moyen
FROM commande c
JOIN adresse a ON a.id = c.adresse_id
WHERE c.statut_id <> 5
GROUP BY a.ville
ORDER BY panier_moyen DESC;

-- Résultat (extrait, 1.0 s sur ma machine) :
--      ville   | nb_commandes | panier_moyen 
--   -----------+--------------+--------------
--    Garoua    |       113312 |       377049
--    Buea      |       112365 |       376739
--    Bamenda   |       112135 |       376474
--    Yaounde   |       112565 |       376360
--    Bafoussam |       112621 |       375631
--    Limbe     |       112583 |       374706
--    Kribi     |       112302 |       374403
--    Douala    |       112659 |       373929
--   (extrait : suite non reproduite)

-- ---------------------------------------------------------------------
-- Requête 7 : Taux d'abandon des paniers par mois
-- Besoin métier : Mesurer la part de paniers abandonnés chaque mois, indicateur central de la problématique (commandes perdues).
-- Notions : agrégation conditionnelle (FILTER), GROUP BY
-- ---------------------------------------------------------------------
SELECT date_trunc('month', date_creation)::date AS mois,
       COUNT(*)                                  AS paniers,
       COUNT(*) FILTER (WHERE statut = 'abandonne') AS abandonnes,
       ROUND(100.0 * COUNT(*) FILTER (WHERE statut = 'abandonne') / COUNT(*), 1) AS taux_abandon_pct
FROM panier
GROUP BY 1
ORDER BY 1 DESC
LIMIT 6;

-- Résultat (extrait, 0.5 s sur ma machine) :
--       mois    | paniers | abandonnes | taux_abandon_pct 
--   ------------+---------+------------+------------------
--    2026-12-01 |    1869 |       1130 |             60.5
--    2026-11-01 |   12530 |       7542 |             60.2
--    2026-10-01 |   12924 |       7732 |             59.8
--    2026-09-01 |   12632 |       7663 |             60.7
--    2026-08-01 |   12819 |       7714 |             60.2
--    2026-07-01 |   12838 |       7705 |             60.0
--   (6 rows)

-- ---------------------------------------------------------------------
-- Requête 8 : Top 3 des produits par catégorie principale
-- Besoin métier : Pour chaque catégorie racine, afficher les 3 produits les plus vendus (mise en avant en page d'accueil).
-- Notions : CTE, jointures, fonction de fenêtrage RANK avec PARTITION BY
-- ---------------------------------------------------------------------
WITH ventes AS (
    SELECT p.id, p.nom,
           COALESCE(cat.categorie_parent_id, cat.id) AS racine_id,
           SUM(lc.quantite)                          AS vendu
    FROM ligne_commande lc
    JOIN produit p     ON p.id = lc.produit_id
    JOIN categorie cat ON cat.id = p.categorie_id
    GROUP BY p.id, p.nom, COALESCE(cat.categorie_parent_id, cat.id)
)
SELECT r.nom AS categorie, v.nom AS produit, v.vendu, v.rang
FROM (SELECT ventes.*,
             RANK() OVER (PARTITION BY racine_id ORDER BY vendu DESC) AS rang
      FROM ventes) v
JOIN categorie r ON r.id = v.racine_id
WHERE v.rang <= 3
ORDER BY r.nom, v.rang;

-- Résultat (extrait, 1.5 s sur ma machine) :
--     categorie   |  produit   | vendu | rang 
--   --------------+------------+-------+------
--    Alimentation | Produit 10 |  2269 |    1
--    Alimentation | Produit 20 |  1644 |    2
--    Alimentation | Produit 36 |  1240 |    3
--    Auto         | Produit 5  |  3116 |    1
--    Auto         | Produit 9  |  2293 |    2
--    Auto         | Produit 29 |  1354 |    3
--    Beaute       | Produit 3  |  4323 |    1
--    Beaute       | Produit 8  |  2638 |    2
--   (extrait : suite non reproduite)

-- ---------------------------------------------------------------------
-- Requête 9 : Vendeurs les mieux notés
-- Besoin métier : Identifier les vendeurs avec au moins 200 avis, classés par note moyenne, pour un label « vendeur de confiance ».
-- Notions : jointures multiples, GROUP BY, HAVING
-- ---------------------------------------------------------------------
SELECT v.id, v.nom_boutique,
       COUNT(*)                AS nb_avis,
       ROUND(AVG(a.note), 2)   AS note_moyenne
FROM vendeur v
JOIN produit p ON p.vendeur_id = v.id
JOIN avis a    ON a.produit_id = p.id
GROUP BY v.id, v.nom_boutique
HAVING COUNT(*) >= 200
ORDER BY note_moyenne DESC, nb_avis DESC
LIMIT 10;

-- Résultat (extrait, 2.2 s sur ma machine) :
--     id  | nom_boutique  | nb_avis | note_moyenne 
--   ------+---------------+---------+--------------
--      84 | Boutique 84   |     230 |         4.26
--     349 | Boutique 349  |     227 |         4.26
--    1431 | Boutique 1431 |     334 |         4.24
--    1161 | Boutique 1161 |     227 |         4.24
--    1623 | Boutique 1623 |     204 |         4.24
--     284 | Boutique 284  |     273 |         4.23
--     724 | Boutique 724  |     259 |         4.23
--      86 | Boutique 86   |     249 |         4.23
--   (extrait : suite non reproduite)

-- ---------------------------------------------------------------------
-- Requête 10 : Délai moyen de livraison par transporteur
-- Besoin métier : Évaluer les transporteurs sur le délai moyen entre expédition et livraison, pour renégocier avec les plus lents.
-- Notions : jointure, calcul sur dates, GROUP BY
-- ---------------------------------------------------------------------
SELECT t.id, t.nom,
       COUNT(*) AS livraisons,
       ROUND((AVG(EXTRACT(EPOCH FROM (l.date_livraison - l.date_expedition)) / 86400))::numeric, 2)
           AS delai_moyen_jours
FROM livraison l
JOIN transporteur t ON t.id = l.transporteur_id
WHERE l.statut = 'livree'
GROUP BY t.id, t.nom
ORDER BY delai_moyen_jours DESC
LIMIT 10;

-- Résultat (extrait, 1.9 s sur ma machine) :
--    id |       nom       | livraisons | delai_moyen_jours 
--   ----+-----------------+------------+-------------------
--     3 | Transporteur 3  |       7657 |              4.04
--    74 | Transporteur 74 |       7481 |              4.04
--    89 | Transporteur 89 |       7549 |              4.04
--    54 | Transporteur 54 |       7445 |              4.03
--    79 | Transporteur 79 |       7396 |              4.03
--    29 | Transporteur 29 |       7484 |              4.03
--    62 | Transporteur 62 |       7720 |              4.03
--    52 | Transporteur 52 |       7367 |              4.03
--   (extrait : suite non reproduite)

-- ---------------------------------------------------------------------
-- Requête 11 : Clients à relancer
-- Besoin métier : Lister les clients dont la dernière commande date de plus de 12 mois, pour une campagne de réactivation.
-- Notions : jointure, GROUP BY, HAVING sur un agrégat de dates
-- ---------------------------------------------------------------------
SELECT cl.id, cl.nom, cl.prenom,
       MAX(c.date_commande)::date AS derniere_commande
FROM client cl
JOIN commande c ON c.client_id = cl.id
GROUP BY cl.id, cl.nom, cl.prenom
HAVING MAX(c.date_commande) < now() - interval '12 months'
ORDER BY derniere_commande DESC
LIMIT 10;

-- Résultat (extrait, 0.3 s sur ma machine) :
--     id   |   nom   | prenom | derniere_commande 
--   -------+---------+--------+-------------------
--    24541 | Nganou  | Herve  | 2025-12-07
--    54275 | Tagne   | Marie  | 2025-12-07
--    17953 | Essomba | Ines   | 2025-12-07
--     7656 | Ngono   | Joel   | 2025-12-07
--     5161 | Fotso   | Brice  | 2025-12-07
--    35900 | Ngono   | Ines   | 2025-12-07
--     5888 | Tagne   | Carine | 2025-12-07
--    11729 | Fotso   | Ines   | 2025-12-07
--   (extrait : suite non reproduite)

-- ---------------------------------------------------------------------
-- Requête 12 : Produits souvent achetés ensemble
-- Besoin métier : Trouver les paires de produits les plus souvent présentes dans une même commande sur 6 mois (suggestions « souvent achetés ensemble »).
-- Notions : CTE utilisée deux fois, auto-jointure, HAVING
-- ---------------------------------------------------------------------
WITH recentes AS (
    SELECT lc.commande_id, lc.produit_id
    FROM ligne_commande lc
    JOIN commande c ON c.id = lc.commande_id
    WHERE c.date_commande >= now() - interval '6 months'
)
SELECT a.produit_id AS produit_a,
       b.produit_id AS produit_b,
       COUNT(*)     AS fois_ensemble
FROM recentes a
JOIN recentes b ON b.commande_id = a.commande_id
               AND b.produit_id > a.produit_id
GROUP BY a.produit_id, b.produit_id
HAVING COUNT(*) >= 2
ORDER BY fois_ensemble DESC
LIMIT 10;

-- Résultat (extrait, 2.1 s sur ma machine) :
--    produit_a | produit_b | fois_ensemble 
--   -----------+-----------+---------------
--            1 |       189 |             3
--            3 |       975 |             2
--            1 |        14 |             2
--            5 |        14 |             2
--            1 |       557 |             2
--            1 |      1347 |             2
--         1346 |      2202 |             2
--          233 |       510 |             2
--   (extrait : suite non reproduite)

-- ---------------------------------------------------------------------
-- Requête 13 : Tableau de bord vendeur (vue)
-- Besoin métier : Fournir à chaque vendeur une vue unique : produits actifs, chiffre d'affaires et note moyenne. La vue sert aussi au profil « vendeur » du plan de sécurité.
-- Notions : vue (CREATE VIEW), sous-requêtes scalaires corrélées
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_tableau_bord_vendeur AS
SELECT v.id AS vendeur_id, v.nom_boutique, v.ville,
       (SELECT COUNT(*) FROM produit p
         WHERE p.vendeur_id = v.id AND p.actif) AS produits_actifs,
       (SELECT COALESCE(SUM(lc.quantite * lc.prix_unitaire), 0)
          FROM produit p
          JOIN ligne_commande lc ON lc.produit_id = p.id
          JOIN commande c        ON c.id = lc.commande_id
         WHERE p.vendeur_id = v.id AND c.statut_id <> 5) AS chiffre_affaires,
       (SELECT ROUND(AVG(a.note), 2)
          FROM produit p
          JOIN avis a ON a.produit_id = p.id
         WHERE p.vendeur_id = v.id) AS note_moyenne
FROM vendeur v;

SELECT * FROM v_tableau_bord_vendeur WHERE vendeur_id = 42;

-- Résultat (extrait, 0.2 s sur ma machine) :
--    vendeur_id | nom_boutique |   ville   | produits_actifs | chiffre_affaires | note_moyenne 
--   ------------+--------------+-----------+-----------------+------------------+--------------
--            42 | Boutique 42  | Bafoussam |             129 |     203733538.00 |         3.95
--   (1 row)

-- ---------------------------------------------------------------------
-- Requête 14 : Poids des meilleurs clients dans le chiffre d'affaires
-- Besoin métier : Vérifier la concentration du chiffre d'affaires : quelle part représente chaque dixième de clients, du plus dépensier au moins dépensier ?
-- Notions : deux CTE, NTILE, fonction de fenêtrage sur agrégat
-- ---------------------------------------------------------------------
WITH ca_client AS (
    SELECT client_id, SUM(montant_total) AS ca
    FROM commande
    WHERE statut_id <> 5
    GROUP BY client_id
), classes AS (
    SELECT ca, NTILE(10) OVER (ORDER BY ca DESC) AS decile
    FROM ca_client
)
SELECT decile,
       COUNT(*) AS nb_clients,
       ROUND(SUM(ca) * 100.0 / SUM(SUM(ca)) OVER (), 1) AS part_du_ca_pct
FROM classes
GROUP BY decile
ORDER BY decile;

-- Résultat (extrait, 1.1 s sur ma machine) :
--    decile | nb_clients | part_du_ca_pct 
--   --------+------------+----------------
--         1 |      19792 |           23.1
--         2 |      19791 |           16.7
--         3 |      19791 |           13.8
--         4 |      19791 |           11.6
--         5 |      19791 |            9.8
--         6 |      19791 |            8.2
--         7 |      19791 |            6.7
--         8 |      19791 |            5.2
--   (extrait : suite non reproduite)

-- ---------------------------------------------------------------------
-- Requête 15 : Arborescence des catégories avec nombre de produits
-- Besoin métier : Pour chaque catégorie principale, compter ses sous-catégories et ses produits en parcourant l'arbre des catégories.
-- Notions : CTE récursive, jointures, GROUP BY
-- ---------------------------------------------------------------------
WITH RECURSIVE arbre AS (
    SELECT id, nom, id AS racine_id, 0 AS niveau
    FROM categorie
    WHERE categorie_parent_id IS NULL
  UNION ALL
    SELECT c.id, c.nom, a.racine_id, a.niveau + 1
    FROM categorie c
    JOIN arbre a ON c.categorie_parent_id = a.id
)
SELECT r.nom AS categorie_racine,
       COUNT(DISTINCT a.id) AS nb_categories,
       COUNT(p.id)          AS nb_produits
FROM arbre a
JOIN categorie r ON r.id = a.racine_id
LEFT JOIN produit p ON p.categorie_id = a.id
GROUP BY r.nom
ORDER BY nb_produits DESC;

-- Résultat (extrait, 0.3 s sur ma machine) :
--    categorie_racine | nb_categories | nb_produits 
--   ------------------+---------------+-------------
--    Jouets           |            10 |       25130
--    Electronique     |            10 |       25096
--    Informatique     |            10 |       25089
--    Livres           |            10 |       25061
--    Sport            |            10 |       25054
--    Alimentation     |            10 |       25050
--    Maison           |            10 |       25033
--    Mode             |            10 |       25025
--   (extrait : suite non reproduite)
