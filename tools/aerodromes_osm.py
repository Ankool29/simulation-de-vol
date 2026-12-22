"""Voies de circulation et aires de stationnement des aérodromes de France (OpenStreetMap, Overpass), et extrémités des pistes qui manquent dans OurAirports.

python tools/aerodromes_osm.py  ->  donnees/aerodromes_osm.json
{"<OACI>": {"voies": [{"l": largeur_m, "p": [[lat, lon], ...]}], "aires": [[[lat, lon], ...]]}} (moins de 4 km de l'aérodrome le plus proche)
À lancer après aerodromes.py : complète ou retire de donnees/aerodromes_france.json les pistes sans extrémités.
Lancé par .github/workflows/osm.yml (le fichier produit est enregistré dans le dépôt).
"""
import json
import math
import urllib.parse
import urllib.request

elements = []

REQUETE = """[out:json][timeout:170][bbox:41.2,-5.3,51.2,9.7];
(way["aeroway"="taxiway"];way["aeroway"="apron"];way["aeroway"="runway"];);
out geom;"""

import sys
import time

MIROIRS = ["https://overpass.private.coffee/api/interpreter", "https://overpass-api.de/api/interpreter",
           "https://maps.mail.ru/osm/tools/overpass/api/interpreter", "https://overpass.kumi.systems/api/interpreter"]
for essai in range(3):
    for url in MIROIRS:
        try:
            req = urllib.request.Request(url + "?" + urllib.parse.urlencode({"data": REQUETE}),
                                         headers={"User-Agent": "simulation-de-vol/1.0 (github.com/Ankool29/simulation-de-vol)", "Accept": "application/json"})
            with urllib.request.urlopen(req, timeout=180) as r:
                elements = json.load(r)["elements"]
            break
        except Exception as e:
            print(f"{url} : {str(e)[:150]}")
    if elements:
        break
    time.sleep(20)
if not elements:
    sys.exit("aucune réponse d'Overpass")
FICHIER = "donnees/aerodromes_france.json"
ports = json.load(open(FICHIER))


def metres(p, q):
    """Écart q - p en mètres (est, nord)."""
    return (q[1] - p[1]) * 111320 * math.cos(math.radians(p[0])), (q[0] - p[0]) * 111320


def plus_proche(pt, rayon):
    d, a = min((math.hypot(*metres(pt, (a["lat"], a["lon"]))), k) for k, a in enumerate(ports))
    return ports[a]["oaci"] if d < rayon else None


sortie, pistes = {}, []
for el in elements:
    pts = [[round(g["lat"], 6), round(g["lon"], 6)] for g in el.get("geometry", [])]
    if len(pts) < 2:
        continue
    t = el.get("tags", {})
    if t.get("aeroway") == "runway":
        if pts[0] != pts[-1]:
            pistes.append((pts[0], pts[-1]))
        continue
    oaci = plus_proche(pts[0], 4000)
    if not oaci:
        continue
    ad = sortie.setdefault(oaci, {"voies": [], "aires": []})
    if t.get("aeroway") == "taxiway":
        try:
            l = float(str(t.get("width", "15")).split()[0])
        except ValueError:
            l = 15.0
        ad["voies"].append({"l": min(max(l, 8.0), 30.0), "p": pts})
    elif len(pts) >= 4:
        ad["aires"].append(pts)
json.dump(sortie, open("donnees/aerodromes_osm.json", "w"), separators=(",", ":"))
print(f"{len(sortie)} aérodromes, {sum(len(a['voies']) for a in sortie.values())} voies de circulation, {sum(len(a['aires']) for a in sortie.values())} aires")

# extrémités manquantes : piste OSM à moins de 2 km, orientée comme le numéro (± 20°), de longueur la plus proche
completees, retirees = 0, []
for a in ports:
    gardees = []
    for p in a["pistes"]:
        if p["a"] is None:
            choix = []
            chiffres = "".join(c for c in p["noms"][0] if c.isdigit())
            for q, r in pistes:
                if math.hypot(*metres((a["lat"], a["lon"]), q)) > 2000 or not chiffres:
                    continue
                for u, v in ((q, r), (r, q)):
                    e, n = metres(u, v)
                    cap = math.degrees(math.atan2(e, n)) % 360
                    if abs((cap - int(chiffres) * 10 + 180) % 360 - 180) <= 20 and math.hypot(e, n) >= 250:
                        choix.append((abs(math.hypot(e, n) - p["longueur_m"]), u, v, cap, math.hypot(e, n)))
            if not choix:
                retirees.append(f"{a['oaci']} {'/'.join(p['noms'])}")
                continue
            _, u, v, cap, lg = min(choix)
            p.update({"a": u, "b": v, "cap": round(cap, 1), "longueur_m": round(lg)})
            completees += 1
        gardees.append(p)
    a["pistes"] = sorted(gardees, key=lambda p: -p["longueur_m"])
ports = [a for a in ports if a["pistes"]]
json.dump(ports, open(FICHIER, "w"), ensure_ascii=False, indent=1)
print(f"{len(ports)} aérodromes ; pistes complétées par OSM : {completees} ; retirées faute de tracé : {', '.join(retirees)}")
