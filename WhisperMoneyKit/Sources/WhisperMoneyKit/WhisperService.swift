import Foundation

/// Operaciones de Whisper Money. Cada método es una llamada en vivo al servidor; nada se guarda.
public struct WhisperService: Sendable {
    /// Herramientas que aceptan `space`. Las demás (presupuestos, flujo, patrimonio, gasto por
    /// categoría o etiqueta, tarjetas, ahorro del mes) cubren toda la cuenta y no lo reciben.
    static let spaceScopedTools: Set<String> = [
        "search_transactions", "list_accounts", "list_categories", "list_labels", "list_savings_goals",
        "aggregate_transactions", "create_transaction", "update_transaction", "delete_transaction",
        "split_transaction", "merge_transaction_splits", "categorize_transaction", "label_transaction",
    ]

    let client: MCPClient
    /// Espacio en el que se consulta y escribe; `nil` = el personal (el predeterminado del servidor).
    public let space: String?

    public init(client: MCPClient, space: String? = nil) {
        self.client = client
        self.space = space
    }

    /// El mismo cliente (y su sesión MCP) apuntando a otro espacio.
    public func inSpace(_ space: String?) -> WhisperService {
        WhisperService(client: client, space: space)
    }

    public init(credentials: Credentials, waitsOutRateLimit: Bool = true) {
        self.init(client: MCPClient(endpoint: credentials.endpoint, token: credentials.token,
                                    waitsOutRateLimit: waitsOutRateLimit))
    }

    public func budgets() async throws -> BudgetsResponse {
        try await call("list_budgets")
    }

    public func accounts() async throws -> AccountsResponse {
        try await call("list_accounts")
    }

    public func categories() async throws -> CategoriesResponse {
        try await call("list_categories")
    }

    public func transactions(_ filter: TransactionFilter) async throws -> TransactionsResponse {
        try await call("search_transactions", filter.arguments)
    }

    /// Crea un movimiento manual. Whisper Money no deduplica: solo para lo que el banco no va a sincronizar.
    public func createTransaction(_ new: NewTransaction) async throws {
        try await write("create_transaction", new.arguments)
    }

    public func cashflow(from: String, to: String) async throws -> CashflowResponse {
        try await call("get_cashflow", ["from": .string(from), "to": .string(to)])
    }

    public func spending(from: String, to: String, parentCategoryID: String? = nil) async throws -> SpendingResponse {
        var args: [String: JSONValue] = ["from": .string(from), "to": .string(to)]
        if let parentCategoryID { args["parent_category_id"] = .string(parentCategoryID) }
        return try await call("spending_by_category", args)
    }

    public func netWorth(from: String, to: String, daily: Bool = false) async throws -> NetWorthResponse {
        try await call("get_net_worth", ["from": .string(from), "to": .string(to),
                                         "granularity": .string(daily ? "daily" : "monthly")])
    }

    /// Uso de cada tarjeta con su serie diaria desde que abrió la ventana. Toda la cuenta.
    public func creditCardUsage() async throws -> CreditCardUsageResponse {
        try await call("get_credit_card_usage")
    }

    /// Gasto por etiqueta, cada una contra el periodo anterior. Toda la cuenta; sin etiquetas de metas.
    public func spendingByLabel(from: String, to: String) async throws -> LabelSpendingResponse {
        try await call("spending_by_label", ["from": .string(from), "to": .string(to)])
    }

    public func labels() async throws -> LabelsResponse {
        try await call("list_labels")
    }

    /// Espacios a los que el usuario tiene acceso (personal y compartidos).
    public func spaces() async throws -> SpacesResponse {
        try await call("list_spaces")
    }

    /// Suma y cuenta de los movimientos agrupados por hasta dos dimensiones (a lo más un periodo).
    public func aggregate(from: String, to: String, groupBy: [String], types: [String] = []) async throws -> AggregateResponse {
        var args: [String: JSONValue] = ["from": .string(from), "to": .string(to),
                                         "group_by": .array(groupBy.map(JSONValue.string))]
        if !types.isEmpty { args["types"] = .array(types.map(JSONValue.string)) }
        return try await call("aggregate_transactions", args)
    }

    public func savingsGoals() async throws -> SavingsGoalsResponse {
        try await call("list_savings_goals")
    }

    /// El mes en curso de las metas mensuales que siguen activas. Toda la cuenta.
    public func monthlySavings() async throws -> MonthlySavingsResponse {
        try await call("get_monthly_savings")
    }

    /// Plan de deudas: estado del widget "Debt plan" / "Plan de deudas". `nil` si no hay widget.
    public func debtPlan() async throws -> DebtPlan? {
        let list = try await client.read("list_dashboards").text
        guard let id = try DebtPlanParser.widgetID(fromDashboards: list) else { return nil }
        return try await debtPlan(widgetID: id)
    }

    public func debtPlan(widgetID: String) async throws -> DebtPlan {
        let data = try await client.read("get_widget", arguments: ["widget_id": .string(widgetID)]).text
        return try DebtPlanParser.plan(widgetID: widgetID, fromWidget: data)
    }

    /// Agrega `space` si la herramienta lo acepta y hay uno elegido (sin él: el espacio personal).
    private func spaced(_ tool: String, _ args: [String: JSONValue]) -> [String: JSONValue] {
        guard let space, Self.spaceScopedTools.contains(tool) else { return args }
        var args = args
        args["space"] = .string(space)
        return args
    }

    /// Herramienta de escritura: solo importa que no falle.
    func write(_ tool: String, _ arguments: [String: JSONValue]) async throws {
        _ = try await client.callTool(tool, arguments: spaced(tool, arguments))
    }

    private func call<T: Decodable>(_ tool: String, _ arguments: [String: JSONValue] = [:]) async throws -> T {
        let output = try await client.read(tool, arguments: spaced(tool, arguments))
        return try WhisperDecoder.decode(T.self, from: output.text)
    }
}

public enum WhisperDecoder {
    public static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(type, from: data)
    }
}

/// Fechas `YYYY-MM-DD` en el calendario local, como las espera el MCP.
public enum WhisperDate {
    public static func string(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public static func startOfMonth(_ date: Date, calendar: Calendar = .current) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
    }

    public static func endOfMonth(_ date: Date, calendar: Calendar = .current) -> Date {
        let start = startOfMonth(date, calendar: calendar)
        return calendar.date(byAdding: DateComponents(month: 1, day: -1), to: start) ?? date
    }

    /// Lee `YYYY-MM-DD` o `YYYY-MM` (etiquetas mensuales de `get_net_worth`). `nil` si no encaja.
    public static func date(_ string: String, calendar: Calendar = .current) -> Date? {
        let parts = string.split(separator: "-").map { Int($0) }
        guard (2...3).contains(parts.count), let year = parts[0], let month = parts[1] else { return nil }
        let day = parts.count == 3 ? parts[2] : 1
        guard let day else { return nil }
        return calendar.date(from: DateComponents(year: year, month: month, day: day))
    }
}
