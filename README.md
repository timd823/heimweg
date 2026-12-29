# Heimweg

iOS-App, die dir sagt, wann du losmusst, um nach Hause zu kommen. Mit Fußweg, Verspätung, letzter Verbindung der Nacht und Regenradar.

- **Losgehen in 8 Min:** Fußweg und ein paar Minuten Reserve sind schon eingerechnet.
- **Letzte bis 4 Uhr:** die letzte Verbindung der Nacht, bei der man nicht stundenlang am Bahnhof wartet.
- **Regen:** ob es in den nächsten zwei Stunden regnet und ob du auf einem der Fußwege nass wirst.
- **Heimweg starten:** Countdown auf dem Sperrbildschirm und in der Dynamic Island, dazu Mitteilungen zum Losgehen und kurz vor dem Aussteigen.

## Auf das iPhone

1. Unter **Releases** die neueste `Heimweg.ipa` laden.
2. Die IPA ist nicht signiert. AltStore, SideStore oder Sideloadly signieren sie mit deiner Apple-ID.
3. Fragt das Programm nach **App Extensions**, dann **behalten** wählen. Ohne sie fehlt der Countdown auf dem Sperrbildschirm.
4. Beim ersten Start Zuhause festlegen und den Standort erlauben, „Beim Verwenden der App“ reicht.

Die App braucht iOS 17 oder neuer. Das Glas-Design gibt es ab iOS 26, davor sieht sie wie iOS 17 aus. Mit einer kostenlosen Apple-ID läuft die Signatur nach 7 Tagen ab und muss erneuert werden.

## Daten

| Was | Woher |
|---|---|
| Verbindungen und Echtzeit | [Transitous](https://transitous.org/), Quellen: <https://transitous.org/sources/> |
| Fußwege | © [OpenStreetMap](https://www.openstreetmap.org/copyright)-Mitwirkende |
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
