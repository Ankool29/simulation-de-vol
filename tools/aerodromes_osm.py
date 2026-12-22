"""Voies de circulation et aires de stationnement des aérodromes de Bretagne, Normandie et Pays de la Loire (OpenStreetMap, Overpass).

python tools/aerodromes_osm.py  ->  donnees/aerodromes_osm.json
{"voies": [{"l": largeur_m, "p": [[lat, lon], ...]}], "aires": [[[lat, lon], ...]]}
Lancé par .github/workflows/osm.yml (le fichier produit est enregistré dans le dépôt).
"""
import json
import urllib.parse
import urllib.request

elements = []

REQUETE = """[out:json][timeout:120];
(way["aeroway"="taxiway"](46.2,-5.3,50.2,1.9);way["aeroway"="apron"](46.2,-5.3,50.2,1.9););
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
voies, aires = [], []
for el in elements:
    pts = [[round(g["lat"], 6), round(g["lon"], 6)] for g in el.get("geometry", [])]
    if len(pts) < 2:
        continue
    t = el.get("tags", {})
    if t.get("aeroway") == "taxiway":
        try:
            l = float(str(t.get("width", "15")).split()[0])
        except ValueError:
            l = 15.0
        voies.append({"l": min(max(l, 8.0), 30.0), "p": pts})
    elif len(pts) >= 4:
        aires.append(pts)
json.dump({"voies": voies, "aires": aires}, open("donnees/aerodromes_osm.json", "w"), separators=(",", ":"))
print(f"{len(voies)} voies de circulation, {len(aires)} aires de stationnement")
