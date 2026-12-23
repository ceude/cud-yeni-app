"""Builds Bagsmith/Localizable.xcstrings from ui.py and steps.py: python3 tools/strings/build.py
Also writes out/strings-<lang>.json for the Linux preview tool."""
import json, os, re, sys
here = os.path.dirname(os.path.abspath(__file__)); root = os.path.normpath(os.path.join(here, "../.."))
sys.path.insert(0, here); sys.dont_write_bytecode = True
from ui import UI
from steps import STEPS, L
from tips import TIPS
import re as _re
ORDER = ("en", "de", "fr", "es", "tr", "ja", "ko")
table = {k: dict(zip(ORDER, v)) for k, v in UI.items()}
for k, v in STEPS.items():
    for i, part in enumerate("tb"):
        table[f"step.{k}.{part}"] = {lang: v[n][i] for n, lang in enumerate(ORDER)}
for keys, v in TIPS.items():
    for k in keys:
        assert k in STEPS, k
        table[f"tip.{k}"] = dict(zip(ORDER, v))
def marks(s): return sorted(re.findall(r"%(?:\d\$)?@", s))
bad = []
for k, t in table.items():
    for lang, s in t.items():
        if marks(s) != marks(t["en"]): bad.append(f"{k} [{lang}]: {marks(s)} != {marks(t['en'])}")
        if not s.strip(): bad.append(f"{k} [{lang}] empty")
        if "—" in s: bad.append(f"{k} [{lang}]: dash")
if bad: sys.exit("\n".join(bad))
cat = {"sourceLanguage": "en", "version": "1.0", "strings": {k: {"extractionState": "manual", "localizations": {l: {"stringUnit": {"state": "translated", "value": s}} for l, s in sorted(t.items())}} for k, t in sorted(table.items())}}
with open(os.path.join(root, "Bagsmith/Localizable.xcstrings"), "w") as f: json.dump(cat, f, ensure_ascii=False, indent=2, separators=(",", " : ")); f.write("\n")
CAMERA = ("Take a photo of your fabric to see it on the bag.", "Fotografiere deinen Stoff, um ihn auf der Tasche zu sehen.", "Photographiez votre tissu pour le voir sur le sac.", "Haz una foto de tu tela para verla en el bolso.", "Kumaşını çantanın üzerinde görmek için fotoğrafını çek.", "布を撮影して、バッグに合わせて表示します。", "원단을 촬영해 가방에 입혀 볼 수 있습니다.")
info = {"sourceLanguage": "en", "version": "1.0", "strings": {"NSCameraUsageDescription": {"extractionState": "manual", "localizations": {l: {"stringUnit": {"state": "translated", "value": s}} for l, s in sorted(zip(ORDER, CAMERA))}}}}
with open(os.path.join(root, "Bagsmith/InfoPlist.xcstrings"), "w") as f: json.dump(info, f, ensure_ascii=False, indent=2, separators=(",", " : ")); f.write("\n")
os.makedirs(os.path.join(root, "out"), exist_ok=True)
for l in ORDER: json.dump({k: t[l] for k, t in table.items()}, open(os.path.join(root, f"out/strings-{l}.json"), "w"), ensure_ascii=False)
print(len(table), "keys x", len(ORDER), "languages")
