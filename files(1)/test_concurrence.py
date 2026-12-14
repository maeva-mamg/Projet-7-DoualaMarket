"""
Projet 7 : DoualaMarket - tests de concurrence (sessions simultanées)

Scénario : plusieurs clients achètent en même temps la dernière unité d'un produit.
Le programme ouvre plusieurs connexions à la base et rejoue les cas du protocole
(voir 07_concurrence_protocole.sql pour la version à la main avec deux fenêtres psql).

Prérequis : pip install psycopg2-binary ; scripts 01 et 02 exécutés.
Utilisation : python test_concurrence.py   (adapter DSN si besoin)
"""
import threading, time
import psycopg2
from psycopg2 import errors, extensions

DSN = "dbname=dm_test options='-c search_path=doualamarket'"
PRODUIT = 100

def connexion(isolation=extensions.ISOLATION_LEVEL_READ_COMMITTED):
    c = psycopg2.connect(DSN)
    c.set_session(isolation_level=isolation)
    return c

def reinitialiser(stock):
    c = connexion(); cur = c.cursor()
    cur.execute("UPDATE produit SET stock = %s WHERE id = %s", (stock, PRODUIT))
    c.commit(); c.close()

def stock_final():
    c = connexion(); cur = c.cursor()
    cur.execute("SELECT stock FROM produit WHERE id = %s", (PRODUIT,))
    s = cur.fetchone()[0]; c.close(); return s

def titre(t):
    print("\n" + "=" * 70 + "\n" + t + "\n" + "=" * 70)

# ---------------------------------------------------------------------
# Cas 1 : lecture puis écriture SANS verrou (anomalie de mise à jour perdue)
# ---------------------------------------------------------------------
def cas1():
    titre("Cas 1 : lecture puis écriture sans verrou (READ COMMITTED)")
    reinitialiser(1)
    a, b = connexion(), connexion(); ca, cb = a.cursor(), b.cursor()
    ca.execute("SELECT stock FROM produit WHERE id=%s", (PRODUIT,)); sa = ca.fetchone()[0]
    cb.execute("SELECT stock FROM produit WHERE id=%s", (PRODUIT,)); sb = cb.fetchone()[0]
    print(f"A lit stock = {sa} ; B lit stock = {sb}")
    ca.execute("UPDATE produit SET stock=%s WHERE id=%s", (sa - 1, PRODUIT)); a.commit()
    print("A écrit stock = 0 et valide : vente acceptée")
    cb.execute("UPDATE produit SET stock=%s WHERE id=%s", (sb - 1, PRODUIT)); b.commit()
    print("B écrit stock = 0 et valide : vente acceptée")
    print(f"=> ventes acceptées : 2 pour 1 unité en stock ; stock final = {stock_final()}  (ANOMALIE)")
    a.close(); b.close()

# ---------------------------------------------------------------------
# Cas 2 : SELECT ... FOR UPDATE (verrou explicite)
# ---------------------------------------------------------------------
def cas2():
    titre("Cas 2 : SELECT ... FOR UPDATE (verrou explicite)")
    reinitialiser(1)
    a, b = connexion(), connexion(); ca, cb = a.cursor(), b.cursor()
    ca.execute("SELECT stock FROM produit WHERE id=%s FOR UPDATE", (PRODUIT,)); sa = ca.fetchone()[0]
    print(f"A verrouille la ligne et lit stock = {sa}")
    res = {}
    def session_b():
        t0 = time.time()
        cb.execute("SELECT stock FROM produit WHERE id=%s FOR UPDATE", (PRODUIT,))
        res["stock"] = cb.fetchone()[0]; res["attente"] = time.time() - t0
    th = threading.Thread(target=session_b); th.start(); time.sleep(1.5)
    print(f"B tente le même verrou : toujours bloquée au bout de 1,5 s = {th.is_alive()}")
    ca.execute("UPDATE produit SET stock=%s WHERE id=%s", (sa - 1, PRODUIT)); a.commit()
    print("A écrit stock = 0 et valide : vente acceptée")
    th.join()
    print(f"B est débloquée après {res['attente']:.1f} s et lit stock = {res['stock']}")
    ventes = 1
    if res["stock"] >= 1:
        cb.execute("UPDATE produit SET stock=%s WHERE id=%s", (res["stock"] - 1, PRODUIT)); ventes += 1
    b.commit()
    print(f"=> ventes acceptées : {ventes} pour 1 unité ; stock final = {stock_final()}  (CORRECT)")
    a.close(); b.close()

# ---------------------------------------------------------------------
# Cas 3 : UPDATE atomique avec condition
# ---------------------------------------------------------------------
def cas3():
    titre("Cas 3 : UPDATE atomique (stock = stock - 1 WHERE stock >= 1)")
    reinitialiser(1)
    a, b = connexion(), connexion(); ca, cb = a.cursor(), b.cursor()
    ca.execute("UPDATE produit SET stock = stock - 1 WHERE id=%s AND stock >= 1", (PRODUIT,))
    print(f"A : lignes modifiées = {ca.rowcount} (vente acceptée, transaction encore ouverte)")
    res = {}
    def session_b():
        cb.execute("UPDATE produit SET stock = stock - 1 WHERE id=%s AND stock >= 1", (PRODUIT,))
        res["n"] = cb.rowcount
    th = threading.Thread(target=session_b); th.start(); time.sleep(1.5)
    print(f"B tente la même mise à jour : bloquée par le verrou de ligne = {th.is_alive()}")
    a.commit(); th.join(); b.commit()
    print(f"B débloquée : lignes modifiées = {res['n']} (vente refusée : stock épuisé)")
    print(f"=> ventes acceptées : 1 pour 1 unité ; stock final = {stock_final()}  (CORRECT)")
    a.close(); b.close()

# ---------------------------------------------------------------------
# Cas 4 et 5 : niveaux d'isolation REPEATABLE READ et SERIALIZABLE
# ---------------------------------------------------------------------
def cas_isolation(nom, niveau):
    titre(f"Cas : lecture puis écriture, niveau {nom}")
    reinitialiser(1)
    a, b = connexion(niveau), connexion(niveau); ca, cb = a.cursor(), b.cursor()
    ca.execute("SELECT stock FROM produit WHERE id=%s", (PRODUIT,)); sa = ca.fetchone()[0]
    cb.execute("SELECT stock FROM produit WHERE id=%s", (PRODUIT,)); sb = cb.fetchone()[0]
    print(f"A lit stock = {sa} ; B lit stock = {sb}")
    ca.execute("UPDATE produit SET stock=%s WHERE id=%s", (sa - 1, PRODUIT)); a.commit()
    print("A écrit stock = 0 et valide : vente acceptée")
    try:
        cb.execute("UPDATE produit SET stock=%s WHERE id=%s", (sb - 1, PRODUIT)); b.commit()
        print("B valide aussi : ANOMALIE")
    except errors.SerializationFailure as e:
        b.rollback()
        print("B reçoit une erreur et annule :", str(e).strip().splitlines()[0])
        print("=> B doit rejouer sa transaction ; elle lira alors stock =", stock_final())
    print(f"=> ventes acceptées : 1 pour 1 unité ; stock final = {stock_final()}  (CORRECT, avec nouvel essai)")
    a.close(); b.close()

# ---------------------------------------------------------------------
# Cas 6 : charge, 20 sessions simultanées pour un stock de 10
# ---------------------------------------------------------------------
def charge(methode, nb_sessions=20, stock=10):
    reinitialiser(stock)
    ok = []; barriere = threading.Barrier(nb_sessions)
    def client():
        c = connexion(); cur = c.cursor()
        barriere.wait()
        if methode == "naive":
            cur.execute("SELECT stock FROM produit WHERE id=%s", (PRODUIT,)); s = cur.fetchone()[0]
            if s >= 1:
                time.sleep(0.05)                      # traitement applicatif entre lecture et écriture
                cur.execute("UPDATE produit SET stock=%s WHERE id=%s", (s - 1, PRODUIT))
                c.commit(); ok.append(1)
            else:
                c.rollback()
        else:
            cur.execute("UPDATE produit SET stock = stock - 1 WHERE id=%s AND stock >= 1", (PRODUIT,))
            if cur.rowcount == 1:
                c.commit(); ok.append(1)
            else:
                c.rollback()
        c.close()
    ths = [threading.Thread(target=client) for _ in range(nb_sessions)]
    t0 = time.time(); [t.start() for t in ths]; [t.join() for t in ths]
    return len(ok), stock_final(), time.time() - t0

def cas6():
    titre("Cas 6 : 20 sessions simultanées, stock de 10 unités")
    for methode, label in (("naive", "lecture puis écriture sans verrou"), ("atomique", "UPDATE atomique conditionnel")):
        ventes, stock, duree = charge(methode)
        verdict = "CORRECT" if ventes == 10 and stock == 0 else "ANOMALIE"
        print(f"{label:38s} ventes acceptées = {ventes:2d} ; stock final = {stock:2d} ; durée = {duree:.2f} s  ({verdict})")

if __name__ == "__main__":
    cas1(); cas2(); cas3()
    cas_isolation("REPEATABLE READ", extensions.ISOLATION_LEVEL_REPEATABLE_READ)
    cas_isolation("SERIALIZABLE", extensions.ISOLATION_LEVEL_SERIALIZABLE)
    cas6()
    reinitialiser(50)
