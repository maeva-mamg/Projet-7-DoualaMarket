#!/usr/bin/env bash
# =====================================================================
# Projet 7 : DoualaMarket (e-commerce et performance)
# Script 09 : sauvegarde et restauration testées, avec temps mesurés
# SGBD : PostgreSQL (outils pg_dump et pg_restore). À lancer sous Linux ou WSL.
#
# Utilisation :
#   ./09_sauvegarde_restauration.sh sauvegarde     # 3 formats de sauvegarde, temps et tailles
#   ./09_sauvegarde_restauration.sh restauration   # restauration complète dans une base neuve + vérification
#   ./09_sauvegarde_restauration.sh accident       # suppression accidentelle d'une table, puis restauration de cette seule table
#
# Variables modifiables : BASE (base d'origine), DOSSIER (où ranger les sauvegardes).
# Si l'accès demande un mot de passe : export PGPASSWORD='...' ; et PGUSER, PGHOST si besoin.
# =====================================================================
set -euo pipefail

BASE="${BASE:-dm_test}"
BASE_RESTAUREE="${BASE}_restauree"
DOSSIER="${DOSSIER:-./sauvegardes}"
SCHEMA="doualamarket"
mkdir -p "$DOSSIER"

# Mesure le temps d'une commande, en secondes
chrono() {
    local libelle="$1"; shift
    local debut fin
    debut=$(date +%s.%N)
    "$@"
    fin=$(date +%s.%N)
    printf '>>> %-48s %8.1f s\n' "$libelle" "$(echo "$fin - $debut" | bc)"
}

taille() { du -sh "$1" | cut -f1; }

# Empreinte de contrôle : nombre de lignes de chaque table et total des montants
empreinte() {
    psql -X -At -d "$1" -c "
      SELECT 'categorie='      || count(*) FROM $SCHEMA.categorie      UNION ALL
      SELECT 'vendeur='        || count(*) FROM $SCHEMA.vendeur        UNION ALL
      SELECT 'client='         || count(*) FROM $SCHEMA.client         UNION ALL
      SELECT 'adresse='        || count(*) FROM $SCHEMA.adresse        UNION ALL
      SELECT 'produit='        || count(*) FROM $SCHEMA.produit        UNION ALL
      SELECT 'panier='         || count(*) FROM $SCHEMA.panier         UNION ALL
      SELECT 'ligne_panier='   || count(*) FROM $SCHEMA.ligne_panier   UNION ALL
      SELECT 'commande='       || count(*) FROM $SCHEMA.commande       UNION ALL
      SELECT 'ligne_commande=' || count(*) FROM $SCHEMA.ligne_commande UNION ALL
      SELECT 'paiement='       || count(*) FROM $SCHEMA.paiement       UNION ALL
      SELECT 'transporteur='   || count(*) FROM $SCHEMA.transporteur   UNION ALL
      SELECT 'livraison='      || count(*) FROM $SCHEMA.livraison      UNION ALL
      SELECT 'avis='           || count(*) FROM $SCHEMA.avis           UNION ALL
      SELECT 'total_montants=' || sum(montant_total) FROM $SCHEMA.commande;" | sort
}

case "${1:-}" in

sauvegarde)
    echo "=== Sauvegarde de la base $BASE ==="
    rm -rf "$DOSSIER/complet.dump" "$DOSSIER/parallele" "$DOSSIER/texte.sql.gz"
    # 1. Format « custom » : un seul fichier compressé, restauration sélective possible
    chrono "pg_dump format custom" pg_dump -Fc -d "$BASE" -f "$DOSSIER/complet.dump"
    # 2. Format « directory » avec 4 processus en parallèle
    chrono "pg_dump format directory, 4 processus" pg_dump -Fd -j 4 -d "$BASE" -f "$DOSSIER/parallele"
    # 3. Format texte SQL compressé (lisible, portable)
    chrono "pg_dump format texte SQL + gzip" bash -c "pg_dump -Fp -d '$BASE' | gzip > '$DOSSIER/texte.sql.gz'"
    echo
    echo "Tailles :"
    echo "  custom    : $(taille "$DOSSIER/complet.dump")"
    echo "  directory : $(taille "$DOSSIER/parallele")"
    echo "  texte gz  : $(taille "$DOSSIER/texte.sql.gz")"
    echo "  base      : $(psql -X -At -d "$BASE" -c "SELECT pg_size_pretty(pg_database_size('$BASE'))")"
    ;;

restauration)
    echo "=== Restauration complète dans la base $BASE_RESTAUREE ==="
    dropdb --if-exists "$BASE_RESTAUREE"
    createdb "$BASE_RESTAUREE"
    chrono "pg_restore (custom, 4 processus)" pg_restore -j 4 -d "$BASE_RESTAUREE" "$DOSSIER/complet.dump"
    chrono "ANALYZE après restauration" psql -X -q -d "$BASE_RESTAUREE" -c "ANALYZE"
    echo
    echo "Vérification : empreinte de la base d'origine et de la base restaurée"
    empreinte "$BASE" > "$DOSSIER/empreinte_origine.txt"
    empreinte "$BASE_RESTAUREE" > "$DOSSIER/empreinte_restauree.txt"
    if diff -q "$DOSSIER/empreinte_origine.txt" "$DOSSIER/empreinte_restauree.txt" > /dev/null; then
        echo "RÉSULTAT : identiques (14 contrôles : 13 comptages de lignes et le total des montants)"
    else
        echo "RÉSULTAT : DIFFÉRENCES détectées"; diff "$DOSSIER/empreinte_origine.txt" "$DOSSIER/empreinte_restauree.txt"
    fi
    echo "Index présents dans la base restaurée : $(psql -X -At -d "$BASE_RESTAUREE" -c "SELECT count(*) FROM pg_indexes WHERE schemaname='$SCHEMA'")"
    ;;

accident)
    echo "=== Suppression accidentelle, puis restauration de la seule table avis ==="
    echo "Avant l'accident : $(psql -X -At -d "$BASE_RESTAUREE" -c "SELECT count(*) FROM $SCHEMA.avis") avis"
    psql -X -q -d "$BASE_RESTAUREE" -c "TRUNCATE $SCHEMA.avis"      # l'accident
    echo "Après l'accident : $(psql -X -At -d "$BASE_RESTAUREE" -c "SELECT count(*) FROM $SCHEMA.avis") avis"
    chrono "pg_restore d'une seule table (avis)" \
        pg_restore --data-only -n "$SCHEMA" -t avis -d "$BASE_RESTAUREE" "$DOSSIER/complet.dump"
    echo "Après restauration : $(psql -X -At -d "$BASE_RESTAUREE" -c "SELECT count(*) FROM $SCHEMA.avis") avis"
    ;;

*)
    echo "Utilisation : $0 {sauvegarde|restauration|accident}"; exit 1 ;;
esac
