import AppKit
import CoreText
import SwiftUI

// Design system de Whisper Money (skill `whisper-design-system`; upstream docs/design-system.md y
// resources/css/app.css @ b09d6e4). Los valores son el oklch de upstream convertido a sRGB con
// script. Este es el único archivo con colores literales: las vistas usan `DS.*`.

enum DS {
    // MARK: Superficies y texto
    static let background = Color(light: 0xffffff, dark: 0x1c1c1c)
    static let foreground = Color(light: 0x0a0a0a, dark: 0xfafafa)
    static let card = background
    static let primary = Color(light: 0x171717, dark: 0xfafafa)
    /// Tinte de controles de macOS (botón por omisión, casillas, selección). macOS pone texto blanco
    /// sobre el tinte, así que en oscuro no puede ser `primary` (casi blanco): usa `ring` (#525252).
    static let controlTint = Color(light: 0x171717, dark: 0x525252)
    static let secondary = Color(light: 0xf5f5f5, dark: 0x262626)
    static let muted = secondary
    static let mutedForeground = Color(light: 0x737373, dark: 0xa1a1a1)
    static let border = Color(light: 0xe5e5e5, dark: 0x343434)

    // MARK: Significado (texto, iconos, insignias; nunca series de gráficas)
    /// Dinero a favor del usuario: ingresos, tendencias favorables, presupuesto en orden.
    static let success = Color(light: 0x007136, dark: 0x5bcc80)
    /// Algo que el usuario debería atender: presupuesto ≥ 80 %, tarjeta excedida, pago vencido.
    static let warning = Color(light: 0xbb4d00, dark: 0xffb900)
    /// Solo errores y acciones destructivas. Nunca gastos ni deudas.
    static let destructive = Color(light: 0xe7000b, dark: 0xff6467)
    /// Relleno de la insignia o el botón destructivo: en oscuro al 60 % (`dark:bg-destructive/60`).
    static let destructiveFill = Color(light: 0xe7000b, dark: 0xff6467, darkAlpha: 0.6)

    // MARK: Gráficas (tema `colorful`, el predeterminado de upstream)
    static let chart: [Color] = [
        Color(light: 0x155dfc, dark: 0x51a2ff), // blue
        Color(light: 0x00bc7d, dark: 0x00d492), // emerald
        Color(light: 0xfe9a00, dark: 0xffb900), // amber
        Color(light: 0xff2056, dark: 0xff637e), // rose
        Color(light: 0x8e51ff, dark: 0xa684ff), // violet
        Color(light: 0x00b8db, dark: 0x00d3f2), // cyan
        Color(light: 0xff6900, dark: 0xff8904), // orange
        Color(light: 0x00bba7, dark: 0x00d5be), // teal
        Color(light: 0xfb64b6, dark: 0xfda5d5), // pink
        Color(light: 0x7c86ff, dark: 0xa3b3ff), // indigo
    ]
    static func chart(_ index: Int) -> Color { chart[index % chart.count] }

    static let chartIncome = Color(light: 0x00bc7d, dark: 0x00d492)
    static let chartExpense = Color(light: 0xfb2c36, dark: 0xff6467)
    static let chartAccountLine = Color(light: 0x27272a, dark: 0xfafafa)
    /// Progreso de presupuesto (anillos y barras de lo gastado).
    static let spent = Color(light: 0x155dfc, dark: 0x51a2ff)

    // MARK: Forma
    /// `rounded-xl` de las tarjetas.
    static let cardRadius: CGFloat = 12
    static let radiusMD: CGFloat = 8
    static let radiusSM: CGFloat = 6
}

// MARK: - Colores de etiqueta y categoría (datos del usuario, paleta de Tailwind)

enum LabelPalette {
    /// Tono 500 de cada nombre de color que manda el servidor.
    private static let table: [String: UInt32] = [
        "amber": 0xfe9a00,
        "blue": 0x2b7fff,
        "cyan": 0x00b8db,
        "emerald": 0x00bc7d,
        "fuchsia": 0xe12afb,
        "gray": 0x6a7282,
        "green": 0x00c950,
        "indigo": 0x615fff,
        "lime": 0x7ccf00,
        "neutral": 0x737373,
        "orange": 0xff6900,
        "pink": 0xf6339a,
        "purple": 0xad46ff,
        "red": 0xfb2c36,
        "rose": 0xff2056,
        "slate": 0x62748e,
        "stone": 0x79716b,
        "teal": 0x00bba7,
        "violet": 0x8e51ff,
        "yellow": 0xf0b100,
    ]

    /// Punto o serie de gráfica (tono 500). Sin color conocido, el slot de gráfica por índice.
    static func dot(_ name: String?, index: Int = 0) -> Color {
        guard let hex = name.flatMap({ table[$0.lowercased()] }) else { return DS.chart(index) }
        return Color(light: hex, dark: hex)
    }
}

// MARK: - Tipografía: IBM Plex Sans

enum DSFonts {
    static let family = "IBM Plex Sans"
    private static let files = ["IBMPlexSans-Regular", "IBMPlexSans-Medium", "IBMPlexSans-SemiBold", "IBMPlexSans-Bold"]

    /// Registra las TTF del bundle (app o extensión del widget). Llamar una vez al arrancar.
    static func register() {
        let urls = files.compactMap { Bundle.main.url(forResource: $0, withExtension: "ttf") }
        CTFontManagerRegisterFontURLs(urls as CFArray, .process, true, nil)
        assert(isAvailable, "IBM Plex Sans no está en el bundle")
    }

    /// Las cuatro caras de la familia quedaron registradas (si no, SwiftUI cae en silencio a SF).
    static var isAvailable: Bool {
        (NSFontManager.shared.availableMembers(ofFontFamily: family)?.count ?? 0) >= files.count
    }
}

extension Font {
    /// IBM Plex Sans al tamaño de un estilo de texto de macOS, escalando con él.
    static func plex(_ style: Font.TextStyle) -> Font {
        .custom(DSFonts.family, size: style.macSize, relativeTo: style)
    }

    /// IBM Plex Sans a un tamaño fijo (cifras héroe).
    static func plex(size: CGFloat) -> Font {
        .custom(DSFonts.family, fixedSize: size)
    }
}

private extension Font.TextStyle {
    /// Tamaños de los estilos de texto en macOS.
    var macSize: CGFloat {
        switch self {
        case .largeTitle: 26
        case .title: 22
        case .title2: 17
        case .title3: 15
        case .headline: 13
        case .subheadline: 11
        case .body: 13
        case .callout: 12
        case .footnote: 10
        case .caption: 10
        case .caption2: 10
        @unknown default: 13
        }
    }
}

// MARK: - Color claro/oscuro

extension Color {
    init(light: UInt32, dark: UInt32, darkAlpha: CGFloat = 1) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light, alpha: isDark ? darkAlpha : 1)
        })
    }
}

private extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xff) / 255,
                  green: CGFloat((hex >> 8) & 0xff) / 255,
                  blue: CGFloat(hex & 0xff) / 255,
                  alpha: alpha)
    }
}
