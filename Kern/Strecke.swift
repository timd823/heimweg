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
