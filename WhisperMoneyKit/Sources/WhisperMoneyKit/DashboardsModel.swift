import Foundation
import Observation

/// De dónde salen los tableros: el servidor en vivo o, en el showcase, datos sintéticos.
public struct DashboardSource {
    public var dashboards: () async throws -> DashboardsResponse
    public var widget: (String) async throws -> WidgetPreview
    public var page: () async throws -> String
    public var netWorth: () async throws -> NetWorthResponse
    public var cards: () async throws -> [CreditCardUsageResponse.Card]
    public var cashflow: () async throws -> (CashflowResponse, currency: String)
    public var labels: () async throws -> LabelSpendingResponse
    public var savings: () async throws -> MonthlySavingsResponse
    public var create: (String) async throws -> String
    public var place: (_ widget: String, _ dashboard: String) async throws -> Void
    public var remove: (_ placement: String, _ dashboard: String) async throws -> Void

    public init(dashboards: @escaping () async throws -> DashboardsResponse,
                widget: @escaping (String) async throws -> WidgetPreview,
                page: @escaping () async throws -> String,
                netWorth: @escaping () async throws -> NetWorthResponse,
                cards: @escaping () async throws -> [CreditCardUsageResponse.Card],
                cashflow: @escaping () async throws -> (CashflowResponse, currency: String),
                labels: @escaping () async throws -> LabelSpendingResponse,
                savings: @escaping () async throws -> MonthlySavingsResponse,
                create: @escaping (String) async throws -> String,
                place: @escaping (_ widget: String, _ dashboard: String) async throws -> Void,
                remove: @escaping (_ placement: String, _ dashboard: String) async throws -> Void) {
        self.dashboards = dashboards
        self.widget = widget
        self.page = page
        self.netWorth = netWorth
        self.cards = cards
        self.cashflow = cashflow
        self.labels = labels
        self.savings = savings
        self.create = create
        self.place = place
        self.remove = remove
    }
}

extension DashboardSource {
    /// Los mismos periodos que usa la web. Dos bloques que piden lo mismo a la vez comparten la consulta.
    public static func live(_ service: WhisperService) -> DashboardSource {
        func day(_ offset: Int) -> String {
            WhisperDate.string(Calendar.current.date(byAdding: .day, value: offset, to: .now) ?? .now)
        }
        return DashboardSource(
            dashboards: { try await service.dashboards() },
            widget: { try await service.widgetPreview(id: $0) },
            page: { try await service.widgetPreviewPage() },
            netWorth: {
                let start = Calendar.current.date(byAdding: .month, value: -11, to: .now) ?? .now
                return try await service.netWorth(from: WhisperDate.string(WhisperDate.startOfMonth(start)), to: day(0))
            },
            cards: { try await service.creditCardUsage().creditCards },
            cashflow: {
                let flow = try await service.cashflow(from: WhisperDate.string(WhisperDate.startOfMonth(.now)),
                                                      to: WhisperDate.string(WhisperDate.endOfMonth(.now)))
                if let currency = flow.currency { return (flow, currency) }
                return (flow, try await service.budgets().currency)
            },
            labels: { try await service.spendingByLabel(from: day(-29), to: day(0)) },
            savings: { try await service.monthlySavings() },
            create: { try await service.createDashboard(name: $0) },
            place: { try await service.placeWidget($0, onDashboard: $1) },
            remove: { try await service.removeBlock($0, fromDashboard: $1) }
        )
    }
}

/// Lista de tableros, el elegido y su edición. Los montos de cada bloque viven en el bloque.
@MainActor
@Observable
public final class DashboardsModel {
    public let source: DashboardSource
    public private(set) var response: DashboardsResponse?
    public private(set) var error: String?
    public private(set) var fetchedAt: Date?
    public private(set) var isLoading = false
    /// Sube con ⌘R: cada bloque vuelve a consultar.
    public private(set) var refreshes = 0
    /// Una edición en camino; mientras tanto no se puede mandar otra.
    public private(set) var isSending = false
    public var notice: String?
    public var isEditing = false

    /// Solo se recuerda cuál se eligió; es una preferencia, no un dato financiero.
    private var preferredID: String?
    private let remember: (String) -> Void
    /// Descarta la lista que se pidió antes de una edición y llega después.
    private var generation = 0
    private var page: Task<String, Error>?
    /// Celdas web vivas, de la menos a la más reciente.
    private var webCells: [String] = []
    private var visibleCells: Set<String> = []

    /// Cada celda web es un proceso de WebKit: las que salen de la vista se sueltan pasado este número.
    public static let maxWebCells = 8
    public nonisolated static let preferenceKey = "dashboardID"

    public init(source: DashboardSource, preferredID: String? = UserDefaults.standard.string(forKey: preferenceKey),
         remember: @escaping (String) -> Void = { UserDefaults.standard.set($0, forKey: preferenceKey) }) {
        self.source = source
        self.preferredID = preferredID
        self.remember = remember
    }

    public var selected: Dashboard? { response?.dashboard(preferring: preferredID) }

    public func select(_ id: String) {
        preferredID = id
        remember(id)
    }

    /// Widgets del usuario que no están en el tablero elegido.
    public var placeable: [UserWidget] {
        let placed = Set(selected?.widgets.compactMap(\.widgetId) ?? [])
        return response?.widgets.filter { !placed.contains($0.id) } ?? []
    }

    public var canCreate: Bool { !isSending && (response?.dashboards.count ?? .max) < DashboardsResponse.maxDashboards }
    public var canPlace: Bool { !isSending && (selected?.widgets.count ?? .max) < Dashboard.maxBlocks }

    // MARK: Consultas

    public func refresh() async {
        refreshes += 1
        page = nil
        await load()
    }

    public func load() async {
        generation += 1
        let mine = generation
        isLoading = true
        defer { if mine == generation { isLoading = false } }
        do {
            let fresh = try await source.dashboards()
            guard mine == generation, !Task.isCancelled else { return }
            response = fresh
            error = nil
            fetchedAt = .now
        } catch {
            guard mine == generation, !Task.isCancelled, !(error is CancellationError) else { return }
            response = nil
            fetchedAt = nil
            self.error = error.localizedDescription
        }
    }

    /// La página que dibuja widgets: 3 MB de código sin datos del usuario, una vez por sesión o ⌘R.
    public func widgetPage() async throws -> String {
        let task = page ?? Task { [source] in try await source.page() }
        page = task
        do {
            return try await task.value
        } catch {
            if page == task { page = nil }
            throw error
        }
    }

    // MARK: Edición

    /// `true` si el tablero quedó creado. No se puede borrar desde aquí, así que si la respuesta se perdió
    /// primero se busca en la lista antes de dar por fallido el intento.
    public func create(named name: String) async -> Bool {
        let before = Set(response?.dashboards.map(\.id) ?? [])
        var created: String?
        let failure = await send { created = try await self.source.create(name) }
        if created == nil {
            created = response?.dashboards.first { $0.name == name && !before.contains($0.id) }?.id
        }
        if let created {
            notice = nil
            select(created)
            isEditing = true
            return true
        }
        notice = failure
        return false
    }

    public func place(_ widget: UserWidget) async {
        guard let dashboard = selected else { return }
        notice = await send { try await self.source.place(widget.id, dashboard.id) }
    }

    public func remove(_ block: DashboardBlock) async {
        notice = await send { try await self.source.remove(block.placementId, block.dashboardId) }
    }

    /// Manda una edición y vuelve a leer solo la lista: los bloques que siguen no consultan de nuevo.
    /// Devuelve el error, si hubo.
    private func send(_ edit: () async throws -> Void) async -> String? {
        guard !isSending else { return nil }
        isSending = true
        defer { isSending = false }
        generation += 1   // lo que venga en camino es anterior a esta edición
        var failure: String?
        do { try await edit() } catch { failure = error.localizedDescription }
        await load()
        return failure
    }

    // MARK: Celdas web

    public func cell(_ id: String, isVisible: Bool) {
        if isVisible {
            visibleCells.insert(id)
            webCells.removeAll { $0 == id }
            webCells.append(id)
        } else {
            visibleCells.remove(id)
        }
        while webCells.count > Self.maxWebCells, let oldest = webCells.firstIndex(where: { !visibleCells.contains($0) }) {
            webCells.remove(at: oldest)
        }
    }

    public func forget(_ id: String) {
        visibleCells.remove(id)
        webCells.removeAll { $0 == id }
    }

    public func isLive(_ id: String) -> Bool { webCells.contains(id) }
}
