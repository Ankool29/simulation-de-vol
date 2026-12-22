"""Aérodromes de France métropolitaine avec piste (OurAirports) -> donnees/aerodromes_france.json (champ « region » en plus).
Lancé par .github/workflows/osm.yml. Codes OACI « LF.. » seulement, pistes d'au moins 500 m avec coordonnées d'extrémités.
METAR supposé pour les aéroports moyens et grands (le jeu se rabat sur Open-Meteo sinon)."""
import csv
import io
import json
import math
import urllib.request

NOMS = {"LFRN": "Rennes", "LFRP": "Ploërmel", "LFRT": "Saint-Brieuc", "LFEC": "Ouessant", "LFRH": "Lorient", "LFRL": "Lanvéoc",
        "LFRQ": "Quimper", "LFRU": "Morlaix", "LFRV": "Vannes", "LFEA": "Belle-Île", "LFED": "Pontivy", "LFRB": "Brest", "LFRD": "Dinard",
        "LFRO": "Lannion", "LFRJ": "Landivisiau", "LFES": "Guiscriff", "LFSS": "Saint-Sulpice-des-Landes"}
REGIONS = {"FR-ARA": "Auvergne-Rhône-Alpes", "FR-BFC": "Bourgogne-Franche-Comté", "FR-BRE": "Bretagne", "FR-CVL": "Centre-Val de Loire",
           "FR-COR": "Corse", "FR-GES": "Grand Est", "FR-HDF": "Hauts-de-France", "FR-IDF": "Île-de-France", "FR-NOR": "Normandie",
           "FR-NAQ": "Nouvelle-Aquitaine", "FR-OCC": "Occitanie", "FR-PDL": "Pays de la Loire", "FR-PAC": "Provence-Alpes-Côte d'Azur"}
METAR = {"LFRB", "LFRQ", "LFRJ", "LFRL", "LFRN", "LFRD", "LFRT", "LFRO", "LFRH", "LFRV", "LFRM", "LFES"}


def lire(url):
    req = urllib.request.Request(url, headers={"User-Agent": "simulation-de-vol/1.0"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return list(csv.DictReader(io.StringIO(r.read().decode("utf-8"))))


def nombre(v, defaut=0.0):
    try:
        return float(v)
    except (TypeError, ValueError):
        return defaut


def revetue(r):
    return any(s in (r["surface"] or "").upper() for s in ("ASP", "CON", "PEM", "BIT"))


ports = [a for a in lire("https://davidmegginson.github.io/ourairports-data/airports.csv")
         if a["iso_region"] in REGIONS and a["ident"].startswith("LF") and a["type"] in ("small_airport", "medium_airport", "large_airport")]
pistes = {}
for r in lire("https://davidmegginson.github.io/ourairports-data/runways.csv"):
    pistes.setdefault(r["airport_ident"], []).append(r)
sortie = []  # pistes sans coordonnées d'extrémités : a et b à None, complétées par OpenStreetMap (aerodromes_osm.py)
for a in ports:
    liste = []
    for r in pistes.get(a["ident"], []):
        if r["closed"] == "1":
            continue
        mini = 300 if nombre(a["elevation_ft"]) > 2500 else 500  # altiports : pistes courtes acceptées
        if not r["le_latitude_deg"] or not r["he_latitude_deg"]:
            if nombre(r["length_ft"]) * 0.3048 >= mini:
                liste.append({"noms": [r["le_ident"], r["he_ident"]], "a": None, "b": None, "cap": 0.0, "longueur_m": round(nombre(r["length_ft"]) * 0.3048),
                              "largeur_m": round(nombre(r["width_ft"], 82) * 0.3048, 1), "revetue": revetue(r)})
            continue
        la, lo, lb, mb = (nombre(r[k]) for k in ("le_latitude_deg", "le_longitude_deg", "he_latitude_deg", "he_longitude_deg"))
        longueur = nombre(r["length_ft"]) * 0.3048 or math.hypot((lb - la) * 111320, (mb - lo) * 111320 * math.cos(math.radians(la)))
        if longueur < mini:
            continue
        cap = nombre(r["le_heading_degT"], math.degrees(math.atan2((mb - lo) * math.cos(math.radians(la)), lb - la)) % 360)
        liste.append({"noms": [r["le_ident"], r["he_ident"]], "a": [la, lo], "b": [lb, mb], "cap": round(cap, 1),
                      "longueur_m": round(longueur), "largeur_m": round(nombre(r["width_ft"], 82) * 0.3048, 1),
                      "revetue": revetue(r)})
    if liste:
        liste.sort(key=lambda p: -p["longueur_m"])
        sortie.append({"oaci": a["ident"], "nom": NOMS.get(a["ident"], a["municipality"] or a["name"]), "lat": nombre(a["latitude_deg"]), "lon": nombre(a["longitude_deg"]),
                       "altitude_m": round(nombre(a["elevation_ft"]) * 0.3048), "metar": a["ident"] in METAR or a["type"] != "small_airport",
                       "region": REGIONS[a["iso_region"]], "pistes": liste})
sortie.sort(key=lambda a: a["oaci"])
json.dump(sortie, open("donnees/aerodromes_france.json", "w"), ensure_ascii=False, indent=1)
print(f"{len(sortie)} aérodromes")
