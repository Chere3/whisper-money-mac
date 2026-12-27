import Foundation

// Tableros personalizados (`list_dashboards`, `get_widget`, `create_dashboard`, `place_widget`,
// `remove_widget`). Un tablero tiene bloques propios de Whisper Money, que esta app dibuja en SwiftUI, y
// widgets que escribió el asistente del usuario, que solo se pueden dibujar con su propio código.

public struct DashboardsResponse: Decodable, Sendable {
    /// `nil` mientras el usuario no elija uno: su predeterminado es el resumen de la web.
    public let defaultDashboardId: String?
    public let dashboards: [Dashboard]
    /// Todos los widgets del usuario, estén o no en un tablero.
    public let widgets: [UserWidget]

    public static let maxDashboards = 20

    public func widget(_ id: String?) -> UserWidget? { widgets.first { $0.id == id } }

    /// Tamaño con el que la web dibuja el bloque: si el guardado ya no se admite, el predeterminado.
    public func size(of block: DashboardBlock) -> BlockSize {
        guard case .user(let id) = block.kind, let rules = widget(id)?.size else { return block.size }
        let widths = rules.allowedWidths ?? [rules.width], heights = rules.allowedHeights ?? [rules.height]
        if widths.contains(block.width), heights.contains(block.height) { return block.size }
        return BlockSize(rawWidth: rules.width, rawHeight: rules.height)
    }

    /// El recordado si sigue existiendo, si no el predeterminado, si no el primero.
    public func dashboard(preferring id: String?) -> Dashboard? {
        dashboards.first { $0.id == id }
            ?? dashboards.first { $0.id == defaultDashboardId }
            ?? dashboards.first
    }
}

public struct Dashboard: Decodable, Sendable, Identifiable, Hashable {
    public let id: String
    public let name: String
    public let isDefault: Bool?
    public let widgets: [DashboardBlock]

    public static let maxBlocks = 50
    public static let maxNameLength = 60

    public var blocks: [DashboardBlock] { widgets.sorted { $0.position < $1.position } }
}

public struct DashboardBlock: Decodable, Sendable, Identifiable, Hashable {
    public let placementId: String
    public let dashboardId: String
    public let widgetId: String?
    public let systemWidget: String?
    public let width: String
    public let height: String
    public let position: Int

    public var id: String { placementId }
    public var kind: Kind {
        if let systemWidget { return SystemBlock(rawValue: systemWidget).map(Kind.system) ?? .unknown(systemWidget) }
        return widgetId.map(Kind.user) ?? .unknown("")
    }
    public var size: BlockSize {
        BlockSize(rawWidth: width, rawHeight: height)
    }

    public enum Kind: Sendable, Hashable {
        case system(SystemBlock)
        case user(String)
        /// Un bloque más nuevo que esta versión de la app.
        case unknown(String)
    }
}

public enum SystemBlock: String, Sendable, CaseIterable {
    case netWorth = "net-worth"
    case accountBalances = "account-balances"
    case monthlySavings = "monthly-savings"
    case topCategories = "top-categories"
    case topLabels = "top-labels"
    case cashflow
}

/// Fracción de la fila.
public enum BlockWidth: String, Sendable, Codable {
    case third = "1/3", half = "1/2", full = "1/1"
}

public enum BlockHeight: String, Sendable, Codable {
    case medium = "m", large = "l", auto = "a"

    /// Alto mínimo en puntos (los mismos rem que la web). `nil` = el de su contenido.
    public var minimum: Double? {
        switch self {
        case .medium: 256
        case .large: 536
        case .auto: nil
        }
    }
}

public struct BlockSize: Sendable, Hashable {
    public let width: BlockWidth
    public let height: BlockHeight

    public init(width: BlockWidth, height: BlockHeight) {
        self.width = width
        self.height = height
    }

    init(rawWidth: String, rawHeight: String) {
        self.init(width: BlockWidth(rawValue: rawWidth) ?? .full, height: BlockHeight(rawValue: rawHeight) ?? .medium)
    }
}

public struct UserWidget: Decodable, Sendable, Identifiable, Hashable {
    public let id: String
    public let name: String
    public let revision: Int
    public let size: SizeRules?

    public struct SizeRules: Decodable, Sendable, Hashable {
        public let width: String
        public let height: String
        public let allowedWidths: [String]?
        public let allowedHeights: [String]?
    }
}

// MARK: Cuadrícula

/// La cuadrícula de la web: 12 columnas, 24 pt entre celdas y acomodo denso (un bloque angosto llena el
/// hueco que dejó una fila anterior). Función pura: solo decide fila y columna; el alto lo pone la vista.
public struct DashboardGrid: Sendable, Equatable {
    public struct Cell: Sendable, Equatable {
        public let row: Int
        public let column: Int
        public let span: Int
    }

    public static let columns = 12
    public static let gap = 24.0

    /// Por debajo de este ancho cada bloque ocupa su propia fila y crece con su contenido.
    public static let singleColumnBelow = 672.0

    public static func span(_ width: BlockWidth, available: Double) -> Int {
        if available < singleColumnBelow { return columns }
        switch width {
        case .third: return available >= 896 ? 4 : 6
        case .half: return 6
        case .full: return columns
        }
    }

    public static func width(span: Int, available: Double) -> Double {
        let column = (available - gap * Double(columns - 1)) / Double(columns)
        return max(0, column * Double(span) + gap * Double(span - 1))
    }

    public let cells: [Cell]
    public var rowCount: Int { (cells.map(\.row).max() ?? -1) + 1 }

    public init(widths: [BlockWidth], available: Double) {
        var used: [[Bool]] = []
        cells = widths.map { width in
            let span = Self.span(width, available: available)
            var row = 0
            while true {
                if row == used.count { used.append(Array(repeating: false, count: Self.columns)) }
                if let column = (0...(Self.columns - span)).first(where: { start in
                    !used[row][start..<(start + span)].contains(true)
                }) {
                    for index in column..<(column + span) { used[row][index] = true }
                    return Cell(row: row, column: column, span: span)
                }
                row += 1
            }
        }
    }
}

// MARK: Widget del asistente

/// Lo que hace falta para dibujar un widget: el paquete que `get_widget` adjunta en `_meta`. `payload`
/// se entrega intacto a la página del servidor; aquí solo se lee lo que decide qué mostrar.
public struct WidgetPreview: Sendable, Equatable {
    public static let metaKey = "whisper-money/widget-preview"
    public static let pageURI = "ui://whisper-money/widget-preview"

    public struct Failure: Decodable, Sendable, Hashable {
        public let key: String
        public let status: Int
        public let message: String
        public let lazy: Bool?
    }

    public let payload: Data
    public let name: String
    public let revision: Int
    public let isTooLarge: Bool
    public let failures: [Failure]
    /// Pide datos al interactuar; aquí siempre recibe los de sus parámetros iniciales.
    public let loadsOnDemand: Bool

    /// Consulta sin la que el widget no se puede dibujar.
    public var blockingFailure: Failure? { failures.first { $0.lazy != true } }

    public init(_ output: ToolOutput) throws {
        guard let payload = output.meta[Self.metaKey] else { throw WidgetPreviewUnsupported() }
        try self.init(payload: payload)
    }

    public init(payload: Data) throws {
        guard let object = try JSONSerialization.jsonObject(with: payload) as? [String: Any],
              object["js"] is String
        else { throw WidgetPreviewUnsupported() }
        self.payload = payload
        name = object["name"] as? String ?? ""
        revision = object["revision"] as? Int ?? 0
        isTooLarge = object["data_too_large"] as? Bool ?? false || object["data"] == nil || object["data"] is NSNull
        let rows = object["failures"] as? [Any] ?? []
        failures = try JSONDecoder().decode([Failure].self, from: JSONSerialization.data(withJSONObject: rows))
        loadsOnDemand = (object["lazy_data"] as? [String: Any])?.isEmpty == false
            || object["lazy_data_too_large"] as? Bool == true
            || failures.contains { $0.lazy == true }
    }

    /// La petición de dibujo que la página espera en `window.__whisperMoneyRender`, como JSON.
    /// `size` va en los dos lados: el paquete trae el tamaño predeterminado del widget, no el del bloque.
    /// En compacto (cuadrícula angosta) el bloque crece con su contenido a partir de su alto mínimo.
    public func renderRequest(size: BlockSize, width: Int, compact: Bool, dark: Bool) throws -> String {
        var payload = try JSONSerialization.jsonObject(with: payload) as? [String: Any] ?? [:]
        payload["size"] = ["width": size.width.rawValue, "height": size.height.rawValue]
        let minimum: Any = size.height.minimum.map { Int($0) } ?? NSNull()
        let request: [String: Any] = [
            "payload": payload,
            "theme": dark ? "dark" : "light",
            "device": compact ? "phone" : "desktop",
            "cell": ["width": width, "height": compact ? NSNull() : minimum, "min_height": compact ? minimum : NSNull()],
        ]
        return String(decoding: try JSONSerialization.data(withJSONObject: request), as: UTF8.self)
            // Válidos en JSON pero no en cualquier motor de JavaScript.
            .replacingOccurrences(of: "\u{2028}", with: "\\u2028")
            .replacingOccurrences(of: "\u{2029}", with: "\\u2029")
    }
}

public struct WidgetPreviewUnsupported: Error, LocalizedError {
    public init() {}
    public var errorDescription: String? {
        "Tu servidor de Whisper Money no manda este widget en una forma que la app pueda dibujar. Ábrelo en la web o actualiza el servidor."
    }
}

// MARK: Operaciones

extension WhisperService {
    public func dashboards() async throws -> DashboardsResponse {
        try WhisperDecoder.decode(DashboardsResponse.self, from: await client.read("list_dashboards").text)
    }

    /// Código, datos y estado de un widget, resueltos en vivo por el servidor.
    public func widgetPreview(id: String) async throws -> WidgetPreview {
        try WidgetPreview(await client.read("get_widget", arguments: ["widget_id": .string(id)]))
    }

    /// La página con la que el servidor dibuja widgets. No trae datos del usuario.
    public func widgetPreviewPage() async throws -> String {
        let page = try await client.readResource(uri: WidgetPreview.pageURI)
        // Sin compilar la vista previa, el servidor contesta 200 con un párrafo de disculpa; y uno anterior
        // a noviembre de 2026 no sabe dibujar una celda suelta.
        guard page.contains("id=\"widget-preview\""), page.contains("__whisperMoneyRender") else {
            throw WidgetPreviewUnsupported()
        }
        return page
    }

    /// Crea un tablero vacío y devuelve su id. No se puede borrar desde el MCP: nunca reintentar a ciegas.
    public func createDashboard(name: String) async throws -> String {
        struct Created: Decodable { let id: String }
        let data = try await client.callTool("create_dashboard", arguments: ["name": .string(name)])
        return try JSONDecoder().decode(Created.self, from: data).id
    }

    /// Agrega un widget del usuario al final del tablero, con su tamaño predeterminado.
    public func placeWidget(_ widgetID: String, onDashboard dashboardID: String) async throws {
        try await client.callTool("place_widget", arguments: ["dashboard_id": .string(dashboardID),
                                                              "widget_id": .string(widgetID)])
    }

    public func removeBlock(_ placementID: String, fromDashboard dashboardID: String) async throws {
        try await client.callTool("remove_widget", arguments: ["dashboard_id": .string(dashboardID),
                                                               "placement_id": .string(placementID)])
    }
}
