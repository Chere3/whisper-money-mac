import Foundation

// Metas de ahorro (`list_savings_goals`) y el mes en curso de las metas mensuales
// (`get_monthly_savings`). Una meta se sigue por una etiqueta: sus aportaciones son los movimientos
// con esa etiqueta. Formas tomadas del servidor (SavingsGoalPresenter / CurrentMonthSavings).

public struct SavingsGoalsResponse: Decodable, Sendable {
    public let currency: String
    public let savingsGoals: [SavingsGoal]
}

public struct SavingsGoal: Decodable, Sendable, Identifiable {
    public let id: String
    public let name: String
    /// `one_off` (juntar un total, opcionalmente para una fecha) o `monthly` (meta que se reinicia cada mes).
    public let kind: String
    public let labelId: String?
    public let archived: Bool?

    // one_off
    public let targetAmount: Int?
    public let initialAmount: Int?
    public let targetDate: String?
    public let progress: Progress?

    // monthly
    /// `amount` (monto fijo) o `income_rate` (porcentaje del ingreso promedio).
    public let monthlyTargetType: String?
    public let monthly: Monthly?

    public var isMonthly: Bool { kind == "monthly" }
    public var isArchived: Bool { archived ?? false }

    public struct Progress: Decodable, Sendable {
        public let saved: Int
        public let target: Int
        /// Puede traer decimales (12.5).
        public let percentage: Double?
        public let targetDate: String?
        public let expectedToday: Int?
        /// `completed`, `ahead`, `on_track`, `behind`, `starting` o `nil` sin fecha meta.
        public let status: String?
        public let estimatedDate: String?
        public let requiredPerMonth: Int?

        public var fraction: Double? { target > 0 ? Double(saved) / Double(target) : nil }
    }

    public struct Monthly: Decodable, Sendable {
        public let current: Month?
        public let history: [Month]?
        public let monthsMet: Int?
        public let monthsClosed: Int?
        public let cumulativeDifference: Int?
        public let streak: Int?
        public let bestStreak: Int?
    }

    /// Un mes de una meta mensual. `remaining` y `daysLeft` solo vienen en el mes en curso.
    public struct Month: Decodable, Sendable, Identifiable {
        public let month: String
        public let target: Int
        public let saved: Int
        public let difference: Int?
        /// `met`, `missed`, `in_progress`, `partial` o `archived`. Los dos últimos no tienen veredicto.
        public let status: String
        public let remaining: Int?
        public let daysLeft: Int?

        public var id: String { month }
        public var fraction: Double? { target > 0 ? Double(saved) / Double(target) : nil }
        /// Solo `met` y `missed` cuentan como cumplido o fallado (regla del servidor).
        public var hasVerdict: Bool { status == "met" || status == "missed" }
    }
}

public struct MonthlySavingsResponse: Decodable, Sendable {
    public let currency: String
    /// `YYYY-MM`.
    public let month: String
    public let saved: Int
    public let target: Int
    public let daysLeft: Int?
    public let goals: [Goal]?
    /// Metas que cumplieron el mes pasado de las que se juzgaron. `nil` si ninguna se juzgó.
    public let lastMonth: LastMonth?

    public var fraction: Double? { target > 0 ? Double(saved) / Double(target) : nil }
    public var hasGoals: Bool { !(goals ?? []).isEmpty }

    public struct Goal: Decodable, Sendable, Identifiable {
        public let id: String
        public let name: String
        public let current: SavingsGoal.Month?
    }

    public struct LastMonth: Decodable, Sendable {
        public let month: String
        public let met: Int
        public let total: Int
    }
}
