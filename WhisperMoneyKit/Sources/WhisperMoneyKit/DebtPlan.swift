import Foundation

/// Plan de pagos de deudas guardado como *estado* de un widget del dashboard de Whisper Money.
/// Los pasos y deudas llegan como texto separado por `|` (esquema fijo del widget).
public struct DebtPlan: Sendable, Equatable {
    /// El esquema del widget no trae moneda: todos los montos del plan son MXN.
    public static let currency = "MXN"

    public enum Flag: Sendable, Equatable {
        case estimate, conditional, late, check
        case other(String)

        init?(raw: String) {
            switch raw {
            case "": return nil
            case "est": self = .estimate
            case "cond": self = .conditional
            case "late": self = .late
            case "check": self = .check
            default: self = .other(raw)
            }
        }
    }

    /// `id|YYYY-MM-DD|cuenta|qué|monto|bandera|regla`. Monto 0 = paso sin monto (una revisión).
    /// La regla (7.º campo) es del verificador del corte; la app la ignora.
    public struct Step: Sendable, Equatable, Identifiable {
        public let id: String
        public let date: String
        public let account: String
        public let what: String
        public let amount: Int
        public let flag: Flag?
    }

    /// `nombre|cuentaId|tipo|liquidación|monto|fechaCaptura|bandera`. `payoff == nil` = se paga
    /// completa cada mes ("monthly").
    public struct Debt: Sendable, Equatable, Identifiable {
        public let name: String
        public let accountID: String
        public let kind: String
        public let payoff: String?
        public let amount: Int
        public let asOf: String
        public let flag: Flag?

        public var id: String { "\(accountID)|\(name)" }
    }

    public let widgetID: String
    public let planDate: String?
    public let summary: [String: String]
    /// Ordenados por fecha ascendente (estable).
    public let steps: [Step]
    public let debts: [Debt]
    /// Ids marcados como hechos, tal cual vienen (puede traer ids que ya no están en `steps`).
    public let done: [String]
    /// Fecha (`YYYY-MM-DD`) de la última revisión automática; `nil` si nunca se ha hecho.
    public let checkedAt: String?
    /// Evidencia de cada paso hecho (id del paso -> texto), escrita por la revisión.
    public let doneInfo: [String: String]

    public var pending: [Step] { steps.filter { !done.contains($0.id) } }
    public var completed: [Step] { steps.filter { done.contains($0.id) } }

    /// Saldo total sin las deudas que se pagan completas cada mes.
    public var totalDebt: Int { debts.filter { $0.payoff != nil }.reduce(0) { $0 + $1.amount } }

    /// Paso pendiente con fecha igual o anterior a la última revisión: el corte no lo vio.
    public func isUnseen(_ step: Step) -> Bool {
        guard let checkedAt, !done.contains(step.id) else { return false }
        return step.date <= checkedAt
    }
}

public enum DebtPlanParser {
    static let widgetNames: Set<String> = ["debt plan", "plan de deudas"]

    /// Id del widget del plan en la respuesta de `list_dashboards`; `nil` si no existe.
    public static func widgetID(fromDashboards data: Data) throws -> String? {
        struct List: Decodable {
            struct Widget: Decodable { let id: String; let name: String }
            let widgets: [Widget]?
        }
        let list = try JSONDecoder().decode(List.self, from: data)
        return list.widgets?.first {
            widgetNames.contains($0.name.trimmingCharacters(in: .whitespaces).lowercased())
        }?.id
    }

    /// Plan a partir de la respuesta de `get_widget` (`widget.state.<clave>.value`).
    public static func plan(widgetID: String, fromWidget data: Data) throws -> DebtPlan {
        struct Entry: Decodable { let value: JSONValue? }
        struct Inner: Decodable { let state: [String: Entry]? }
        struct Envelope: Decodable { let widget: Inner?; let state: [String: Entry]? }
        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        let state = envelope.widget?.state ?? envelope.state ?? [:]

        func strings(_ key: String) -> [String] {
            guard case .array(let items)? = state[key]?.value else { return [] }
            return items.compactMap(\.stringValue)
        }

        var summary: [String: String] = [:]
        if case .object(let fields)? = state["summary"]?.value {   // vacío llega como `[]`
            for (key, value) in fields { if let text = value.stringValue { summary[key] = text } }
        }
        let planDate = state["planDate"]?.value?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
        let checkedAt = state["checkedAt"]?.value?.stringValue.flatMap { $0.isEmpty ? nil : $0 }

        var doneInfo: [String: String] = [:]
        if case .object(let fields)? = state["doneInfo"]?.value {   // vacío llega como `[]`
            for (key, value) in fields { if let text = value.stringValue { doneInfo[key] = text } }
        }

        let steps = strings("steps").compactMap(step).enumerated()
            .sorted { ($0.element.date, $0.offset) < ($1.element.date, $1.offset) }
            .map(\.element)

        return DebtPlan(widgetID: widgetID, planDate: planDate, summary: summary, steps: steps,
                        debts: strings("debts").compactMap(debt), done: strings("done"),
                        checkedAt: checkedAt, doneInfo: doneInfo)
    }

    public static func step(_ line: String) -> DebtPlan.Step? {
        let f = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard f.count >= 5, !f[0].isEmpty, isDay(f[1]), let amount = Int(f[4]) else { return nil }
        return .init(id: f[0], date: f[1], account: f[2], what: f[3], amount: amount,
                     flag: f.count > 5 ? DebtPlan.Flag(raw: f[5]) : nil)
    }

    public static func debt(_ line: String) -> DebtPlan.Debt? {
        let f = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard f.count >= 6, !f[0].isEmpty, f[3] == "monthly" || isDay(f[3]), let amount = Int(f[4]) else { return nil }
        return .init(name: f[0], accountID: f[1], kind: f[2], payoff: f[3] == "monthly" ? nil : f[3],
                     amount: amount, asOf: f[5], flag: f.count > 6 ? DebtPlan.Flag(raw: f[6]) : nil)
    }

    /// Solo `YYYY-MM-DD` completo (`WhisperDate.date` también acepta `YYYY-MM`).
    static func isDay(_ text: String) -> Bool {
        text.split(separator: "-", omittingEmptySubsequences: false).count == 3 && WhisperDate.date(text) != nil
    }
}
