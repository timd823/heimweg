import ActivityKit
import SwiftUI
import WidgetKit

@main
struct HeimwegBuendel: WidgetBundle {
    var body: some Widget { HeimwegAktivitaet() }
}

/// Sperrbildschirm und Dynamic Island.
struct HeimwegAktivitaet: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: HeimwegAttribute.self) { k in
            SperrbildView(stand: k.state, veraltet: k.isStale)
                .padding(16)
        } dynamicIsland: { k in
            let s = k.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(s.titel).font(.caption.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
                        if s.phase == .angekommen {
                            Text(Zeit.uhr(s.ankunft)).font(.system(.title, design: .rounded, weight: .bold))
                        } else {
                            Countdown(stand: s).font(.system(.title, design: .rounded, weight: .bold))
                        }
                    }
                    .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 4) {
                        if let linie = s.linie {
                            LinienSchild(linie: linie, schrift: .body)
                            if let richtung = s.richtung {
                                Text(richtung).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            }
                        } else {
                            Image(systemName: s.symbol).font(.title2).foregroundStyle(s.farbe)
                        }
                    }
                    .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 12) {
                        if s.geplatzt {
                            Label("Anschluss klappt nicht mehr", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                        } else {
                            Label(s.hinweis, systemImage: s.symbol)
                        }
                        Spacer(minLength: 0)
                        Label(Zeit.uhr(s.ankunft), systemImage: s.zielSymbol).foregroundStyle(.secondary).layoutPriority(1)
                    }
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.top, 6)
                }
            } compactLeading: {
                if let linie = s.linie {
                    LinienSchild(linie: linie, schrift: .caption).frame(maxWidth: 64)
                } else {
                    Image(systemName: s.symbol).foregroundStyle(s.farbe)
                }
            } compactTrailing: {
                if s.phase == .angekommen {
                    Image(systemName: "checkmark").foregroundStyle(.green)
                } else {
                    // Ein laufender Countdown nimmt sonst die ganze Breite ein.
                    Countdown(stand: s)
                        .multilineTextAlignment(.trailing)
                        .frame(width: s.bis.timeIntervalSince(s.von) >= 3600 ? 56 : 44)
                        .foregroundStyle(s.farbe)
                }
            } minimal: {
                Image(systemName: s.symbol).foregroundStyle(s.farbe)
            }
            .keylineTint(s.farbe)
        }
    }
}
