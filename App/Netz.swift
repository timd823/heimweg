import Foundation

/// Holt Daten und stellt sich dabei vor, wie Transitous es verlangt: Name, Version und Kontakt.
enum Netz {
    enum Fehler: Error { case status(Int) }

    static let kennung: String = {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "1.0"
        let kontakt = info["HeimwegKontakt"] as? String ?? ""
        return "Heimweg/\(version)" + (kontakt.isEmpty ? "" : " (+\(kontakt))")
    }()

    static let quellcode: URL? = (Bundle.main.infoDictionary?["HeimwegKontakt"] as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) }

    private static let sitzung: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 20
        c.httpAdditionalHeaders = ["User-Agent": kennung, "Accept": "application/json"]
        return URLSession(configuration: c)
    }()

    static func holen(_ url: URL) async throws -> Data {
        let (daten, antwort) = try await sitzung.data(from: url)
        let status = (antwort as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw Fehler.status(status) }
        return daten
    }
}
