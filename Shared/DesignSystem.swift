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
    static let primaryForeground = Color(light: 0xfafafa, dark: 0x171717)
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
    static let chartAccountGain = Color(light: 0x00bc7d, dark: 0x00bc7d)
    static let chartMortgage = Color(light: 0xfe9a00, dark: 0xfe9a00)
    static let chartLiability = destructive
    /// Progreso de presupuesto: gastado / asignado / periodo anterior.
    static let spent = Color(light: 0x155dfc, dark: 0x51a2ff)
    static let allocated = Color(light: 0xbedbff, dark: 0x193cb8)
    static let spentPrev = Color(light: 0x51a2ff, dark: 0x155dfc)

    // MARK: Forma
    /// `rounded-xl` de las tarjetas.
    static let cardRadius: CGFloat = 12
    /// `--radius`: botones y campos.
    static let radius: CGFloat = 10
    static let radiusMD: CGFloat = 8
    static let radiusSM: CGFloat = 6
}

// MARK: - Colores de etiqueta y categoría (datos del usuario, paleta de Tailwind)

enum LabelPalette {
    private struct Shades { let s100, s300, s500, s700, s900: UInt32 }

    private static let table: [String: Shades] = [
        "amber": .init(s100: 0xfef3c6, s300: 0xffd230, s500: 0xfe9a00, s700: 0xbb4d00, s900: 0x7b3306),
        "blue": .init(s100: 0xdbeafe, s300: 0x8ec5ff, s500: 0x2b7fff, s700: 0x1447e6, s900: 0x1c398e),
        "cyan": .init(s100: 0xcefafe, s300: 0x53eafd, s500: 0x00b8db, s700: 0x007595, s900: 0x104e64),
        "emerald": .init(s100: 0xd0fae5, s300: 0x5ee9b5, s500: 0x00bc7d, s700: 0x007a55, s900: 0x004f3b),
        "fuchsia": .init(s100: 0xfae8ff, s300: 0xf4a8ff, s500: 0xe12afb, s700: 0xa800b7, s900: 0x721378),
        "gray": .init(s100: 0xf3f4f6, s300: 0xd1d5dc, s500: 0x6a7282, s700: 0x364153, s900: 0x101828),
        "green": .init(s100: 0xdcfce7, s300: 0x7bf1a8, s500: 0x00c950, s700: 0x008236, s900: 0x0d542b),
        "indigo": .init(s100: 0xe0e7ff, s300: 0xa3b3ff, s500: 0x615fff, s700: 0x432dd7, s900: 0x312c85),
        "lime": .init(s100: 0xecfcca, s300: 0xbbf451, s500: 0x7ccf00, s700: 0x497d00, s900: 0x35530e),
        "neutral": .init(s100: 0xf5f5f5, s300: 0xd4d4d4, s500: 0x737373, s700: 0x404040, s900: 0x171717),
        "orange": .init(s100: 0xffedd4, s300: 0xffb86a, s500: 0xff6900, s700: 0xca3500, s900: 0x7e2a0c),
        "pink": .init(s100: 0xfce7f3, s300: 0xfda5d5, s500: 0xf6339a, s700: 0xc6005c, s900: 0x861043),
        "purple": .init(s100: 0xf3e8ff, s300: 0xdab2ff, s500: 0xad46ff, s700: 0x8200db, s900: 0x59168b),
        "red": .init(s100: 0xffe2e2, s300: 0xffa2a2, s500: 0xfb2c36, s700: 0xc10007, s900: 0x82181a),
        "rose": .init(s100: 0xffe4e6, s300: 0xffa1ad, s500: 0xff2056, s700: 0xc70036, s900: 0x8b0836),
        "slate": .init(s100: 0xf1f5f9, s300: 0xcad5e2, s500: 0x62748e, s700: 0x314158, s900: 0x0f172b),
        "stone": .init(s100: 0xf5f5f4, s300: 0xd6d3d1, s500: 0x79716b, s700: 0x44403b, s900: 0x1c1917),
        "teal": .init(s100: 0xcbfbf1, s300: 0x46ecd5, s500: 0x00bba7, s700: 0x00786f, s900: 0x0b4f4a),
        "violet": .init(s100: 0xede9fe, s300: 0xc4b4ff, s500: 0x8e51ff, s700: 0x7008e7, s900: 0x4d179a),
        "yellow": .init(s100: 0xfef9c2, s300: 0xffdf20, s500: 0xf0b100, s700: 0xa65f00, s900: 0x733e0a),
    ]

    private static func shades(_ name: String?) -> Shades {
        table[name?.lowercased() ?? ""] ?? table["neutral"]!
    }

    /// Punto o serie de gráfica (tono 500). Sin color conocido, el slot de gráfica por índice.
    static func dot(_ name: String?, index: Int = 0) -> Color {
        guard let name, table[name.lowercased()] != nil else { return DS.chart(index) }
        let s = shades(name).s500
        return Color(light: s, dark: s)
    }

    /// Texto de un chip: 700 en claro, 300 en oscuro.
    static func ink(_ name: String?) -> Color {
        let s = shades(name)
        return Color(light: s.s700, dark: s.s300)
    }

    /// Fondo de un chip: 100 en claro, 900 al 30 % en oscuro.
    static func fill(_ name: String?) -> Color {
        let s = shades(name)
        return Color(light: s.s100, dark: s.s900, darkAlpha: 0.3)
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
