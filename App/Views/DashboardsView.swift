import SwiftUI
import WhisperMoneyKit

/// Tableros personalizados de Whisper Money, en la misma cuadrícula y orden que la web. Cada bloque
/// consulta, falla y muestra su hora por su cuenta. Se puede crear un tablero, colocar widgets del
/// asistente y quitar bloques; renombrar, reordenar, redimensionar y borrar tableros solo existe en la web.
struct DashboardsView: View {
    @State private var model: DashboardsModel
    @State private var isCreating = false
    @Environment(AppModel.self) private var app

    init(service: WhisperService) {
        self.init(model: DashboardsModel(source: .live(service)))
    }

    init(model: DashboardsModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        Group {
            if let error = model.error {
                ContentUnavailableView {
                    Label("Sin conexión con Whisper Money", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(error)
                } actions: {
                    Button("Reintentar") { Task { await model.refresh() } }
                }
            } else if let response = model.response {
                if let dashboard = model.selected {
                    DashboardContent(model: model, response: response, dashboard: dashboard, webURL: webURL(dashboard))
                        // Otro tablero son otros bloques: nada del anterior sobrevive.
                        .id(dashboard.id)
                } else {
                    ContentUnavailableView {
                        Label("Aún no tienes tableros", systemImage: "square.grid.2x2")
                    } description: {
                        Text("Crea uno y coloca los widgets que escribió tu asistente.")
                    } actions: {
                        Button("Nuevo tablero…") { isCreating = true }
                    }
                }
            } else {
                ProgressView("Consultando Whisper Money…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationSubtitle(status)
        .toolbar { toolbar }
        .task {
            while !Task.isCancelled {
                await model.load()
                try? await Task.sleep(for: BlockRefresh.interval)
            }
        }
        .sheet(isPresented: $isCreating) { NewDashboardSheet(model: model) }
        .alert("No se pudo guardar el cambio", isPresented: hasNotice) {
            Button("Aceptar") {}
        } message: {
            Text(model.notice ?? "")
        }
    }

    private var hasNotice: Binding<Bool> {
        // La hoja de nuevo tablero enseña su propio error.
        Binding { model.notice != nil && !isCreating } set: { if !$0 { model.notice = nil } }
    }

    private var status: String {
        if model.error != nil { return "Sin conexión" }
        guard let date = model.fetchedAt else { return "Consultando…" }
        return "En vivo · \(date.formatted(date: .omitted, time: .standard))"
    }

    private func webURL(_ dashboard: Dashboard) -> URL? {
        guard let endpoint = app.endpoint, var parts = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else { return nil }
        parts.path = endpoint.deletingLastPathComponent().appending(path: "dashboard").path
        parts.queryItems = [URLQueryItem(name: "dashboard", value: dashboard.id)]
        return parts.url
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if let response = model.response, let selected = model.selected {
            ToolbarItem {
                Picker("Tablero", selection: Binding { selected.id } set: { model.select($0) }) {
                    ForEach(response.dashboards) { Text($0.name).tag($0.id) }
                }
                .pickerStyle(.menu)
                .help("Elegir tablero")
            }
            if model.isEditing {
                ToolbarItem {
                    Menu("Agregar widget", systemImage: "plus") {
                        if model.placeable.isEmpty {
                            Text("Todos tus widgets ya están aquí")
                        }
                        ForEach(model.placeable) { widget in
                            Button(widget.name) { Task { await model.place(widget) } }
                        }
                    }
                    .disabled(!model.canPlace)
                    .help("Agregar un widget de tu asistente al final del tablero")
                }
            }
            ToolbarItem {
                Menu("Tablero", systemImage: "ellipsis.circle") {
                    Toggle("Editar bloques", isOn: $model.isEditing)
                    Button("Nuevo tablero…") { isCreating = true }.disabled(!model.canCreate)
                    if let url = webURL(selected) {
                        Divider()
                        Link("Abrir en la web", destination: url)
                    }
                }
                .help("Editar este tablero o crear otro")
            }
        }
        if model.isEditing {
            ToolbarItem { Button("Listo") { model.isEditing = false }.help("Terminar de editar") }
        }
        ToolbarItem {
            Button { Task { await model.refresh() } } label: {
                if model.isLoading {
                    ProgressView().controlSize(.small)
                } else {
                    Label("Actualizar", systemImage: "arrow.clockwise")
                }
            }
            .help("Consultar a Whisper Money de nuevo (⌘R)")
            .keyboardShortcut("r", modifiers: .command)
        }
    }
}

// MARK: Cuadrícula

struct DashboardContent: View {
    let model: DashboardsModel
    let response: DashboardsResponse
    let dashboard: Dashboard
    let webURL: URL?

    /// Ancho máximo de la cuadrícula en la web.
    private static let maxWidth = 1232.0

    var body: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width - 48, Self.maxWidth)
            let compact = width < DashboardGrid.singleColumnBelow
            ScrollView {
                if dashboard.widgets.isEmpty {
                    BlockMessage(symbol: "square.grid.2x2", title: "Este tablero está vacío",
                                 detail: model.placeable.isEmpty
                                     ? "Pídele a tu asistente que te escriba un widget, o agrega bloques desde la web."
                                     : "Activa Editar bloques y agrega un widget.")
                        .padding(24)
                }
                DashboardLayout {
                    ForEach(dashboard.blocks) { block in
                        let size = response.size(of: block)
                        DashboardBlockView(model: model, block: block, widget: response.widget(block.widgetId),
                                           size: size, compact: compact, webURL: webURL)
                            .layoutValue(key: BlockSizeKey.self, value: size)
                    }
                }
                .frame(width: max(width, 0))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            }
        }
        .pageBackground()
    }
}

private struct BlockSizeKey: LayoutValueKey {
    static let defaultValue = BlockSize(width: .full, height: .medium)
}

/// Pone cada bloque donde diga `DashboardGrid`. Una fila mide lo que su celda más alta: el mínimo de las
/// fijas o el contenido de las automáticas. En una sola columna todas crecen con su contenido.
struct DashboardLayout: Layout {
    private struct Plan {
        let cells: [DashboardGrid.Cell]
        let tops: [Double]
        let heights: [Double]
        var total: Double { (tops.last ?? 0) + (heights.last ?? 0) }
    }

    private func plan(_ subviews: Subviews, width: Double) -> Plan {
        let sizes = subviews.map { $0[BlockSizeKey.self] }
        let grid = DashboardGrid(widths: sizes.map(\.width), available: width)
        let compact = width < DashboardGrid.singleColumnBelow
        var heights = Array(repeating: 0.0, count: grid.rowCount)
        for (index, cell) in grid.cells.enumerated() {
            var height = sizes[index].height.minimum ?? 0
            if compact || sizes[index].height == .auto {
                let proposal = ProposedViewSize(width: DashboardGrid.width(span: cell.span, available: width), height: nil)
                height = max(height, subviews[index].sizeThatFits(proposal).height)
            }
            heights[cell.row] = max(heights[cell.row], height)
        }
        var tops: [Double] = []
        for height in heights.indices {
            tops.append(height == 0 ? 0 : tops[height - 1] + heights[height - 1] + DashboardGrid.gap)
        }
        return Plan(cells: grid.cells, tops: tops, heights: heights)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 1232
        return CGSize(width: width, height: plan(subviews, width: width).total)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let plan = plan(subviews, width: bounds.width)
        let step = DashboardGrid.width(span: 1, available: bounds.width) + DashboardGrid.gap
        for (index, cell) in plan.cells.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + Double(cell.column) * step, y: bounds.minY + plan.tops[cell.row]),
                                  proposal: ProposedViewSize(width: DashboardGrid.width(span: cell.span, available: bounds.width),
                                                             height: plan.heights[cell.row]))
        }
    }
}

// MARK: Un bloque

private struct DashboardBlockView: View {
    let model: DashboardsModel
    let block: DashboardBlock
    let widget: UserWidget?
    let size: BlockSize
    let compact: Bool
    let webURL: URL?
    @State private var confirmsRemoval = false

    private var title: String {
        switch block.kind {
        case .system(let system): system.title
        case .user: widget?.name ?? "Widget"
        case .unknown(let name): name.isEmpty ? "Bloque" : name
        }
    }

    var body: some View {
        content
            .overlay(alignment: .topTrailing) {
                if model.isEditing {
                    Button { confirmsRemoval = true } label: {
                        Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).frame(width: 24, height: 24)
                            .background(DS.background, in: .circle)
                            .overlay(Circle().strokeBorder(DS.border, lineWidth: 1))
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .disabled(model.isSending)
                    .padding(8)
                    .help("Quitar del tablero")
                    .accessibilityLabel("Quitar \(title)")
                }
            }
            .confirmationDialog("¿Quitar “\(title)” de este tablero?", isPresented: $confirmsRemoval) {
                Button("Quitar", role: .destructive) { Task { await model.remove(block) } }
            } message: {
                if case .user = block.kind {
                    Text("El widget se conserva y puedes volver a agregarlo, al final del tablero.")
                } else {
                    Text("Es un bloque de Whisper Money: solo se puede volver a agregar desde la web.")
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        let source = model.source
        switch block.kind {
        case .system(.netWorth):
            BlockLoader(refresh: model.refreshes, load: source.netWorth) { NetWorthBlock(worth: $0) }
        case .system(.accountBalances):
            BlockLoader(refresh: model.refreshes, load: {
                async let worth = source.netWorth()
                async let cards = source.cards()
                return try await (worth: worth, cards: cards)
            }) { AccountBalancesBlock(worth: $0.worth, cards: $0.cards) }
        case .system(.monthlySavings):
            BlockLoader(refresh: model.refreshes, load: source.savings) { MonthlySavingsBlock(savings: $0) }
        case .system(.topCategories):
            BlockLoader(refresh: model.refreshes, load: source.cashflow) { TopCategoriesBlock(cashflow: $0.0, currency: $0.currency) }
        case .system(.cashflow):
            BlockLoader(refresh: model.refreshes, load: source.cashflow) { CashflowBlock(cashflow: $0.0, currency: $0.currency) }
        case .system(.topLabels):
            BlockLoader(refresh: model.refreshes, load: source.labels) { TopLabelsBlock(labels: $0) }
        case .user(let id):
            UserWidgetBlock(model: model, cellID: block.id, widgetID: id, size: size, compact: compact, webURL: webURL)
        case .unknown:
            BlockMessage(symbol: "questionmark.square.dashed", title: title,
                         detail: "Esta versión de la app no conoce este bloque. Ábrelo en la web.")
        }
    }
}

private struct UserWidgetBlock: View {
    let model: DashboardsModel
    let cellID: String
    let widgetID: String
    let size: BlockSize
    let compact: Bool
    let webURL: URL?
    @State private var measured: CGFloat?
    @State private var expanded: Expanded?

    private struct Drawing {
        let preview: WidgetPreview
        let page: String
        let fetchedAt = Date.now
    }

    private struct Expanded: Identifiable {
        let id = UUID()
        let drawing: Drawing
    }

    /// Una consulta del widget rechazada: se explica en español y, si fue por exceso de consultas, se
    /// vuelve a pedir sola.
    private struct Refused: LocalizedError {
        let failure: WidgetPreview.Failure
        var errorDescription: String? {
            switch failure.status {
            case 429: "Whisper Money recibió demasiadas consultas. Se reintenta en un minuto."
            case 401, 403: "Tu cuenta no tiene permiso para los datos de este widget."
            default: "Whisper Money rechazó los datos de este widget (“\(failure.key)”, código \(failure.status)). Pídele a tu asistente que lo revise."
            }
        }
    }

    private var growsWithContent: Bool { compact || size.height == .auto }

    var body: some View {
        BlockLoader(refresh: model.refreshes, waitsWhileHovered: true, pinsActions: { $0.preview.loadsOnDemand }, load: {
            async let page = model.widgetPage()
            async let widget = model.source.widget(widgetID)
            let drawing = try await Drawing(preview: widget, page: page)
            if let failure = drawing.preview.blockingFailure { throw Refused(failure: failure) }
            return drawing
        }) { drawing in
            if drawing.preview.isTooLarge {
                BlockMessage(symbol: "tray.full", title: drawing.preview.name,
                             detail: "Este widget lee demasiados datos para dibujarlo aquí. Ábrelo en la web.")
            } else {
                cell(drawing)
            }
        } actions: { drawing in
            if drawing.preview.loadsOnDemand {
                Label("Detalle inicial", systemImage: "info.circle")
                    .help("Al interactuar, este widget pide datos que aquí siempre son los iniciales. Para el detalle exacto, ábrelo en la web.")
            }
            Button { expanded = Expanded(drawing: drawing) } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
            }
            .buttonStyle(.plain)
            .help("Ampliar")
            .accessibilityLabel("Ampliar \(drawing.preview.name)")
        }
        .onScrollVisibilityChange(threshold: 0.01) { model.cell(cellID, isVisible: $0) }
        .onDisappear { model.forget(cellID) }
        .sheet(item: $expanded) { ExpandedWidget(preview: $0.drawing.preview, page: $0.drawing.page, fetchedAt: $0.drawing.fetchedAt, webURL: webURL) }
    }

    @ViewBuilder
    private func cell(_ drawing: Drawing) -> some View {
        Group {
            if model.isLive(cellID) {
                WidgetWebCell(preview: drawing.preview, page: drawing.page, size: size, compact: compact,
                              fit: growsWithContent ? .content : .fill, onHeight: { measured = $0 })
            } else {
                BlockSkeleton()
            }
        }
        .frame(height: growsWithContent ? measured ?? size.height.minimum ?? 160 : nil)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// El widget en grande: aquí sí caben sus diálogos y menús, que en la celda quedarían recortados.
private struct ExpandedWidget: View {
    let preview: WidgetPreview
    let page: String
    /// La hoja no se actualiza sola, así que dice de cuándo son sus datos.
    let fetchedAt: Date
    let webURL: URL?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                CardTitle(title: preview.name, subtitle: "Consultado a las \(fetchedAt.formatted(date: .omitted, time: .shortened))"
                    + (preview.loadsOnDemand ? ". Al interactuar, el detalle es siempre el inicial; el exacto está en la web." : ""))
                Spacer()
                if let webURL { Link("Abrir en la web", destination: webURL) }
                Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(16)
            Divider()
            // Más de 768 pt de ancho: por debajo la página dibuja sus diálogos como en un teléfono.
            WidgetWebCell(preview: preview, page: page, size: BlockSize(width: .full, height: .auto), compact: false, fit: .page)
        }
        .frame(minWidth: 860, idealWidth: 1040, minHeight: 520, idealHeight: 720)
        .contentStyle()
    }
}

private struct NewDashboardSheet: View {
    let model: DashboardsModel
    @State private var name = ""
    @State private var failure: String?
    @Environment(\.dismiss) private var dismiss

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            CardTitle(title: "Nuevo tablero", subtitle: "Renombrarlo o borrarlo solo se puede desde la web.")
            TextField("Nombre", text: $name).onSubmit(create).frame(width: 320)
            if trimmed.count > Dashboard.maxNameLength {
                Text("Máximo \(Dashboard.maxNameLength) caracteres.").font(.plex(.caption)).foregroundStyle(DS.warning)
            }
            if let failure {
                Text(failure).font(.plex(.callout)).foregroundStyle(DS.destructive).frame(width: 320, alignment: .leading)
            }
            HStack {
                Spacer()
                if model.isSending { ProgressView().controlSize(.small) }
                Button("Cancelar", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction).disabled(model.isSending)
                Button("Crear", action: create).keyboardShortcut(.defaultAction).disabled(!canSend)
            }
        }
        .padding(24)
        .interactiveDismissDisabled(model.isSending)
        .contentStyle()
    }

    private var canSend: Bool { !trimmed.isEmpty && trimmed.count <= Dashboard.maxNameLength && model.canCreate }

    private func create() {
        guard canSend else { return }
        failure = nil
        Task {
            if await model.create(named: trimmed) {
                dismiss()
            } else {
                failure = model.notice ?? "No se pudo crear."
                model.notice = nil
            }
        }
    }
}

// MARK: Consulta por bloque

enum BlockRefresh {
    static let interval: Duration = .seconds(180)
    /// Tras un error se vuelve a intentar antes.
    static let retry: Duration = .seconds(60)
    /// Aunque el cursor siga encima, pasado este tiempo el bloque se actualiza.
    static let longestWait: Duration = .seconds(600)
}

/// Consulta en vivo de un bloque, solo mientras está a la vista: Whisper Money admite 60 consultas por
/// minuto entre todos los clientes. Si una falla se muestra el error, nunca lo anterior.
struct BlockLoader<Value, Content: View, Actions: View>: View {
    let refresh: Int
    /// No redibujar algo que el usuario está usando.
    var waitsWhileHovered = false
    /// La hora y sus botones siempre a la vista, no solo con el cursor encima.
    var pinsActions: (Value) -> Bool = { _ in false }
    let load: () async throws -> Value
    @ViewBuilder let content: (Value) -> Content
    @ViewBuilder let actions: (Value) -> Actions

    @State private var value: Value?
    @State private var error: String?
    @State private var askedAt: ContinuousClock.Instant?
    @State private var fetchedAt: Date?
    @State private var answeredRefresh: Int?
    @State private var retries = 0
    @State private var isVisible = false
    @State private var isHovered = false
    @FocusState private var isFocused: Bool

    var body: some View {
        Group {
            if let error {
                BlockMessage(symbol: "wifi.exclamationmark", title: "Sin datos", detail: error) {
                    answeredRefresh = nil
                    retries += 1
                }
            } else if let value {
                content(value)
            } else {
                BlockSkeleton()
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if let value, let fetchedAt {
                HStack(spacing: 8) {
                    Text(fetchedAt.formatted(date: .omitted, time: .shortened)).monospacedDigit()
                        .help("Hora de la consulta")
                    actions(value).focused($isFocused)
                }
                .font(.plex(.caption))
                .foregroundStyle(DS.mutedForeground)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(DS.background, in: .rect(cornerRadius: DS.radiusSM))
                .overlay(RoundedRectangle(cornerRadius: DS.radiusSM).strokeBorder(DS.border, lineWidth: 1))
                .padding(8)
                // Con 0 exacto desaparecería también para VoiceOver y el teclado.
                .opacity(isHovered || isFocused || pinsActions(value) ? 1 : 0.001)
            }
        }
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .onScrollVisibilityChange(threshold: 0.01) { isVisible = $0 }
        .task(id: Trigger(refresh: refresh, retries: retries, isVisible: isVisible)) {
            guard isVisible else { return }
            while !Task.isCancelled {
                if let wait = remaining() {
                    try? await Task.sleep(for: wait)
                } else {
                    await fetch()
                }
            }
        }
    }

    /// Cuánto falta para la siguiente consulta; `nil` si ya toca.
    private func remaining() -> Duration? {
        guard answeredRefresh == refresh, let askedAt else { return nil }
        let age = askedAt.duration(to: .now)
        let wait = (error == nil ? BlockRefresh.interval : BlockRefresh.retry) - age
        if wait > .zero { return wait }
        if waitsWhileHovered && isHovered && value != nil && age < BlockRefresh.longestWait { return .seconds(5) }
        return nil
    }

    private func fetch() async {
        let asked = refresh
        do {
            let fresh = try await load()
            guard !Task.isCancelled else { return }
            value = fresh
            error = nil
            fetchedAt = .now
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            value = nil
            fetchedAt = nil
            self.error = error.localizedDescription
        }
        answeredRefresh = asked
        askedAt = .now
    }

    private struct Trigger: Hashable {
        let refresh: Int
        let retries: Int
        let isVisible: Bool
    }
}

extension BlockLoader where Actions == EmptyView {
    init(refresh: Int, load: @escaping () async throws -> Value, @ViewBuilder content: @escaping (Value) -> Content) {
        self.init(refresh: refresh, waitsWhileHovered: false, load: load, content: content) { _ in EmptyView() }
    }
}
