import SwiftUI
import WidgetKit
import WhisperMoneyKit

/// Barra de progreso (`Progress` de upstream): pista `secondary`, relleno `primary` (o el color que
/// se pida) y `warning` al llegar al límite. Pasado el 100 % la barra se llena y lleva un borde, así
/// el exceso se lee también en modo tintado.
struct UsageBar: View {
    let fraction: Double?
    var height: CGFloat = 8
    /// Para metas de ahorro: más lleno es mejor, así que no hay alarma por llenarla.
    var fillIsGood = false
    /// Relleno mientras no se llegue al límite (`chart2` para el uso de tarjetas, como upstream).
    var fill: Color = DS.primary
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let value = max(fraction ?? 0, 0)
        let tone = !fillIsGood && value >= 1 ? DS.warning : fill
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                // En modo tintado (widget) un color opaco se vuelve blanco entero: la pista va por opacidad.
                Capsule().fill(renderingMode == .fullColor ? DS.secondary : tone.opacity(0.2))
                Capsule()
                    .fill(tone)
                    .frame(width: max(geo.size.width * min(value, 1), value > 0 ? height : 0))
                    .widgetAccentable()
                if value > 1 && !fillIsGood {
                    Capsule().strokeBorder(DS.foreground.opacity(0.6), lineWidth: 1.5)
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
        guard let date = WhisperDate.date(iso) else { return iso }
        var style = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_MX"))
        if withYear || !iso.hasPrefix(String(WhisperDate.string(now).prefix(4))) { style = style.year() }
        return date.formatted(style).replacingOccurrences(of: ".", with: "")
    }

    /// Días de hoy a `iso` (0 = hoy, negativo = ya pasó).
    static func daysUntil(_ iso: String, now: Date = .now) -> Int? {
        guard let date = WhisperDate.date(iso) else { return nil }
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: date).day
    }
}
