"""Prépare une zone de décor depuis les services WMS de l'IGN (Géoplateforme).

python tools/preparer_zone.py tools/zone_quimper.json  ->  data/<nom>.zip

Archive : index.json + tuiles/t_<i>_<j>.jpg (orthophoto) et .bin (altitudes float32
little-endian, alti_pts x alti_pts, ligne 0 au nord). i vers l'est, j vers le sud.
Les points d'altitude tombent exactement sur les bords des tuiles (bords partagés).
Lancé par GitHub Actions ; affiche seulement un résumé chiffré.
"""
import json
import os
import struct
import sys
import time
import urllib.parse
import urllib.request
import zipfile

from pyproj import Transformer

WMS = "https://data.geopf.fr/wms-r/wms"
ORTHO = "ORTHOIMAGERY.ORTHOPHOTOS"
ALTI = ["ELEVATION.ELEVATIONGRIDCOVERAGE.HIGHRES", "ELEVATION.ELEVATIONGRIDCOVERAGE"]


def wms(couche, fmt, bbox, w, h):
    params = {
        "SERVICE": "WMS", "VERSION": "1.3.0", "REQUEST": "GetMap", "LAYERS": couche,
        "STYLES": "", "CRS": "EPSG:2154", "BBOX": ",".join(f"{v:.2f}" for v in bbox),
        "WIDTH": w, "HEIGHT": h, "FORMAT": fmt,
    }
    url = WMS + "?" + urllib.parse.urlencode(params)
    for essai in range(4):
        try:
            with urllib.request.urlopen(url, timeout=120) as r:
                donnees, type_ = r.read(), r.headers.get("Content-Type", "")
            if "xml" in type_ or "html" in type_:
                raise RuntimeError(donnees[:300].decode("utf-8", "replace"))
            return donnees
        except Exception as e:  # réessai sur erreur réseau passagère
            if essai == 3:
                raise
            print(f"  réessai {couche} : {e}")
            time.sleep(5)


def decoder_bil(brut, n):
    """float32 ; choisit l'ordre des octets qui donne des altitudes plausibles."""
    meilleur = None
    for ordre in "<>":
        v = list(struct.unpack(f"{ordre}{n}f", brut[: 4 * n]))
        bons = sum(1 for x in v if -100.0 < x < 5000.0)
        if meilleur is None or bons > meilleur[0]:
            meilleur = (bons, v)
    return [x if -100.0 < x < 5000.0 else 0.0 for x in meilleur[1]]  # pas de donnée (mer) -> 0


def main():
    zone = json.load(open(sys.argv[1]))
    n, tuiles, px = zone["alti_pts"], zone["tuiles"], zone["ortho_px"]
    tuile_m = zone["taille_m"] / tuiles
    ecart = tuile_m / (n - 1)
    cx, cy = Transformer.from_crs(4326, 2154, always_xy=True).transform(zone["centre_lon"], zone["centre_lat"])
    x0, y0 = cx - zone["taille_m"] / 2, cy + zone["taille_m"] / 2  # coin nord-ouest

    os.makedirs("data", exist_ok=True)
    sortie = f"data/{zone['nom']}.zip"
    couche_alti = None
    amin, amax = 1e9, -1e9
    with zipfile.ZipFile(sortie, "w", zipfile.ZIP_STORED) as z:
        for j in range(tuiles):
            for i in range(tuiles):
                gx, hy = x0 + i * tuile_m, y0 - j * tuile_m  # coin nord-ouest de la tuile
                z.writestr(f"tuiles/t_{i}_{j}.jpg", wms(ORTHO, "image/jpeg", (gx, hy - tuile_m, gx + tuile_m, hy), px, px))
                # bbox élargie d'un demi-pas : centres des pixels sur les bords de tuile
                bb = (gx - ecart / 2, hy - tuile_m - ecart / 2, gx + tuile_m + ecart / 2, hy + ecart / 2)
                for c in ([couche_alti] if couche_alti else ALTI):
                    try:
                        brut = wms(c, "image/x-bil;bits=32", bb, n, n)
                        couche_alti = c
                        break
                    except Exception as e:
                        print(f"  couche {c} refusée : {e}")
                h = decoder_bil(brut, n * n)
                amin, amax = min(amin, min(h)), max(amax, max(h))
                z.writestr(f"tuiles/t_{i}_{j}.bin", struct.pack(f"<{n * n}f", *h))
                print(f"tuile {i},{j} : altitude {min(h):.0f} à {max(h):.0f} m")
        index = {
            "nom": zone["nom"], "taille_m": zone["taille_m"], "tuiles": tuiles, "tuile_m": tuile_m,
            "alti_pts": n, "ortho_px": px, "origine_l93": [x0, y0], "alt_min": amin, "alt_max": amax,
            "couche_alti": couche_alti,
        }
        z.writestr("index.json", json.dumps(index, indent=1))
    print(f"=== {sortie} : {os.path.getsize(sortie) / 1e6:.1f} Mo, altitude {amin:.0f} à {amax:.0f} m, couche {couche_alti} ===")


if __name__ == "__main__":
    main()
