"""Finistère en blocs de 10,24 km (grille Lambert 93 alignée), préparés par GitHub Actions.
Aérodromes : fichier fixe donnees/aerodromes_finistere.json (OurAirports), pas ici.

python tools/finistere.py plan [selection]   -> data/finistere.json + data/matrice.json (lots pour les tâches parallèles)
python tools/finistere.py blocs <lot> <nb>   -> data/b_<bx>_<by>.zip pour le lot (même format que preparer_zone.py)
python tools/finistere.py apercu             -> data/apercu.zip à partir des blocs présents dans data/

selection : « tout » ou « bx,by;bx,by;… » (essais).
apercu.zip : index.json (grille, blocs terrestres) + r_<bx>_<by>.bin (relief float32 65x65, ligne 0 au nord) + s_<bx>_<by>.png (sol 256 px)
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
    index = {"version": CFG["version"], "x0": X0, "y0": Y0, "bloc_m": B, "colonnes": CFG["colonnes"], "lignes": CFG["lignes"],
             "blocs": blocs}
    fichier = os.path.join(os.path.dirname(__file__), "selection.txt")
    if selection == "tout" and os.path.exists(fichier) and open(fichier).read().strip():
        selection = open(fichier).read().strip()  # reprise de blocs précis sans déclenchement manuel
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
        print(f"--- bloc {bx},{by}", flush=True)
        try:
            pz.preparer(cfg)
            ix = json.loads(zipfile.ZipFile(f"data/b_{bx}_{by}.zip").read("index.json"))
            if ix["alt_max"] > 450:  # le Finistère culmine à 385 m
                print(f"ALERTE relief bloc {bx},{by} : max {ix['alt_max']:.0f} m", flush=True)
        except Exception:  # un bloc en erreur n'arrête pas le lot
            import traceback
            print(f"ÉCHEC bloc {bx},{by} :\n{traceback.format_exc()}", flush=True)


APERCU_VERSION = 9  # 9 : carte.json (villes, repères) pour la carte de navigation


def carte_nav(blocs_zip):
    """Villes (ADMIN EXPRESS) et repères VFR de tout le département, en coordonnées du jeu (x est, z sud)."""
    import preparer_zone as pz
    gx, gy = X0 + CFG["colonnes"] * B / 2, Y0 - CFG["lignes"] * B / 2
    bbox = (X0, Y0 - CFG["lignes"] * B, X0 + CFG["colonnes"] * B, Y0)
    pop = {}
    for f in pz.wfs("ADMINEXPRESS-COG-CARTO.LATEST:commune", bbox):
        p = f.get("properties") or {}
        if str(p.get("insee_dep")) == CFG["code_insee"]:
            pop[p.get("insee_com")] = (p.get("nom"), int(p.get("population") or 0), f.get("geometry"))
    villes, vus = [], set()
    for f in pz.wfs("ADMINEXPRESS-COG-CARTO.LATEST:chflieu_commune", bbox):
        p = f.get("properties") or {}
        c = p.get("insee_com")
        if c in pop and f.get("geometry"):
            x, y = f["geometry"]["coordinates"][:2]
            villes.append({"n": pop[c][0], "p": pop[c][1], "x": round(x - gx), "z": round(gy - y)})
            vus.add(c)
    for c, (nom, p, g) in pop.items():  # sans chef-lieu : point intérieur de la commune
        if c not in vus and g:
            q = pz.shape(g).representative_point()
            villes.append({"n": nom, "p": p, "x": round(q.x - gx), "z": round(gy - q.y)})
    reperes = []
    for (bx, by), z in blocs_zip.items():
        ox, oz = bx * B + B / 2 - CFG["colonnes"] * B / 2, by * B + B / 2 - CFG["lignes"] * B / 2
        for nom in z.namelist():
            if nom.startswith("reperes/") and nom.endswith(".bin"):
                t = nom[8:-4]
                if t in ("ligne", "pylone"):  # lignes électriques : trop nombreuses pour la carte
                    continue
                v = struct.unpack(f"<{len(z.read(nom)) // 4}f", z.read(nom))
                for k in range(0, len(v), 12):
                    reperes.append({"t": t, "x": round(v[k + 3] + ox), "z": round(v[k + 11] + oz)})
    print(f"carte : {len(villes)} communes, {len(reperes)} repères")
    return {"villes": sorted(villes, key=lambda v: -v["p"]), "reperes": reperes}


def apercu():
    n = CFG["apercu_pts"]
    zips = {}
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
                    zips[(bx, by)] = z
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
        sortie.writestr("carte.json", json.dumps(carte_nav(zips), ensure_ascii=False, separators=(",", ":")))
        grille = json.load(open("data/finistere.json"))  # blocs terrestres (sortie de « plan »)
        sortie.writestr("index.json", json.dumps({"version": max(CFG["version"], APERCU_VERSION), "pts": n, "px": px, "x0": X0, "y0": Y0, "bloc_m": B,
                                                  "colonnes": CFG["colonnes"], "lignes": CFG["lignes"], "blocs": grille["blocs"]}))
    print(f"aperçu : {presents} blocs détaillés, {os.path.getsize('data/apercu.zip') / 1e6:.1f} Mo")


if __name__ == "__main__":
    action = sys.argv[1]
    if action == "plan":
        plan(sys.argv[2] if len(sys.argv) > 2 else "tout")
    elif action == "blocs":
        blocs(int(sys.argv[2]))
    elif action == "apercu":
        apercu()
