import SwiftUI
import WidgetKit
import WisprKit

/// Barra de uso contra un límite (tarjetas, metas). Mismos tonos que los anillos de presupuesto.
/// Pasado el 100 % la barra se llena y lleva un borde, así el exceso se lee también en modo tintado.
struct UsageBar: View {
    let fraction: Double?
    var height: CGFloat = 8
    /// Para metas de ahorro: más lleno es mejor, así que no hay alarma por llenarla.
    var fillIsGood = false

    var body: some View {
        let value = max(fraction ?? 0, 0)
        let tone = fillIsGood ? Color.green : BudgetTone.color(for: fraction)
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(tone.opacity(0.2))
                Capsule()
                    .fill(tone.gradient)
                    .frame(width: max(geo.size.width * min(value, 1), value > 0 ? height : 0))
                    .widgetAccentable()
                if value > 1 && !fillIsGood {
                    Capsule().strokeBorder(.primary.opacity(0.6), lineWidth: 1.5)
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

enum ShortDay {
    /// "25 ene"; con año si no es el año en curso o si se pide. Devuelve el texto crudo si no es fecha.
    static func text(_ iso: String, withYear: Bool = false, now: Date = .now) -> String {
        guard let date = WisprDate.date(iso) else { return iso }
        var style = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_MX"))
        if withYear || !iso.hasPrefix(String(WisprDate.string(now).prefix(4))) { style = style.year() }
        return date.formatted(style).replacingOccurrences(of: ".", with: "")
    }

    /// Días de hoy a `iso` (0 = hoy, negativo = ya pasó).
    static func daysUntil(_ iso: String, now: Date = .now) -> Int? {
        guard let date = WisprDate.date(iso) else { return nil }
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: date).day
    }
}
