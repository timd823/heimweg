import Foundation
import UserNotifications

@MainActor
enum Mitteilungen {
    private static var geplant: [Meldung] = []

    static func erlauben() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Ersetzt alle geplanten Mitteilungen. Verschiebt sich die Bahn, verschiebt sich auch die Mitteilung.
    static func planen(_ neu: [Meldung]) {
        guard neu != geplant else { return }
        geplant = neu
        let zentrale = UNUserNotificationCenter.current()
        zentrale.removeAllPendingNotificationRequests()
        for m in neu {
            let rest = m.zeit.timeIntervalSinceNow
            guard rest > 0 else { continue }
            zentrale.add(anfrage(m, UNTimeIntervalNotificationTrigger(timeInterval: max(1, rest), repeats: false)))
        }
    }

    static func sofort(_ m: Meldung) { UNUserNotificationCenter.current().add(anfrage(m, nil)) }

    private static func anfrage(_ m: Meldung, _ wann: UNNotificationTrigger?) -> UNNotificationRequest {
        let inhalt = UNMutableNotificationContent()
        inhalt.title = m.titel
        inhalt.body = m.text
        inhalt.sound = .default
        return UNNotificationRequest(identifier: m.id, content: inhalt, trigger: wann)
    }
}
