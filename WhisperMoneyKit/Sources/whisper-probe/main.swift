import Foundation
import WhisperMoneyKit

// Prueba la conexión real con Whisper Money sin Xcode. Imprime solo conteos, nombres y formas, nunca montos.
//   WISPR_ENDPOINT=https://<host>/mcp WISPR_TOKEN=<token> swift run whisper-probe
//   … whisper-probe --tools                     herramientas del token y sus argumentos
//   … whisper-probe --shapes <tool> ['<json>']  árbol de claves y tipos de la respuesta (sin valores)

let env = ProcessInfo.processInfo.environment
guard let raw = env["WISPR_ENDPOINT"], let endpoint = URL(string: raw), var token = env["WISPR_TOKEN"], !token.isEmpty else {
    FileHandle.standardError.write(Data("Faltan WISPR_ENDPOINT y/o WISPR_TOKEN.\n".utf8))
    exit(2)
}
if token.lowercased().hasPrefix("bearer ") { token = String(token.dropFirst(7)) }

let args = Array(CommandLine.arguments.dropFirst())
let client = MCPClient(endpoint: endpoint, token: token)
let service = WhisperService(client: client)

/// Solo claves y tipos: los arreglos se resumen con la unión de las formas de sus elementos.
func shape(_ value: JSONValue) -> JSONValue {
    switch value {
    case .object(let o): return .object(o.mapValues(shape))
    case .array(let a):
        var merged: [String: JSONValue] = [:]
        var scalars = Set<String>()
        for element in a {
            if case .object(let o) = shape(element) { merged.merge(o) { old, new in old == .string("null") ? new : old } }
            else if case .string(let s) = shape(element) { scalars.insert(s) }
        }
        let items: [JSONValue] = merged.isEmpty ? scalars.sorted().map(JSONValue.string) : [.object(merged)]
        return .array(items + [.string("×\(a.count)")])
    case .string: return .string("string")
    case .int: return .string("int")
    case .double: return .string("double")
    case .bool: return .string("bool")
    case .null: return .string("null")
    }
}

func printJSON(_ value: JSONValue) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    print(String(decoding: try encoder.encode(value), as: UTF8.self))
}

do {
    switch args.first {
    case "--tools":
        for case .object(let tool) in try await client.listTools() {
            var arguments: [String] = []
            if case .object(let schema) = tool["inputSchema"], case .object(let props) = schema["properties"] {
                arguments = props.keys.sorted()
            }
            print("\(tool["name"]?.stringValue ?? "?")(\(arguments.joined(separator: ", ")))")
        }
    case "--shapes":
        guard args.count >= 2 else { print("Uso: --shapes <tool> ['<json>']"); exit(2) }
        var arguments: [String: JSONValue] = [:]
        if args.count >= 3 { arguments = try JSONDecoder().decode([String: JSONValue].self, from: Data(args[2].utf8)) }
        let data = try await client.callTool(args[1], arguments: arguments)
        try printJSON(shape(try JSONDecoder().decode(JSONValue.self, from: data)))
    default:
        let budgets = try await service.budgets()
        print("OK list_budgets: \(budgets.budgets.count) presupuestos (\(budgets.budgets.map(\.name).joined(separator: ", ")))")
        let accounts = try await service.accounts()
        print("OK list_accounts: \(accounts.accounts.count) cuentas")
        let today = WhisperDate.string(.now)
        let worth = try await service.netWorth(from: today, to: today)
        print("OK get_net_worth: \(worth.latestBalances.count) cuentas con saldo")
        let cards = try await service.creditCardUsage()
        print("OK get_credit_card_usage: \(cards.creditCards.count) tarjetas")
        let goals = try await service.savingsGoals()
        let month = try await service.monthlySavings()
        print("OK list_savings_goals: \(goals.savingsGoals.count) metas · get_monthly_savings: \(month.goals?.count ?? 0) mensuales")
        let first = WhisperDate.string(WhisperDate.startOfMonth(.now))
        let flow = try await service.cashflow(from: first, to: today)
        print("OK get_cashflow: desglose fijo/variable \(flow.summary.current.hasExpenseSplit ? "sí" : "no"), \(flow.summary.current.budgets?.count ?? 0) presupuestos")
        let byLabel = try await service.spendingByLabel(from: first, to: today)
        print("OK spending_by_label: \(byLabel.labels.count) etiquetas")
        let labels = try await service.labels()
        print("OK list_labels: \(labels.labels.count) etiquetas")
        let days = try await service.aggregate(from: first, to: today, groupBy: ["day"], types: ["expense"])
        print("OK aggregate_transactions: \(days.buckets.count) días")
        var filter = TransactionFilter()
        filter.from = first
        let txs = try await service.transactions(filter)
        print("OK search_transactions: \(txs.transactions.count) movimientos, \(txs.transactions.filter { !$0.labels.isEmpty }.count) con etiqueta, \(txs.transactions.filter(\.isSplitPart).count) partes")
        if let label = txs.transactions.flatMap(\.labels).first {
            filter.labelIDs = [label.id]
            let tagged = try await service.transactions(filter)
            print("OK search_transactions(label_ids): \(tagged.transactions.count) movimientos")
        }
        let spaces = try await service.spaces()
        print("OK list_spaces: \(spaces.spaces.count) espacios")
        print("Conexión directa verificada.")
    }
} catch let DecodingError.typeMismatch(_, context), let DecodingError.valueNotFound(_, context),
          let DecodingError.keyNotFound(_, context), let DecodingError.dataCorrupted(context) {
    // Solo la ruta y la explicación del decodificador, nunca el valor.
    print("FALLÓ al decodificar \(context.codingPath.map(\.stringValue).joined(separator: ".")): \(context.debugDescription)")
    exit(1)
} catch {
    print("FALLÓ: \(error.localizedDescription)")
    exit(1)
}
