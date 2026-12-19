"""Finistère en blocs de 10,24 km (grille Lambert 93 alignée), préparés par GitHub Actions.

python tools/finistere.py plan [selection]   -> data/finistere.json + data/matrice.json (lots pour les tâches parallèles)
python tools/finistere.py blocs <lot> <nb>   -> data/b_<bx>_<by>.zip pour le lot (même format que preparer_zone.py)
python tools/finistere.py apercu             -> data/apercu.zip à partir des blocs présents dans data/

selection : « tout » ou « bx,by;bx,by;… » (essais).
apercu.zip : index.json + r_<bx>_<by>.bin (relief float32 65x65, ligne 0 au nord) + s_<bx>_<by>.png (sol 256 px)
pour chaque bloc de la grille ; blocs sans données = mer à 0 m.
"""
import io
import json
import math
import os
import struct
import sys
import zipfile

from PIL import Image
from pyproj import Transformer
from shapely.geometry import box, shape
from shapely.ops import unary_union

sys.path.insert(0, os.path.dirname(__file__))
import preparer_zone as pz

CFG = json.load(open(os.path.join(os.path.dirname(__file__), "finistere.json")))
B = CFG["bloc_m"]
X0, Y0 = CFG["x0"], CFG["y0"]
VERS_GPS = Transformer.from_crs(2154, 4326, always_xy=True)


def bbox_bloc(bx, by):
    return (X0 + bx * B, Y0 - (by + 1) * B, X0 + (bx + 1) * B, Y0 - by * B)


def gps(x, y):
    lon, lat = VERS_GPS.transform(x, y)
    return {"lat": round(lat, 6), "lon": round(lon, 6)}


def plan(selection):
    tout = (X0, Y0 - CFG["lignes"] * B, X0 + CFG["colonnes"] * B, Y0)
    depts = [f for f in pz.wfs(CFG["couche_departements"], tout) if str((f.get("properties") or {}).get("code_insee")) == CFG["code_insee"]]
    terre = unary_union([shape(f["geometry"]) for f in depts]).buffer(300) if depts else box(*tout)
    print(f"département : {len(depts)} polygone(s)")
    blocs = [[bx, by] for by in range(CFG["lignes"]) for bx in range(CFG["colonnes"]) if terre.intersects(box(*bbox_bloc(bx, by)))]
    # aérodromes et pistes (BD TOPO)
    noms = []
    for f in pz.wfs("BDTOPO_V3:aerodrome", tout):
        p = f.get("properties") or {}
        g = shape(f["geometry"]).representative_point()
        noms.append({"nom": p.get("toponyme") or "Aérodrome", "oaci": p.get("code_icao") or "", "x": g.x, "y": g.y})
    aerodromes = {}
    for f in pz.wfs("BDTOPO_V3:piste_d_aerodrome", tout):
        g = shape(f["geometry"])
        r = g.minimum_rotated_rectangle
        pts = list(r.exterior.coords)[:4]
        c1, c2 = math.dist(pts[0], pts[1]), math.dist(pts[1], pts[2])
        longueur, largeur = max(c1, c2), min(c1, c2)
        if longueur < 400 or not terre.contains(g.centroid):
            continue
        a, b = (pts[0], pts[1]) if c1 > c2 else (pts[1], pts[2])
        ux, uy = (b[0] - a[0]) / longueur, (b[1] - a[1]) / longueur
        cx, cy = g.centroid.x, g.centroid.y
        ea = (cx - ux * longueur / 2, cy - uy * longueur / 2)
        eb = (cx + ux * longueur / 2, cy + uy * longueur / 2)
        proche = min(noms, key=lambda n: math.dist((n["x"], n["y"]), (cx, cy))) if noms else {"nom": "Aérodrome", "oaci": ""}
        cle = proche["nom"]
        aerodromes.setdefault(cle, {"nom": proche["nom"].title() if proche["nom"].isupper() else proche["nom"], "oaci": proche["oaci"], "pistes": []})
        cap_l93 = math.degrees(math.atan2(eb[0] - ea[0], eb[1] - ea[1]))  # cap quadrillage, corrigé dans le jeu
        aerodromes[cle]["pistes"].append({"a": gps(*ea), "b": gps(*eb), "longueur": round(longueur), "largeur": round(largeur, 1),
                                          "revetue": "non" not in str((f.get("properties") or {}).get("nature", "")).lower(), "cap_l93": round(cap_l93, 2)})
    liste = sorted(aerodromes.values(), key=lambda a: -max(p["longueur"] for p in a["pistes"]))
    for a in liste:
        print(f"aérodrome {a['nom']} ({a['oaci']}) : {[(p['longueur'], p['largeur']) for p in a['pistes']]}")
    index = {"version": CFG["version"], "x0": X0, "y0": Y0, "bloc_m": B, "colonnes": CFG["colonnes"], "lignes": CFG["lignes"],
             "blocs": blocs, "aerodromes": liste}
    if selection and selection != "tout":
        voulus = [[int(v) for v in c.split(",")] for c in selection.split(";") if c.strip()]
        blocs_lots = [b for b in blocs if b in voulus]
    else:
        blocs_lots = blocs
    os.makedirs("data", exist_ok=True)
    json.dump(index, open("data/finistere.json", "w"), ensure_ascii=False, indent=1)
    nb = max(1, min(CFG["taches"], len(blocs_lots)))
    lots = [blocs_lots[k::nb] for k in range(nb)]
    json.dump({"lot": list(range(nb))}, open("data/matrice.json", "w"))
    json.dump(lots, open("data/lots.json", "w"))
    print(f"{len(blocs)} blocs terrestres sur {CFG['colonnes'] * CFG['lignes']} ; {len(blocs_lots)} à préparer en {nb} lots")


def blocs(lot):
    lots = json.load(open("data/lots.json"))
    zone = json.load(open(os.path.join(os.path.dirname(__file__), "zone_quimper.json")))
    for bx, by in lots[lot]:
        cfg = dict(zone)
        x0, _, _, y0 = bbox_bloc(bx, by)
        cfg.update({"nom": f"b_{bx}_{by}", "x0": x0, "y0": y0, "version": CFG["version"]})
        print(f"--- bloc {bx},{by}")
        pz.preparer(cfg)


def apercu():
    n = CFG["apercu_pts"]
    px = CFG["apercu_px"]
    with zipfile.ZipFile("data/apercu.zip", "w", zipfile.ZIP_DEFLATED) as sortie:
        presents = 0
        for by in range(CFG["lignes"]):
            for bx in range(CFG["colonnes"]):
                chemin = f"data/b_{bx}_{by}.zip"
                relief = [0.0] * (n * n)
                sol = Image.new("RGB", (px, px), (44, 64, 86))
                if os.path.exists(chemin):
                    presents += 1
                    z = zipfile.ZipFile(chemin)
                    ix = json.loads(z.read("index.json"))
                    nt, ap = ix["tuiles"], ix["alti_pts"]
                    pas = (ap - 1) * nt // (n - 1)  # points du relief détaillé par point d'aperçu
                    tuiles = {(i, j): struct.unpack(f"<{ap * ap}f", z.read(f"tuiles/t_{i}_{j}.bin")) for j in range(nt) for i in range(nt)}
                    for r in range(n):
                        for c in range(n):
                            gc, gr = c * pas, r * pas  # coordonnées dans la grille du bloc
                            i, j = min(gc // (ap - 1), nt - 1), min(gr // (ap - 1), nt - 1)
                            relief[r * n + c] = tuiles[(i, j)][(gr - j * (ap - 1)) * ap + (gc - i * (ap - 1))]
                    t = px // nt
                    for j in range(nt):
                        for i in range(nt):
                            im = Image.open(io.BytesIO(z.read(f"sol/s_{i}_{j}.png"))).convert("RGB").resize((t, t), Image.BOX)
                            sol.paste(im, (i * t, j * t))
                sortie.writestr(f"r_{bx}_{by}.bin", struct.pack(f"<{n * n}f", *relief))
                o = io.BytesIO()
                sol.save(o, "PNG")
                sortie.writestr(f"s_{bx}_{by}.png", o.getvalue())
        sortie.writestr("index.json", json.dumps({"version": CFG["version"], "pts": n, "px": px}))
    print(f"aperçu : {presents} blocs détaillés, {os.path.getsize('data/apercu.zip') / 1e6:.1f} Mo")


if __name__ == "__main__":
    action = sys.argv[1]
    if action == "plan":
        plan(sys.argv[2] if len(sys.argv) > 2 else "tout")
    elif action == "blocs":
        blocs(int(sys.argv[2]))
    elif action == "apercu":
        apercu()
