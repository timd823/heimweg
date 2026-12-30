#!/bin/bash
# Startet die App im Simulator und macht Bilder: jede Szene mit erfundenen Daten und eine mit echten.
set -eo pipefail
xcodebuild -project Heimweg.xcodeproj -scheme Heimweg -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath bau ARCHS=arm64 CODE_SIGNING_ALLOWED=NO HEIMWEG_KONTAKT="$HEIMWEG_KONTAKT" build 2>&1 | tee bilder.log | grep -E 'error:|BUILD'
geraet=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
alle = [(r, d) for r, l in json.load(sys.stdin)["devices"].items() if "iOS" in r for d in l if d["name"].startswith("iPhone")]
print(sorted(alle, key=lambda x: ([int(n) for n in x[0].split("iOS-")[1].split("-")], x[1]["name"].endswith("Pro"), x[1]["name"]))[-1][1]["udid"])')
app=de.heimweg.app
xcrun simctl boot "$geraet"
xcrun simctl bootstatus "$geraet" -b > /dev/null
# Die Beispiele sollen abends spielen: eine Zeitzone nehmen, in der es gerade 23 Uhr ist.
versatz=$(( (23 - 10#$(date -u +%H) + 36) % 24 - 12 ))
export SIMCTL_CHILD_TZ="Etc/GMT$([ $versatz -ge 0 ] && echo -$versatz || echo +$(( -versatz )))"
xcrun simctl status_bar "$geraet" override --time "23:$(date +%M)" --batteryState charged --batteryLevel 100 || true
xcrun simctl install "$geraet" bau/Build/Products/Debug-iphonesimulator/Heimweg.app
xcrun simctl privacy "$geraet" grant location "$app"
xcrun simctl location "$geraet" set 52.5219,13.4132
mkdir -p bilder
bild() { xcrun simctl io "$geraet" screenshot "bilder/$1.png" < /dev/null; sips -Z 1300 "bilder/$1.png" > /dev/null; }
while read -r name szene licht mehr; do
  xcrun simctl ui "$geraet" appearance "$licht" < /dev/null
  xcrun simctl launch --terminate-running-process "$geraet" "$app" -demo "$szene" $mehr < /dev/null
  sleep 7
  bild "$name"
  # Ist der Mac langsam, ist das Bild noch fast leer und deshalb klein.
  for _ in 1 2 3 4 5; do
    [ "$(stat -f %z "bilder/$name.png")" -ge 90000 ] && break
    sleep 5
    bild "$name"
  done
done <<ENDE
willkommen willkommen light
suche suche light
start start light
gross gross light
eilig-dunkel eilig dark
verbindung verbindung light
unterwegs-dunkel unterwegs dark
einstellungen einstellungen light
rad rad light
rad-dunkel rad dark
schranke schranke light
radunterwegs-dunkel radunterwegs dark
daheim daheim light
daheimkarte daheimkarte light
bahnhof bahnhof light
scooterzug scooterzug light
scooterzug-dunkel scooterzug dark -gross YES
ohneglas rad light -ohneglas YES
ziel ziel light
insel insel light
ENDE
# Den Home-Bildschirm zeigen, dann steht der Countdown in der Dynamic Island.
xcrun simctl launch "$geraet" com.apple.Preferences && sleep 3 && bild insel || true
# Zweimal mit echten Daten: nachts mit Bus und Bahn durch Berlin, mit dem Rad über den Bahnübergang in München-Daglfing.
xcrun simctl terminate "$geraet" "$app" || true
xcrun simctl ui "$geraet" appearance light
# Zuhause als Startwert mitgeben, <...> steht für Rohdaten.
heim() { printf '{"name":"Zuhause","adresse":"%s","ort":{"lat":%s,"lon":%s}}' "$1" "$2" "$3" | xxd -p | tr -d '\n'; }
export SIMCTL_CHILD_TZ=Europe/Berlin
xcrun simctl status_bar "$geraet" override --time "$(TZ=Europe/Berlin date +%H:%M)" || true
xcrun simctl launch "$geraet" "$app" -modus bahn -zuhause "<$(heim 'Boxhagener Platz, Berlin' 52.5106 13.4601)>"
sleep 20
bild echt
xcrun simctl location "$geraet" set 48.1543,11.6490
sleep 2
xcrun simctl launch --terminate-running-process "$geraet" "$app" -modus rad -gross YES -zuhause "<$(heim 'Burgauerstr. 20, München' 48.1402 11.6550)>"
sleep 25
bild echt-rad
# Zeigt, ob die Bahnübergänge von OpenStreetMap ankommen.
curl -sS -m 40 -A "Heimweg/1.0 (+$HEIMWEG_KONTAKT)" --data-urlencode 'data=[out:json][timeout:15];node["railway"~"^(level_crossing|crossing)$"](48.13,11.64,48.16,11.66);out 500;' \
  -w '\n%{http_code}\n' https://overpass-api.de/api/interpreter > bilder/uebergaenge.txt 2>&1 || true
xcrun simctl shutdown "$geraet"
