"""France en blocs de 10,24 km (grille Lambert 93 alignée sur celle de la Bretagne ; by négatif au nord), une release par région.
Préparé par .github/workflows/france.yml ; réglages dans tools/france.json (régions dans l'ordre : un bloc à cheval appartient à la première).

python tools/france.py plan            -> data/plan.json (grille, blocs [bx, by, région]), data/lots.json, data/matrice.json
python tools/france.py blocs <lot>     -> data/<release>/b_<bx>_<by>.zip (format de preparer_zone.py)
python tools/france.py pieces <région> -> data/pieces_<région>.zip : aperçu de chaque bloc de la région (r_*.bin, s_*.png) + carte.json (Lambert 93)
python tools/france.py apercu          -> data/france/france.zip (index national, fond.png, villes.json) + data/france/a_<tx>_<ty>.zip

Tuile d'aperçu a_<tx>_<ty>.zip (tuile_blocs² blocs) : index.json, r_<bx>_<by>.bin (relief float32 65x65, ligne 0 au nord),
s_<bx>_<by>.png (sol 128 px) des blocs terrestres, carte.json {villes [{n, p, x, y}], reperes [{t, x, y}], axes [{t, p [x, y, ...]}]} en Lambert 93.
"""
import io
import json
import os
import struct
import subprocess
import sys
import zipfile

import numpy as np
from PIL import Image
from shapely.geometry import box, shape
from shapely.ops import unary_union

sys.path.insert(0, os.path.dirname(__file__))
import preparer_zone as pz

CFG = json.load(open(os.path.join(os.path.dirname(__file__), "france.json")))
B = CFG["bloc_m"]
X0, Y0 = CFG["x0"], CFG["y0"]
TB = CFG["tuile_blocs"]
APERCU_VERSION = CFG["apercu_version"]
REGIONS = CFG["regions"]
MER = (44, 64, 86)


def bbox_bloc(bx, by):
    return (X0 + bx * B, Y0 - (by + 1) * B, X0 + (bx + 1) * B, Y0 - by * B)


def region(rid):
    return next(r for r in REGIONS if r["id"] == rid)


def plan():
    """Blocs terrestres de chaque région ; une région déjà publiée garde son plan (data/plan_<id>.json téléchargé de sa release)."""
    tout = (X0, Y0 - CFG["by_max"] * B, X0 + CFG["bx_max"] * B, Y0 - CFG["by_min"] * B)
    depts = None
    pris, blocs = set(), []
    for ri, r in enumerate(REGIONS):
        fichier = f"data/plan_{r['id']}.json"
        if r["id"] not in CFG["a_preparer"] and os.path.exists(fichier):
            liste = [tuple(b[:2]) for b in json.load(open(fichier))["blocs"]]
        else:
            if depts is None:
                depts = pz.wfs(CFG["couche_departements"], tout)
                print(f"départements : {len(depts)}")
            geoms = [shape(f["geometry"]) for f in depts if str((f.get("properties") or {}).get("code_insee")) in r["insee"]]
            terre = unary_union(geoms).buffer(300)
            x0, y0, x1, y1 = terre.bounds
            liste = [(bx, by) for by in range(int((Y0 - y1) // B), int((Y0 - y0) // B) + 1)
                     for bx in range(int((x0 - X0) // B), int((x1 - X0) // B) + 1) if terre.intersects(box(*bbox_bloc(bx, by)))]
        liste = [b for b in liste if b not in pris]
        pris.update(liste)
        blocs += [[bx, by, ri] for bx, by in liste]
        json.dump({"blocs": [list(b) for b in liste]}, open(f"data/plan_{r['id']}.json", "w"))
        print(f"{r['nom']} : {len(liste)} blocs")
    grille = {k: CFG[k] for k in ("x0", "y0", "bloc_m", "bx_max", "by_min", "by_max", "tuile_blocs")}
    json.dump({**grille, "regions": [{"id": r["id"], "nom": r["nom"], "release": r["release"]} for r in REGIONS], "blocs": blocs},
              open("data/plan.json", "w"))
    a_faire = []
    for bx, by, ri in blocs:
        r = REGIONS[ri]
        existants = f"data/existants_{r['id']}.txt"
        deja = set(open(existants).read().split()) if os.path.exists(existants) else set()
        if r["id"] in CFG["a_preparer"] and f"b_{bx}_{by}.zip" not in deja:
            a_faire.append([bx, by, r["release"]])
    nb = max(1, min(CFG["taches"], len(a_faire)))
    json.dump([a_faire[k::nb] for k in range(nb)], open("data/lots.json", "w"))
    json.dump({"lot": list(range(nb))}, open("data/matrice.json", "w"))
    pieces = [r["id"] for r in REGIONS if r["id"] in CFG["a_preparer"] or not os.path.exists(f"data/pieces_ok_{r['id']}")]
    json.dump({"region": pieces or ["aucune"]}, open("data/matrice_pieces.json", "w"))
    print(f"{len(blocs)} blocs ; {len(a_faire)} à préparer en {nb} lots ; aperçu à refaire : {pieces}")


def blocs(lot):
    zone = json.load(open(os.path.join(os.path.dirname(__file__), "zone_quimper.json")))
    for bx, by, release in json.load(open("data/lots.json"))[lot]:
        cfg = dict(zone)
        x0, _, _, y0 = bbox_bloc(bx, by)
        cfg.update({"nom": f"b_{bx}_{by}", "x0": x0, "y0": y0, "version": CFG["version"]})
        print(f"--- bloc {bx},{by}", flush=True)
        try:
            pz.preparer(cfg)
            os.makedirs(f"data/{release}", exist_ok=True)
            os.replace(f"data/b_{bx}_{by}.zip", f"data/{release}/b_{bx}_{by}.zip")
        except Exception:  # un bloc en erreur n'arrête pas le lot
            import traceback
            print(f"ÉCHEC bloc {bx},{by} :\n{traceback.format_exc()}", flush=True)


def piece_bloc(z, n, px):
    """Relief n x n et sol px x px d'un bloc détaillé."""
    ix = json.loads(z.read("index.json"))
    nt, ap = ix["tuiles"], ix["alti_pts"]
    pas = (ap - 1) * nt // (n - 1)
    tuiles = {(i, j): struct.unpack(f"<{ap * ap}f", z.read(f"tuiles/t_{i}_{j}.bin")) for j in range(nt) for i in range(nt)}
    relief = []
    for r in range(n):
        for c in range(n):
            gc, gr = c * pas, r * pas
            i, j = min(gc // (ap - 1), nt - 1), min(gr // (ap - 1), nt - 1)
            relief.append(tuiles[(i, j)][(gr - j * (ap - 1)) * ap + (gc - i * (ap - 1))])
    sol = Image.new("RGB", (px, px), MER)
    t = px // nt
    for j in range(nt):
        for i in range(nt):
            sol.paste(Image.open(io.BytesIO(z.read(f"sol/s_{i}_{j}.png"))).convert("RGB").resize((t, t), Image.BOX), (i * t, j * t))
    return relief, sol


def telecharger_public(release, nom, chemin):
    """Lien public de la release : ne compte pas dans la limite horaire de l'API GitHub (1 000 appels par dépôt)."""
    url = f"https://github.com/{os.environ.get('GITHUB_REPOSITORY', 'Ankool29/simulation-de-vol')}/releases/download/{release}/{nom}"
    subprocess.run(["curl", "-sSfL", "--retry", "6", "--retry-delay", "10", "--retry-all-errors", "-o", chemin, url])


def pieces(rid):
    """Télécharge les blocs de la région un par un (gh) et garde leur aperçu ; villes de la région (ADMIN EXPRESS)."""
    r = region(rid)
    plan_r = json.load(open(f"data/plan_{rid}.json"))["blocs"]
    n, px = CFG["apercu_pts"], CFG["apercu_px"]
    carte = {"villes": [], "reperes": [], "axes": []}
    os.makedirs("data/tmp", exist_ok=True)
    with zipfile.ZipFile(f"data/pieces_{rid}.zip", "w", zipfile.ZIP_DEFLATED) as sortie:
        presents, absents = 0, []
        for bx, by in plan_r:
            nom = f"b_{bx}_{by}.zip"
            chemin = f"data/tmp/{nom}"
            telecharger_public(r["release"], nom, chemin)
            if not os.path.exists(chemin):
                absents.append(f"{bx},{by}")
                continue
            presents += 1
            z = zipfile.ZipFile(chemin)
            relief, sol = piece_bloc(z, n, px)
            sortie.writestr(f"r_{bx}_{by}.bin", struct.pack(f"<{n * n}f", *relief))
            o = io.BytesIO()
            sol.save(o, "PNG")
            sortie.writestr(f"s_{bx}_{by}.png", o.getvalue())
            cx, cy = X0 + bx * B + B / 2, Y0 - by * B - B / 2  # centre du bloc ; repère du bloc : x est, z sud
            if "reseau.json" in z.namelist():  # carnet de route : routes d'importance 1-2 et voies ferrées, un point tous les ~150 m
                res = json.loads(z.read("reseau.json"))
                traces = [("route", ro["p"]) for ro in res.get("routes", []) if ro.get("i", 3) <= 2] + [("rail", ra) for ra in res.get("rails", [])]
                for t, p in traces:
                    pts = list(range(0, len(p) - 2, 30)) + [len(p) - 3]
                    carte["axes"].append({"t": t, "p": [round(v) for k in pts for v in (cx + p[k], cy - p[k + 2])]})
            for nf in z.namelist():
                if nf.startswith("reperes/") and nf.endswith(".bin"):
                    t = nf[8:-4]
                    if t in ("ligne", "pylone"):  # lignes électriques : trop nombreuses pour la carte
                        continue
                    v = struct.unpack(f"<{len(z.read(nf)) // 4}f", z.read(nf))
                    for k in range(0, len(v), 12):
                        carte["reperes"].append({"t": t, "x": round(cx + v[k + 3]), "y": round(cy - v[k + 11])})
            z.close()
            os.remove(chemin)
        xs = [X0 + b[0] * B for b in plan_r]
        ys = [Y0 - b[1] * B for b in plan_r]
        bbox = (min(xs), min(ys) - B, max(xs) + B, max(ys))
        communes = pz.wfs("ADMINEXPRESS-COG-CARTO.LATEST:commune", bbox)
        insee = set(r["insee"])
        for f in communes:  # champs selon la version d'ADMIN EXPRESS
            p = f.get("properties") or {}
            dep = p.get("insee_dep") or p.get("code_insee_du_departement") or str(p.get("code_insee") or p.get("insee_com") or "")[:2]
            if str(dep) in insee and f.get("geometry"):
                q = shape(f["geometry"]).representative_point()
                carte["villes"].append({"n": p.get("nom") or p.get("nom_officiel") or "?", "p": int(p.get("population") or 0), "x": round(q.x), "y": round(q.y)})
        sortie.writestr("carte.json", json.dumps(carte, ensure_ascii=False, separators=(",", ":")))
    if absents:
        sys.exit(f"ÉCHEC : {len(absents)} blocs absents de {r['release']} : {' '.join(absents[:30])}")
    print(f"{r['nom']} : {presents}/{len(plan_r)} blocs, {len(carte['villes'])} communes, {len(carte['reperes'])} repères, {len(carte['axes'])} axes")


PISTE = (205, 205, 198)


def pistes_l93():
    """Pistes revêtues de donnees/aerodromes_france.json en Lambert 93 : [(xa, ya, xb, yb)]."""
    from pyproj import Transformer
    vers = Transformer.from_crs("EPSG:4326", "EPSG:2154", always_xy=True)
    sortie = []
    for ad in json.load(open(os.path.join(os.path.dirname(__file__), "..", "donnees", "aerodromes_france.json"))):
        for p in ad["pistes"]:
            if p.get("revetue", True):
                xa, ya = vers.transform(p["a"][1], p["a"][0])
                xb, yb = vers.transform(p["b"][1], p["b"][0])
                sortie.append((xa, ya, xb, yb))
    return sortie


def dessiner_pistes(img, x0, y0, m_px, pistes):
    """Pistes en gris clair (au moins 1 px) sur une image dont le coin nord-ouest est (x0, y0) en Lambert 93."""
    from PIL import ImageDraw
    d = ImageDraw.Draw(img)
    for xa, ya, xb, yb in pistes:
        d.line([((xa - x0) / m_px, (y0 - ya) / m_px), ((xb - x0) / m_px, (y0 - yb) / m_px)], fill=PISTE, width=1)


def apercu():
    """Tuiles d'aperçu et index national à partir des pièces de chaque région (data/pieces_<id>.zip)."""
    plan_f = json.load(open("data/plan.json"))
    n, px, fp = CFG["apercu_pts"], CFG["apercu_px"], CFG["fond_px"]
    pieces, carte = {}, {"villes": [], "reperes": [], "axes": []}
    for r in REGIONS:
        chemin = f"data/pieces_{r['id']}.zip"
        if not os.path.exists(chemin):
            telecharger_public(r["release"], "pieces.zip", chemin)
        if not os.path.exists(chemin):
            sys.exit(f"ÉCHEC : pièces absentes, rien n'est publié : {r['nom']}")
        z = zipfile.ZipFile(chemin)
        for nom in z.namelist():
            if nom.startswith("r_"):
                bx, by = (int(v) for v in nom[2:-4].split("_"))
                pieces[(bx, by)] = z
        c = json.loads(z.read("carte.json"))
        for k in carte:
            carte[k] += c[k]
    tuile = lambda x, y: (int((x - X0) // (B * TB)), int((Y0 - y) // (B * TB)))
    par_tuile = {}
    for k in ("villes", "reperes"):
        for e in carte[k]:
            par_tuile.setdefault(tuile(e["x"], e["y"]), {"villes": [], "reperes": [], "axes": []})[k].append(e)
    for e in carte["axes"]:
        par_tuile.setdefault(tuile(e["p"][0], e["p"][1]), {"villes": [], "reperes": [], "axes": []})["axes"].append(e)
    tuiles = sorted({(bx // TB, by // TB) for bx, by in pieces})
    os.makedirs("data/france", exist_ok=True)
    W, H = CFG["bx_max"], CFG["by_max"] - CFG["by_min"]
    pistes = pistes_l93()
    fond = Image.new("RGB", (W * fp, H * fp), MER)  # hors tuiles : mer (comme la mer plate du jeu)
    relief_max = np.zeros((H * 4, W * 4), "<i2")  # altitude maximale par carré de 2,56 km : altitudes de sécurité du plan de vol
    pas = (n - 1) // 4
    for (bx, by), z in pieces.items():
        h = np.frombuffer(z.read(f"r_{bx}_{by}.bin"), "<f4").reshape(n, n)
        for j in range(4):
            for i in range(4):
                relief_max[(by - CFG["by_min"]) * 4 + j, bx * 4 + i] = int(np.ceil(h[j * pas:(j + 1) * pas + 1, i * pas:(i + 1) * pas + 1].max()))
    for tx, ty in tuiles:
        with zipfile.ZipFile(f"data/france/a_{tx}_{ty}.zip", "w", zipfile.ZIP_DEFLATED) as sortie:
            for by in range(ty * TB, ty * TB + TB):
                for bx in range(tx * TB, tx * TB + TB):
                    if (bx, by) not in pieces:
                        continue
                    z = pieces[(bx, by)]
                    sortie.writestr(f"r_{bx}_{by}.bin", z.read(f"r_{bx}_{by}.bin"))
                    sol = Image.open(io.BytesIO(z.read(f"s_{bx}_{by}.png"))).convert("RGB")
                    fond.paste(sol.resize((fp, fp), Image.BOX), (bx * fp, (by - CFG["by_min"]) * fp))
                    dessiner_pistes(sol, X0 + bx * B, Y0 - by * B, B / px, pistes)  # vues de loin avant le bloc détaillé
                    o = io.BytesIO()
                    sol.save(o, "PNG")
                    sortie.writestr(f"s_{bx}_{by}.png", o.getvalue())
            c = par_tuile.get((tx, ty), {"villes": [], "reperes": [], "axes": []})
            sortie.writestr("carte.json", json.dumps(c, ensure_ascii=False, separators=(",", ":")))
            sortie.writestr("index.json", json.dumps({"version": APERCU_VERSION, "tuile": [tx, ty]}))
    dessiner_pistes(fond, X0, Y0 - CFG["by_min"] * B, B / fp, pistes)
    villes = sorted([v for v in carte["villes"] if v["p"] >= CFG["villes_france_min"]], key=lambda v: -v["p"])
    with zipfile.ZipFile("data/france/france.zip", "w", zipfile.ZIP_DEFLATED) as sortie:
        o = io.BytesIO()
        fond.save(o, "PNG")
        sortie.writestr("fond.png", o.getvalue())
        sortie.writestr("relief_max.bin", relief_max.tobytes())
        sortie.writestr("villes.json", json.dumps(villes, ensure_ascii=False, separators=(",", ":")))
        sortie.writestr("index.json", json.dumps({**plan_f, "version": APERCU_VERSION, "pts": n, "px": px, "fond_px": fp,
                                                  "tuiles": [list(t) for t in tuiles]}, separators=(",", ":")))
    print(f"relief maximal : {relief_max.max()} m")
    print(f"aperçu : {len(pieces)} blocs, {len(tuiles)} tuiles, {len(villes)} villes, france.zip {os.path.getsize('data/france/france.zip') / 1e6:.1f} Mo")


def essai():
    """Blocs de contrôle (tools/essai.json : [[bx, by], ...]) sans rien publier : bilan du relief et planche des sols (data/essai.png)."""
    zone = json.load(open(os.path.join(os.path.dirname(__file__), "zone_quimper.json")))
    liste = json.load(open(os.path.join(os.path.dirname(__file__), "essai.json")))
    planche = Image.new("RGB", (512 * len(liste), 512))
    for k, (bx, by) in enumerate(liste):
        x0, _, _, y0 = bbox_bloc(bx, by)
        pz.preparer({**zone, "nom": f"b_{bx}_{by}", "x0": x0, "y0": y0, "version": CFG["version"]})
        z = zipfile.ZipFile(f"data/b_{bx}_{by}.zip")
        relief, sol = piece_bloc(z, CFG["apercu_pts"], 512)
        planche.paste(sol, (512 * k, 0))
        nuls = sum(1 for h in relief if h == 0.0)
        print(f"ESSAI {bx},{by} : {min(relief):.0f} à {max(relief):.0f} m, {100 * nuls // len(relief)} % sans relief", flush=True)
    planche.save("data/essai.png")


if __name__ == "__main__":
    action = sys.argv[1]
    if action == "plan":
        plan()
    elif action == "blocs":
        blocs(int(sys.argv[2]))
    elif action == "pieces":
        pieces(sys.argv[2])
    elif action == "apercu":
        apercu()
    elif action == "essai":
        essai()
