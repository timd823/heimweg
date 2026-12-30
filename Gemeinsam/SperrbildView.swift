import SwiftUI

/// Die Karte auf dem Sperrbildschirm. Die App zeigt unterwegs dieselbe.
struct SperrbildView: View {
    let stand: Fahrtstand
    var veraltet = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(stand.titel)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    if stand.phase == .angekommen {
                        Text(Zeit.uhr(stand.ankunft)).font(.system(size: 40, weight: .bold, design: .rounded))
                    } else {
                        Countdown(stand: stand).font(.system(size: 40, weight: .bold, design: .rounded))
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 4) {
                    if let linie = stand.linie {
                        HStack(spacing: 5) {
                            LinienSchild(linie: linie, schrift: .body)
                            if stand.phase == .fahren, let danach = stand.danach {
                                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                                LinienSchild(linie: danach, schrift: .body)
                            }
                        }
                        if let richtung = stand.richtung {
                            Text(richtung).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        if stand.phase != .fahren, stand.verspaetung > 0 {
                            Text("+\(stand.verspaetung) Min").font(.caption.weight(.semibold)).foregroundStyle(.red)
                        }
                    } else {
                        Image(systemName: stand.symbol).font(.title2).foregroundStyle(stand.farbe)
                    }
                }
            }
            if stand.phase != .angekommen {
                ProgressView(timerInterval: min(stand.von, stand.bis)...stand.bis, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                    .tint(stand.farbe)
            }
            HStack(spacing: 12) {
                if stand.geplatzt {
                    Label("Anschluss klappt nicht mehr", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                } else {
                    Label(stand.hinweis, systemImage: stand.symbol)
                }
                Spacer(minLength: 0)
                Label(Zeit.uhr(stand.ankunft), systemImage: veraltet ? "clock.badge.questionmark" : stand.zielSymbol)
                    .foregroundStyle(.secondary)
                    .layoutPriority(1)
                    .accessibilityLabel("Ankunft um \(Zeit.uhr(stand.ankunft))")
            }
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
        }
    }
}
