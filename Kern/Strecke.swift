import Foundation

struct Punkt: Codable, Hashable, Sendable {
    var lat: Double
    var lon: Double

    /// Luftlinie in Metern.
    func meter(bis p: Punkt) -> Double {
        let r = 6_371_000.0, g = Double.pi / 180
        let a = sin((p.lat - lat) * g / 2), b = sin((p.lon - lon) * g / 2)
        let h = a * a + cos(lat * g) * cos(p.lat * g) * b * b
        return 2 * r * asin(min(1, h.squareRoot()))
    }
}

enum Strecke {
    /// "280 m" oder "4,2 km"
    static func laenge(_ meter: Double) -> String {
        meter >= 950 ? String(format: "%.1f km", locale: Locale(identifier: "de_DE"), meter / 1000) : "\(Int((meter / 10).rounded()) * 10) m"
    }

    /// Der nächste Punkt auf einer Linie: Abstand, Meter bis dahin und die Länge der ganzen Linie.
    static func naechster(_ p: Punkt, auf linie: [Punkt]) -> (abstand: Double, meter: Double, laenge: Double)? {
        guard linie.count > 1 else { return nil }
        let q = linie.map { flach($0, um: p) }
        var bester = (abstand: Double.infinity, meter: 0.0), laenge = 0.0
        for (a, b) in zip(q, q.dropFirst()) {
            let dx = b.x - a.x, dy = b.y - a.y, l = (dx * dx + dy * dy).squareRoot()
            let t = l > 0 ? min(1, max(0, -(a.x * dx + a.y * dy) / (l * l))) : 0
            let x = a.x + t * dx, y = a.y + t * dy, d = (x * x + y * y).squareRoot()
            if d < bester.abstand { bester = (d, laenge + t * l) }
            laenge += l
        }
        return (bester.abstand, bester.meter, laenge)
    }

    /// Kreuzen sich zwei Linien in der Nähe eines Punktes?
    static func kreuzen(_ a: [Punkt], _ b: [Punkt], nahe p: Punkt, umkreis: Double) -> Bool {
        let u = a.map { flach($0, um: p) }, v = b.map { flach($0, um: p) }
        func seite(_ s: (x: Double, y: Double), _ e: (x: Double, y: Double), _ q: (x: Double, y: Double)) -> Double {
            (e.x - s.x) * (q.y - s.y) - (e.y - s.y) * (q.x - s.x)
        }
        for (a1, a2) in zip(u, u.dropFirst()) {
            // Weit entfernte Stücke gar nicht erst rechnen.
            guard min(a1.x, a2.x) <= umkreis, max(a1.x, a2.x) >= -umkreis, min(a1.y, a2.y) <= umkreis, max(a1.y, a2.y) >= -umkreis else { continue }
            for (b1, b2) in zip(v, v.dropFirst()) {
                let c = seite(b1, b2, a1), d = seite(b1, b2, a2)
                guard c * d <= 0, seite(a1, a2, b1) * seite(a1, a2, b2) <= 0, c != d else { continue }
                let t = c / (c - d), x = a1.x + t * (a2.x - a1.x), y = a1.y + t * (a2.y - a1.y)
                if x * x + y * y <= umkreis * umkreis { return true }
            }
        }
        return false
    }

    /// Meter nach Osten und Norden. Auf ein paar Kilometer ist die Erde flach genug.
    private static func flach(_ q: Punkt, um p: Punkt) -> (x: Double, y: Double) {
        ((q.lon - p.lon) * 111_320 * cos(p.lat * .pi / 180), (q.lat - p.lat) * 111_320)
    }

    /// Entpackt eine Linie im Google-Format. Kaputte Daten ergeben eine leere oder kürzere Linie, nie einen Absturz.
    static func entpacken(_ text: String, stellen: Int) -> [Punkt] {
        let teiler = pow(10, Double(stellen))
        var punkte: [Punkt] = [], lat: Int64 = 0, lon: Int64 = 0
        var rest = text.utf8.makeIterator()
        func zahl() -> Int64? {
            var wert: Int64 = 0, schub: Int64 = 0
            while let b = rest.next() {
                guard b >= 63, schub < 60 else { return nil }
                let c = Int64(b) - 63
                wert |= (c & 0x1f) << schub
                if c < 0x20 { return wert & 1 == 1 ? ~(wert >> 1) : wert >> 1 }
                schub += 5
            }
            return nil
        }
        while let a = zahl(), let b = zahl() {
            lat &+= a
            lon &+= b
            let p = Punkt(lat: Double(lat) / teiler, lon: Double(lon) / teiler)
            guard abs(p.lat) <= 90, abs(p.lon) <= 180 else { break }
            punkte.append(p)
        }
        return punkte
    }
}
