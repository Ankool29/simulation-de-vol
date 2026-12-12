"""Prépare une zone de décor depuis les services de l'IGN (Géoplateforme : WMS et WFS BD TOPO).

python tools/preparer_zone.py tools/zone_quimper.json  ->  data/<nom>.zip

Repère : u vers l'est depuis le bord ouest, v vers le sud depuis le bord nord (mètres).
Coordonnées du jeu : X = u - T/2, Z = v - T/2, Y = altitude. Tuile (i, j) : i vers l'est, j vers le sud.

Archive :
- index.json
- tuiles/t_i_j.jpg (photo 2 m) et .bin (altitudes float32, alti_pts², ligne 0 au nord)
- hd/h_si_sj.jpg : photo 50 cm par sous-tuile (sous_tuiles par côté de tuile, indices globaux)
- batiments/b_i_j.glb : bâtiments de la tuile, sommets relatifs au centre de la tuile, COLOR_0 = couleur du toit
- arbres/a_i_j_<feuillu|conifere>.bin : tampon MultiMesh (12 floats transformée + 4 couleur), relatif au centre de tuile
- reperes/<type>.bin : tampon MultiMesh (12 floats), coordonnées du jeu
Affiche seulement un résumé chiffré.
"""
import io
import json
import math
import os
import random
import struct
import sys
import time
import urllib.parse
import urllib.request
import zipfile
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor

import mapbox_earcut as earcut
import numpy as np
from PIL import Image
from pyproj import Transformer
from shapely.geometry import Point, shape
from shapely.prepared import prep

WMS = "https://data.geopf.fr/wms-r/wms"
WFS = "https://data.geopf.fr/wfs/ows"
ORTHO = "ORTHOIMAGERY.ORTHOPHOTOS"
ALTI = ["ELEVATION.ELEVATIONGRIDCOVERAGE.HIGHRES", "ELEVATION.ELEVATIONGRIDCOVERAGE"]


def telecharger(url, essais=5):
    for essai in range(essais):
        try:
            with urllib.request.urlopen(url, timeout=180) as r:
                return r.read(), r.headers.get("Content-Type", "")
        except Exception as e:
            if essai == essais - 1:
                raise
            print(f"  réessai ({e})")
            time.sleep(5 * (essai + 1))


def wms(couche, fmt, bbox, w, h):
    params = {
        "SERVICE": "WMS", "VERSION": "1.3.0", "REQUEST": "GetMap", "LAYERS": couche,
        "STYLES": "", "CRS": "EPSG:2154", "BBOX": ",".join(f"{v:.2f}" for v in bbox),
        "WIDTH": w, "HEIGHT": h, "FORMAT": fmt,
    }
    donnees, type_ = telecharger(WMS + "?" + urllib.parse.urlencode(params))
    if "xml" in type_ or "html" in type_:
        raise RuntimeError(donnees[:300].decode("utf-8", "replace"))
    return donnees


def wfs(couche, bbox):
    """Toutes les entités d'une couche dans la bbox (Lambert 93), par pages de 5000."""
    entites, depart = [], 0
    while True:
        params = {
            "SERVICE": "WFS", "VERSION": "2.0.0", "REQUEST": "GetFeature", "TYPENAMES": couche,
            "OUTPUTFORMAT": "application/json", "SRSNAME": "EPSG:2154",
            "BBOX": ",".join(f"{v:.1f}" for v in bbox) + ",urn:ogc:def:crs:EPSG::2154",
            "COUNT": 5000, "STARTINDEX": depart,
        }
        try:
            donnees, _ = telecharger(WFS + "?" + urllib.parse.urlencode(params))
            page = json.loads(donnees).get("features", [])
        except Exception as e:
            print(f"  couche {couche} indisponible : {str(e)[:200]}")
            return entites
        entites += page
        if len(page) < 5000:
            return entites
        depart += 5000


def decoder_bil(brut, n):
    """float32 ; choisit l'ordre des octets qui donne des altitudes plausibles."""
    meilleur = None
    for ordre in "<>":
        v = list(struct.unpack(f"{ordre}{n}f", brut[: 4 * n]))
        bons = sum(1 for x in v if -100.0 < x < 5000.0)
        if meilleur is None or bons > meilleur[0]:
            meilleur = (bons, v)
    return [x if -100.0 < x < 5000.0 else 0.0 for x in meilleur[1]]  # pas de donnée (mer) -> 0


def glb(positions, couleurs, indices):
    """GLB minimal : POSITION float32, COLOR_0 octets normalisés RGBA, indices uint32."""
    pos = np.asarray(positions, np.float32).reshape(-1, 3)
    col = np.asarray(couleurs, np.uint8).reshape(-1, 4)
    idx = np.asarray(indices, np.uint32)
    blocs = [pos.tobytes(), col.tobytes(), idx.tobytes()]
    vues, binaire = [], b""
    for b in blocs:
        vues.append({"buffer": 0, "byteOffset": len(binaire), "byteLength": len(b)})
        binaire += b + b"\0" * (-len(b) % 4)
    doc = {
        "asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0}],
        "meshes": [{"primitives": [{"attributes": {"POSITION": 0, "COLOR_0": 1}, "indices": 2}]}],
        "buffers": [{"byteLength": len(binaire)}], "bufferViews": vues,
        "accessors": [
            {"bufferView": 0, "componentType": 5126, "count": len(pos), "type": "VEC3",
             "min": pos.min(0).tolist(), "max": pos.max(0).tolist()},
            {"bufferView": 1, "componentType": 5121, "normalized": True, "count": len(col), "type": "VEC4"},
            {"bufferView": 2, "componentType": 5125, "count": len(idx), "type": "SCALAR"},
        ],
    }
    j = json.dumps(doc).encode()
    j += b" " * (-len(j) % 4)
    total = 12 + 8 + len(j) + 8 + len(binaire)
    return (struct.pack("<4sII", b"glTF", 2, total) + struct.pack("<I4s", len(j), b"JSON") + j
            + struct.pack("<I4s", len(binaire), b"BIN\0") + binaire)


def transformee(sx, sy, sz, lacet, ox, oy, oz):
    """Ligne de tampon MultiMesh (3x4 par lignes) : échelle, rotation autour de Y, position."""
    c, s = math.cos(lacet), math.sin(lacet)
    return [c * sx, 0.0, s * sz, ox, 0.0, sy, 0.0, oy, -s * sx, 0.0, c * sz, oz]


class Zone:
    def __init__(self, cfg):
        self.cfg = cfg
        self.T = cfg["taille_m"]
        self.nt = cfg["tuiles"]
        self.tm = self.T / self.nt
        self.n = cfg["alti_pts"]
        self.ecart = self.tm / (self.n - 1)
        cx, cy = Transformer.from_crs(4326, 2154, always_xy=True).transform(cfg["centre_lon"], cfg["centre_lat"])
        self.x0, self.y0 = cx - self.T / 2, cy + self.T / 2
        self.bbox = (self.x0, self.y0 - self.T, self.x0 + self.T, self.y0)
        self.alti = {}
        self.photos = {}

    def uv(self, x, y):
        return x - self.x0, self.y0 - y

    def altitude(self, u, v):
        u = min(max(u, 0.0), self.T - 0.01)
        v = min(max(v, 0.0), self.T - 0.01)
        i, j = int(u / self.tm), int(v / self.tm)
        h, n = self.alti[(i, j)], self.n
        fc, fr = (u - i * self.tm) / self.ecart, (v - j * self.tm) / self.ecart
        c, r = min(int(fc), n - 2), min(int(fr), n - 2)
        tc, tr = fc - c, fr - r
        a, b = h[r * n + c], h[r * n + c + 1]
        d, e = h[(r + 1) * n + c], h[(r + 1) * n + c + 1]
        return (a * (1 - tc) + b * tc) * (1 - tr) + (d * (1 - tc) + e * tc) * tr

    def couleur_photo(self, u, v):
        i, j = min(int(u / self.tm), self.nt - 1), min(int(v / self.tm), self.nt - 1)
        img = self.photos[(i, j)]
        k = img.width / self.tm
        px, py = int((u - i * self.tm) * k), int((v - j * self.tm) * k)
        boite = (max(px - 1, 0), max(py - 1, 0), min(px + 2, img.width), min(py + 2, img.height))
        r, g, b = img.crop(boite).resize((1, 1), Image.BOX).getpixel((0, 0))
        return r, g, b

    def tuile(self, u, v):
        return min(max(int(u / self.tm), 0), self.nt - 1), min(max(int(v / self.tm), 0), self.nt - 1)

    def centre_tuile(self, i, j):
        return (i + 0.5) * self.tm, (j + 0.5) * self.tm


def relief_et_photos(zone, z):
    n, px = zone.n, zone.cfg["ortho_px"]
    for j in range(zone.nt):
        for i in range(zone.nt):
            gx, hy = zone.x0 + i * zone.tm, zone.y0 - j * zone.tm
            jpg = wms(ORTHO, "image/jpeg", (gx, hy - zone.tm, gx + zone.tm, hy), px, px)
            z.writestr(f"tuiles/t_{i}_{j}.jpg", jpg)
            zone.photos[(i, j)] = Image.open(io.BytesIO(jpg)).convert("RGB")
            e = zone.ecart  # bbox élargie d'un demi-pas : centres des pixels sur les bords de tuile
            bb = (gx - e / 2, hy - zone.tm - e / 2, gx + zone.tm + e / 2, hy + e / 2)
            brut = None
            for c in ALTI:
                try:
                    brut = wms(c, "image/x-bil;bits=32", bb, n, n)
                    break
                except Exception as ex:
                    print(f"  couche {c} refusée : {ex}")
            h = decoder_bil(brut, n * n)
            zone.alti[(i, j)] = h
            z.writestr(f"tuiles/t_{i}_{j}.bin", struct.pack(f"<{n * n}f", *h))
    toutes = [a for h in zone.alti.values() for a in h]
    print(f"relief : {min(toutes):.0f} à {max(toutes):.0f} m")


def photos_hd(zone, z):
    ns = zone.cfg["sous_tuiles"] * zone.nt
    cote = zone.T / ns
    px = zone.cfg["hd_px"]

    def une(cle):
        si, sj = cle
        gx, hy = zone.x0 + si * cote, zone.y0 - sj * cote
        jpg = wms(ORTHO, "image/jpeg", (gx, hy - cote, gx + cote, hy), px, px)
        sortie = io.BytesIO()
        Image.open(io.BytesIO(jpg)).convert("RGB").save(sortie, "JPEG", quality=zone.cfg["hd_qualite"])
        return cle, sortie.getvalue()

    taille = 0
    with ThreadPoolExecutor(6) as pool:
        for (si, sj), donnees in pool.map(une, [(si, sj) for sj in range(ns) for si in range(ns)]):
            z.writestr(f"hd/h_{si}_{sj}.jpg", donnees)
            taille += len(donnees)
    print(f"photos fines : {ns * ns} sous-tuiles, {taille / 1e6:.1f} Mo")


def anneaux(geom):
    """Liste de polygones, chacun = [extérieur, trous...], coordonnées (x, y) sans point de fermeture."""
    t = geom["type"]
    polys = [geom["coordinates"]] if t == "Polygon" else geom["coordinates"] if t == "MultiPolygon" else []
    return [[[(p[0], p[1]) for p in a[:-1]] for a in poly] for poly in polys]


def batiments(zone, z):
    entites = wfs("BDTOPO_V3:batiment", zone.bbox)
    par_tuile = defaultdict(lambda: ([], [], []))
    natures, sans_hauteur = Counter(), 0
    for f in entites:
        p = f.get("properties") or {}
        natures[p.get("nature")] += 1
        h = p.get("hauteur") or 0
        if not h or h <= 0:
            sans_hauteur += 1
            etages = p.get("nombre_d_etages") or 0
            h = etages * 3.0 + 2.0 if etages else zone.cfg["hauteur_defaut"]
        for poly in anneaux(f["geometry"] or {"type": ""}):
            ext = poly[0]
            if len(ext) < 3:
                continue
            uvs = [[zone.uv(x, y) for x, y in a] for a in poly]
            cu = sum(u for u, _ in uvs[0]) / len(uvs[0])
            cv = sum(v for _, v in uvs[0]) / len(uvs[0])
            if not (0 <= cu < zone.T and 0 <= cv < zone.T):
                continue
            i, j = zone.tuile(cu, cv)
            ou, ov = zone.centre_tuile(i, j)
            base = min(zone.altitude(u, v) for u, v in uvs[0]) - 1.0
            haut = base + 1.0 + h
            r, g, b = zone.couleur_photo(cu, cv)
            pos, col, idx = par_tuile[(i, j)]
            depart = len(pos) // 3
            plat, fins = [], []
            for a in uvs:
                k0 = len(pos) // 3
                m = len(a)
                for u, v in a:
                    pos += [u - ou, base, v - ov]
                    pos += [u - ou, haut, v - ov]
                    col += [r, g, b, 255, r, g, b, 255]
                    plat += [u, v]
                for k in range(m):
                    a0, a1 = k0 + 2 * k, k0 + 2 * ((k + 1) % m)
                    idx += [a0, a1, a1 + 1, a0, a1 + 1, a0 + 1]
                fins.append(len(plat) // 2)
            toit = earcut.triangulate_float64(np.array(plat, np.float64).reshape(-1, 2), np.array(fins, np.uint32))
            idx += [depart + 2 * int(t) + 1 for t in toit]
    total = 0
    for (i, j), (pos, col, idx) in par_tuile.items():
        z.writestr(f"batiments/b_{i}_{j}.glb", glb(pos, col, idx))
        total += len(pos) // 3
    print(f"bâtiments : {len(entites)} ({sans_hauteur} sans hauteur), {total} sommets ; natures {natures.most_common(8)}")
    return len(entites)


def arbres(zone, z):
    entites = wfs("BDTOPO_V3:zone_de_vegetation", zone.bbox)
    natures = Counter((f.get("properties") or {}).get("nature") for f in entites)
    print(f"végétation : {len(entites)} zones ; natures {natures.most_common(12)}")
    rnd = random.Random(1)
    densite = zone.cfg["arbres_m2"]
    par_tuile = defaultdict(lambda: {"feuillu": [], "conifere": []})
    for f in entites:
        nature = ((f.get("properties") or {}).get("nature") or "").lower()
        if not any(m in nature for m in ("forêt", "foret", "bois", "haie", "peupleraie")):
            continue
        part_conif = 1.0 if "conif" in nature else 0.5 if "mixte" in nature else 0.0
        try:
            g = shape(f["geometry"])
        except Exception:
            continue
        x0, y0, x1, y1 = g.bounds
        nombre = int(g.area / densite)
        if nombre == 0:
            continue
        gp = prep(g)
        essais = 0
        while nombre > 0 and essais < nombre * 6 + 20:
            essais += 1
            x, y = rnd.uniform(x0, x1), rnd.uniform(y0, y1)
            if not gp.contains(Point(x, y)):
                continue
            nombre -= 1
            u, v = zone.uv(x, y)
            if not (0 <= u < zone.T and 0 <= v < zone.T):
                continue
            i, j = zone.tuile(u, v)
            ou, ov = zone.centre_tuile(i, j)
            conif = rnd.random() < part_conif
            h = rnd.uniform(15, 25) if conif else rnd.uniform(10, 20)
            l = h * (0.45 if conif else 0.7)
            sol = zone.altitude(u, v) - 0.5
            if conif:
                c = (rnd.uniform(0.13, 0.18), rnd.uniform(0.22, 0.30), rnd.uniform(0.12, 0.17))
            else:
                c = (rnd.uniform(0.18, 0.30), rnd.uniform(0.28, 0.40), rnd.uniform(0.12, 0.20))
            par_tuile[(i, j)]["conifere" if conif else "feuillu"].append(
                transformee(l, h, l, rnd.uniform(0, 6.283), u - ou, sol, v - ov) + [*c, 1.0])
    total, plafond = 0, zone.cfg["arbres_max_tuile"]
    for (i, j), types in par_tuile.items():
        for t, liste in types.items():
            if len(liste) > plafond:
                liste = rnd.sample(liste, plafond)
            if liste:
                z.writestr(f"arbres/a_{i}_{j}_{t}.bin", np.asarray(liste, np.float32).tobytes())
                total += len(liste)
    print(f"arbres : {total}")
    return total


def reperes(zone, z):
    sorties = defaultdict(list)
    T2 = zone.T / 2

    def poser(t, u, v, largeur, hauteur):
        if 0 <= u < zone.T and 0 <= v < zone.T:
            sorties[t].append(transformee(largeur, hauteur, largeur, 0.0, u - T2, zone.altitude(u, v) - 0.5, v - T2))

    def centre(f):
        try:
            g = shape(f["geometry"])
            p = g.representative_point() if g.geom_type != "Point" else g
            return p.x, p.y, g
        except Exception:
            return None

    types = {"clocher": "clocher", "antenne": "antenne", "chemin": "cheminee", "olienne": "eolienne", "phare": "phare"}
    hauteurs = {"clocher": 35, "antenne": 40, "cheminee": 30, "eolienne": 85, "phare": 25}
    natures = Counter()
    for f in wfs("BDTOPO_V3:construction_ponctuelle", zone.bbox):
        p = f.get("properties") or {}
        nature = (p.get("nature") or "")
        natures[nature] += 1
        t = next((v for k, v in types.items() if k in nature.lower()), None)
        c = centre(f)
        if not t or not c:
            continue
        h = p.get("hauteur") or hauteurs[t]
        u, v = zone.uv(c[0], c[1])
        largeur = {"clocher": 0.25, "antenne": 0.04, "cheminee": 0.1, "eolienne": 1.4, "phare": 0.2}[t] * h
        poser(t, u, v, max(largeur, 1.0), h * (1.4 if t == "eolienne" else 1.0))
    print(f"constructions ponctuelles : natures {natures.most_common(12)}")

    natures = Counter()
    for f in wfs("BDTOPO_V3:reservoir", zone.bbox):
        p = f.get("properties") or {}
        nature = (p.get("nature") or "")
        natures[nature] += 1
        c = centre(f)
        if nature.strip().lower() not in ("château d'eau", "chateau d'eau") or not c:  # pas les réservoirs au sol
            continue
        diametre = max(2 * math.sqrt(c[2].area / math.pi), 8.0) if c[2].area > 0 else 12.0
        u, v = zone.uv(c[0], c[1])
        poser("chateau_eau", u, v, diametre, p.get("hauteur") or 30)
    print(f"réservoirs : natures {natures.most_common(6)}")

    for f in wfs("BDTOPO_V3:pylone", zone.bbox):
        c = centre(f)
        if c:
            h = (f.get("properties") or {}).get("hauteur") or 30
            u, v = zone.uv(c[0], c[1])
            poser("pylone", u, v, h * 0.15, h)

    for f in wfs("BDTOPO_V3:ligne_electrique", zone.bbox):
        g = f.get("geometry") or {}
        lignes = [g["coordinates"]] if g.get("type") == "LineString" else g.get("coordinates", []) if g.get("type") == "MultiLineString" else []
        for ligne in lignes:
            pts = [zone.uv(p[0], p[1]) for p in ligne]
            for (u0, v0), (u1, v1) in zip(pts, pts[1:]):
                if not (0 <= u0 < zone.T and 0 <= v0 < zone.T and 0 <= u1 < zone.T and 0 <= v1 < zone.T):
                    continue
                y0, y1 = zone.altitude(u0, v0) + 22, zone.altitude(u1, v1) + 22
                dx, dy, dz = u1 - u0, y1 - y0, v1 - v0
                lh = math.hypot(dx, dz)
                if lh < 1:
                    continue
                hx, hz, w = dx / lh, dz / lh, 0.4
                ox, oy, oz = (u0 + u1) / 2 - T2, (y0 + y1) / 2, (v0 + v1) / 2 - T2
                sorties["ligne"].append([hz * w, 0.0, dx, ox, 0.0, w, dy, oy, -hx * w, 0.0, dz, oz])

    comptes = {}
    for t, liste in sorties.items():
        z.writestr(f"reperes/{t}.bin", np.asarray(liste, np.float32).tobytes())
        comptes[t] = len(liste)
    print(f"repères : {comptes}")
    return comptes


def main():
    cfg = json.load(open(sys.argv[1]))
    zone = Zone(cfg)
    os.makedirs("data", exist_ok=True)
    sortie = f"data/{cfg['nom']}.zip"
    with zipfile.ZipFile(sortie, "w", zipfile.ZIP_DEFLATED) as z:
        relief_et_photos(zone, z)
        nb_bat = batiments(zone, z)
        nb_arbres = arbres(zone, z)
        comptes = reperes(zone, z)
        photos_hd(zone, z)
        toutes = [a for h in zone.alti.values() for a in h]
        index = {
            "version": cfg["version"], "nom": cfg["nom"], "taille_m": zone.T, "tuiles": zone.nt, "tuile_m": zone.tm,
            "alti_pts": zone.n, "ortho_px": cfg["ortho_px"], "sous_tuiles": cfg["sous_tuiles"], "hd_px": cfg["hd_px"],
            "origine_l93": [zone.x0, zone.y0], "alt_min": min(toutes), "alt_max": max(toutes),
            "batiments": nb_bat, "arbres": nb_arbres, "reperes": comptes,
        }
        z.writestr("index.json", json.dumps(index, indent=1))
    print(f"=== {sortie} : {os.path.getsize(sortie) / 1e6:.1f} Mo, {nb_bat} bâtiments, {nb_arbres} arbres, repères {comptes} ===")


if __name__ == "__main__":
    main()
