# Heimweg

iOS-App, die dir sagt, wann du losmusst, um nach Hause zu kommen oder von zu Hause zum Bahnhof. Mit Bus und Bahn, Fahrrad, E-Scooter oder zu Fuß.

- **Losgehen in 8 Min:** Fußweg und ein paar Minuten Reserve sind schon eingerechnet.
- **Fahrmodi:** Bus und Bahn, Fahrrad (25 km/h), E-Scooter (20 km/h) oder zu Fuß. Das Tempo lässt sich ändern. Mit Rad und Scooter sucht die App auch den Weg zum Bahnhof plus Bahn. Das Rad bleibt dort stehen.
- **E-Scooter im Zug:** Mit dem Scooter zum Bahnhof, zusammengeklappt mitnehmen und nach dem Aussteigen weiterfahren. Gesucht werden dafür nur Züge und S-Bahnen, weil er in U-Bahn, Tram und Bus vielerorts verboten ist. Auch bei manchen S-Bahnen gelten eigene Regeln, im Zweifel beim Betreiber nachsehen. Lässt sich in den Einstellungen abschalten.
- **Bahnübergänge:** Liegt eine Schranke auf dem Weg, plant die App die Losfahrzeit so, dass sie voraussichtlich offen ist, plus eine Minute Reserve.
- **Andere Ziele:** Oben auf „Nach Hause“ tippen und einen Bahnhof oder eine Adresse wählen. Wer schon zu Hause ist, sieht die Bahnhöfe in der Nähe direkt.
- **Letzte bis 4 Uhr:** die letzte Verbindung der Nacht, bei der man nicht stundenlang am Bahnhof wartet.
- **Regen:** ob es in den nächsten zwei Stunden regnet und ob du auf einem der Fußwege nass wirst.
- **Heimweg starten:** Countdown auf dem Sperrbildschirm und in der Dynamic Island, dazu Mitteilungen zum Losgehen und kurz vor dem Aussteigen.

## Auf das iPhone

1. Unter **Releases** die neueste `Heimweg.ipa` laden.
2. Die IPA ist nicht signiert. AltStore, SideStore oder Sideloadly signieren sie mit deiner Apple-ID.
3. Fragt das Programm nach **App Extensions**, dann **behalten** wählen. Ohne sie fehlt der Countdown auf dem Sperrbildschirm.
4. Beim ersten Start Zuhause festlegen und den Standort erlauben, „Beim Verwenden der App“ reicht.

Die App braucht iOS 17 oder neuer. Das Glas-Design gibt es ab iOS 26, davor sieht sie wie iOS 17 aus. Mit einer kostenlosen Apple-ID läuft die Signatur nach 7 Tagen ab und muss erneuert werden.

## Wie genau die Schranken sind

Wann eine Schranke wirklich schließt, veröffentlicht niemand. Die App schätzt es: Sie nimmt die Züge aus dem Fahrplan samt Echtzeit und rechnet aus, wann sie am Übergang vorbeikommen. Je nach Bauart gilt die Schranke eine bis drei Minuten vor dem Zug als zu, dazu kommen vorn und hinten 30 bis 60 Sekunden Luft.

- **Güterzüge, Sonderzüge und Rangierfahrten fehlen**, sie stehen in keinem Fahrplan.
- Geplant wird bis zum ersten Einsteigen. Schranken auf dem letzten Stück nach der Bahn zählen nicht mit.
- Ohne Zugzeiten plant die App drei Minuten zum Warten ein.
- Am Übergang gilt immer das rote Licht, nie die App.

## Daten

| Was | Woher |
|---|---|
| Verbindungen und Echtzeit | [Transitous](https://transitous.org/), Quellen: <https://transitous.org/sources/> |
| Züge an Bahnübergängen | Transitous |
| Wege und Bahnübergänge | © [OpenStreetMap](https://www.openstreetmap.org/copyright)-Mitwirkende, Übergänge über die [Overpass API](https://overpass-api.de/) |
| Regenradar | Deutscher Wetterdienst über [Bright Sky](https://brightsky.dev/), nur für Deutschland und die Grenzgebiete |
| Karte und Adresssuche | Apple Karten |

Transitous wird von Freiwilligen betrieben und erlaubt nur nicht kommerzielle Apps mit offenem Quellcode. Deshalb muss dieses Repo **öffentlich** bleiben, und die App fragt höchstens einmal pro Minute nach. Jede Anfrage nennt die Adresse dieses Repos als Kontakt, so wie es der Dienst verlangt. Wie vollständig Echtzeit, Gleise und Störungen sind, hängt vom Verkehrsbetrieb ab.

## Aufbau

- `Kern/`: die Logik ohne Oberfläche. Läuft auch unter Linux, Tests mit `swift test`.
- `App/`: die App in SwiftUI.
- `Aktivitaet/`: Sperrbildschirm und Dynamic Island.
- `Gemeinsam/`: was App und Sperrbildschirm beide brauchen.
- `werkzeug/icon.svg`: Vorlage für das App-Symbol.
- `.github/workflows/ipa.yml`: testet, baut die IPA und legt sie als Release ab. Steht `[bilder]` in der Commit-Nachricht, entstehen auch Bilder aus dem Simulator auf dem Zweig `bau-ausgabe`.

## Lizenz

MIT, siehe [LICENSE](LICENSE).
