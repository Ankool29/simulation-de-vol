"""Passe la vague suivante de régions de « a_venir » à « a_preparer » dans tools/france.json (le push lance france.yml).

python tools/vague.py hauts-de-france ile-de-france   (sans argument : relance les régions en cours, pour les blocs manquants)
"""
import json
import re
import sys

CHEMIN = "tools/france.json"
cfg = json.load(open(CHEMIN))
if sys.argv[1:]:
    choix = [r for r in cfg["a_venir"] if r["id"] in sys.argv[1:]]
    assert len(choix) == len(sys.argv) - 1, "région inconnue ou déjà préparée"
    cfg["regions"] += choix
    cfg["a_venir"] = [r for r in cfg["a_venir"] if r not in choix]
    cfg["a_preparer"] = [r["id"] for r in choix]
cfg["apercu_version"] += 1
cfg["revision"] += 1
texte = json.dumps(cfg, ensure_ascii=False, indent=2)
texte = re.sub(r"\[\s+((?:\"[^\"]*\",?\s*)+)\]", lambda m: "[" + " ".join(m.group(1).split()) + "]", texte)
open(CHEMIN, "w").write(texte + "\n")
print(f"à préparer : {cfg['a_preparer']} ; reste : {[r['id'] for r in cfg['a_venir']]} ; version_apercu à mettre dans reglages.json une fois publié : {cfg['apercu_version']}")
