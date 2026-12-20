import SwiftUI

// Superficies del design system de Whisper Money (skill `whisper-design-system`): fondo liso,
// tarjetas con borde de 1 pt y sin sombra, material ni degradado. El vidrio (Liquid Glass) queda
// para la capa del sistema —barra lateral y toolbar—, no para el contenido.

enum CardSize {
    /// Tarjeta en una página (24 pt).
    case regular
    /// Tarjeta chica en una cuadrícula o dentro de una hoja (16 pt).
    case small

    var padding: CGFloat {
        switch self {
        case .regular: 24
        case .small: 16
        }
    }
}

extension View {
    /// Tarjeta de contenido: fondo `card`, borde `border`, esquinas de 12 pt.
    func card(_ size: CardSize = .regular) -> some View {
        self
            .padding(size.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DS.card, in: .rect(cornerRadius: DS.cardRadius))
            .overlay(RoundedRectangle(cornerRadius: DS.cardRadius).strokeBorder(DS.border, lineWidth: 1))
    }

    /// Base del área de contenido (app y showcase): IBM Plex Sans, fondo `background` y acento
    /// neutro para botones, casillas y selección.
    func contentStyle() -> some View {
        font(.plex(.body))
            .background(DS.background)
            .tint(DS.controlTint)
    }

    /// Fondo de página liso, sin tintes por sección.
    func pageBackground() -> some View {
        background(DS.background.ignoresSafeArea())
    }
}

/// Título de bloque dentro de una tarjeta.
struct CardTitle: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.plex(size: 15).weight(.semibold))
            if let subtitle {
                Text(subtitle).font(.plex(.callout)).foregroundStyle(DS.mutedForeground)
            }
        }
    }
}

/// Mosaico de cifra (`StatTile`): etiqueta tenue arriba, cifra semibold con dígitos tabulares.
struct Figure: View {
    enum Size {
        /// Fila de cifras dentro de una tarjeta.
        case small
        /// Cuadrícula de mosaicos.
        case medium
        /// Cifra protagonista de una tarjeta.
        case large

        var points: CGFloat {
            switch self {
            case .small: 16
            case .medium: 18
            case .large: 24
            }
        }
    }

    let label: String
    let value: String
    var tint: Color = DS.foreground
    var size: Size = .medium

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.plex(.callout)).foregroundStyle(DS.mutedForeground)
            Text(value)
                .font(.plex(size: size.points).weight(.semibold).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}

/// Insignia (`Badge`): "2 excedidos", "+$1,200 vs. mes anterior".
struct Pill: View {
    enum Tone {
        /// Informativa: "estimado", "en curso", días que faltan.
        case secondary
        /// Tendencia desfavorable: tenue, nunca roja.
        case muted
        case success, warning, destructive
    }

    let text: String
    var symbol: String?
    var tone: Tone = .secondary

    var body: some View {
        Label {
            Text(text)
        } icon: {
            if let symbol { Image(systemName: symbol) }
        }
        .font(.plex(.callout).weight(.medium).monospacedDigit())
        .lineLimit(1)
        .fixedSize()
        .foregroundStyle(ink)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(fill, in: .rect(cornerRadius: DS.radiusSM))
        .overlay(RoundedRectangle(cornerRadius: DS.radiusSM).strokeBorder(stroke, lineWidth: 1))
    }

    private var ink: Color {
        switch tone {
        case .secondary: DS.foreground
        case .muted: DS.mutedForeground
        case .success: DS.success
        case .warning: DS.warning
        case .destructive: .white
        }
    }

    private var fill: Color {
        switch tone {
        case .secondary, .muted: DS.secondary
        case .success: DS.success.opacity(0.1)
        case .warning: DS.warning.opacity(0.1)
        case .destructive: DS.destructiveFill
        }
    }

    private var stroke: Color {
        switch tone {
        case .secondary, .muted, .destructive: .clear
        case .success: DS.success.opacity(0.2)
        case .warning: DS.warning.opacity(0.2)
        }
    }
}

/// Icono de una fila o tarjeta: símbolo tenue sobre un mosaico `muted`.
struct IconTile: View {
    let symbol: String
    var size: CGFloat = 32

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .medium))
            .foregroundStyle(DS.mutedForeground)
            .frame(width: size, height: size)
            .background(DS.muted, in: .rect(cornerRadius: DS.radiusMD))
    }
}
