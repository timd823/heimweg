#!/usr/bin/env python3
"""Vergibt Versionsnummern und schreibt die Quelle für AltStore und SideStore.

  version.py nummer                      nächste Nummer, leer ohne Änderung an der App. Schreibt neues.md.
  version.py quelle <Info.plist> <ipa>   schreibt apps.json mit allen Versionen, die neueste zuerst.
"""
import hashlib
import json
import os
import plistlib
import re
import subprocess
import sys
from datetime import datetime, timezone

# Nur was hier liegt, landet in der App. Änderungen an Tests oder Werkzeugen sind keine neue Version.
APP = ["App", "Aktivitaet", "Gemeinsam", "Kern", "project.yml"]
TRENNER = "<!-- Installieren -->"
REPO = os.environ.get("GITHUB_REPOSITORY", "timd823/heimweg")
QUELLE = f"https://github.com/{REPO}/releases/latest/download/apps.json"


def ruf(*befehl):
    return subprocess.run(befehl, check=True, capture_output=True, text=True).stdout


def zahlen(name):
    m = re.fullmatch(r"v?(\d+)\.(\d+)\.(\d+)", name.strip())
    return tuple(map(int, m.groups())) if m else None


def nummer():
    marken = [t for t in ruf("git", "tag", "--merged", "HEAD").split() if zahlen(t)]
    letzte = max(marken, key=zahlen, default=None)
    bereich = [f"{letzte}..HEAD"] if letzte else ["HEAD"]
    roh = ruf("git", "log", "--no-merges", "--format=%s%x1f%b%x1e", *bereich, "--", *APP)
    commits = [c.strip("\n").split("\x1f") for c in roh.split("\x1e") if c.strip("\n")]
    if not commits:
        return ""
    gross, mittel, klein = zahlen(letzte) if letzte else (1, 0, 0)
    neu = any("[neu]" in titel for titel, _ in commits)
    version = f"{gross}.{mittel + 1}.0" if neu else f"{gross}.{mittel}.{klein + 1}"
    with open("neues.md", "w", encoding="utf-8") as f:
        f.write("\n\n".join(abschnitt(t, b) for t, b in commits))
        f.write(f"\n\n{TRENNER}\n---\nUnsignierte IPA für AltStore, SideStore oder Sideloadly. Quelle für automatische Updates: `{QUELLE}`\n")
    return version


def abschnitt(titel, text):
    titel = re.sub(r"\s*\[(neu|bilder)\]", "", titel).strip()
    absaetze = [a for a in re.split(r"\n\s*\n", text.strip()) if a and not re.match(r"[A-Z][A-Za-z-]+: ", a)]
    # Zeilenumbrüche im Commit sind nur für das Terminal, Aufzählungen bleiben.
    return "\n\n".join([f"### {titel}"] + [re.sub(r"\n(?!- )", " ", a) for a in absaetze])


def klartext(text):
    text = text.split(TRENNER)[0].replace("\r", "")
    return re.sub(r"^#+ ", "", text, flags=re.M).strip()


def quelle(plist, ipa):
    with open(plist, "rb") as f:
        info = plistlib.load(f)
    with open(ipa, "rb") as f:
        inhalt = f.read()
    with open("neues.md", encoding="utf-8") as f:
        neues = f.read()
    version, ab = info["CFBundleShortVersionString"], info["MinimumOSVersion"]

    def eintrag(v, datum, text, adresse, groesse, pruefsumme):
        e = {"version": v, "date": datum, "localizedDescription": klartext(text), "downloadURL": adresse, "size": groesse, "minOSVersion": ab}
        return e | ({"sha256": pruefsumme} if pruefsumme else {})

    versionen = [eintrag(version, datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"), neues,
                         f"https://github.com/{REPO}/releases/download/v{version}/Heimweg.ipa", len(inhalt), hashlib.sha256(inhalt).hexdigest())]
    for r in json.loads(ruf("gh", "api", f"repos/{REPO}/releases?per_page=100")):
        datei = next((a for a in r["assets"] if a["name"] == "Heimweg.ipa"), None)
        if datei and zahlen(r["tag_name"]) and not r["draft"] and r["tag_name"] != f"v{version}":
            versionen.append(eintrag(r["tag_name"].lstrip("v"), r["published_at"], r["body"] or "", datei["browser_download_url"],
                                     datei["size"], (datei.get("digest") or "").removeprefix("sha256:")))
    # AltStore hält die erste passende Version für die neueste.
    versionen.sort(key=lambda v: zahlen(v["version"]), reverse=True)
    symbol = f"https://raw.githubusercontent.com/{REPO}/main/App/Assets.xcassets/AppIcon.appiconset/icon.png"
    daten = {
        "name": "Heimweg", "subtitle": "Wann du losmusst", "iconURL": symbol, "website": f"https://github.com/{REPO}", "tintColor": "#007AFF",
        "apps": [{
            "name": "Heimweg", "bundleIdentifier": info["CFBundleIdentifier"], "developerName": REPO.split("/")[0],
            "subtitle": "Wann du losmusst", "iconURL": symbol, "tintColor": "#007AFF", "category": "utilities",
            "localizedDescription": "Sagt dir, wann du losmusst, um nach Hause zu kommen oder von zu Hause zum Bahnhof. Mit Bus und Bahn, Fahrrad, E-Scooter oder zu Fuß.",
            "versions": versionen,
            # Fehlt hier eine Berechtigung, lehnt AltStore die App ab.
            "appPermissions": {"entitlements": [], "privacy": {k: t for k, t in info.items() if k.endswith("UsageDescription")}},
        }],
        "news": [],
    }
    with open("apps.json", "w", encoding="utf-8") as f:
        json.dump(daten, f, ensure_ascii=False, indent=2)
    print("Quelle:", ", ".join(v["version"] for v in versionen))


if __name__ == "__main__":
    if sys.argv[1:] == ["nummer"]:
        print(nummer())
    elif len(sys.argv) == 4 and sys.argv[1] == "quelle":
        quelle(*sys.argv[2:])
    else:
        sys.exit(__doc__)
