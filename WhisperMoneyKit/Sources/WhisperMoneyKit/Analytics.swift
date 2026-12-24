import Foundation

// Gasto por etiqueta (`spending_by_label`) y totales agrupados (`aggregate_transactions`).

public struct LabelSpendingResponse: Decodable, Sendable {
    public let currency: String
    public let total: Int
    public let previousFrom: String?
    public let previousTo: String?
    public let labels: [Item]

    public struct Item: Decodable, Sendable, Identifiable {
        public let labelId: String
        public let name: String
        public let color: String?
        public let amount: Int
        public let previousAmount: Int?

        public var id: String { labelId }
    }
}

public struct SpacesResponse: Decodable, Sendable {
    public let spaces: [Space]

    public struct Space: Decodable, Sendable, Identifiable, Hashable {
        public let id: String
        public let name: String
        public let personal: Bool?
        public let isCurrent: Bool?

        public var isPersonal: Bool { personal ?? false }
    }
}

public struct LabelsResponse: Decodable, Sendable {
    public let labels: [Label]

    public struct Label: Decodable, Sendable, Identifiable, Hashable {
        public let id: String
        public let name: String
        public let color: String?
        /// Archivada: sigue en filtros pero no se puede asignar a nada nuevo.
        public let archived: Bool?

        public var isArchived: Bool { archived ?? false }
    }
}

/// Un grupo por periodo (o dimensión) y moneda. Los montos de monedas distintas nunca se suman.
public struct AggregateResponse: Decodable, Sendable {
    public let buckets: [Bucket]

    public struct Bucket: Decodable, Sendable {
        /// `YYYY-MM-DD`, la semana por su lunes, `YYYY-MM` o `YYYY`, según el `group_by` de periodo.
        public let period: String?
        public let currency: String
        public let sum: Int
        public let count: Int

        enum CodingKeys: String, CodingKey { case day, week, month, year, currency, sum, count }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            period = try c.decodeIfPresent(String.self, forKey: .day)
                ?? c.decodeIfPresent(String.self, forKey: .week)
                ?? c.decodeIfPresent(String.self, forKey: .month)
                ?? c.decodeIfPresent(String.self, forKey: .year)
            currency = try c.decode(String.self, forKey: .currency)
            sum = try c.decodeIfPresent(Int.self, forKey: .sum) ?? 0
            count = try c.decodeIfPresent(Int.self, forKey: .count) ?? 0
        }

        public init(period: String?, currency: String, sum: Int, count: Int) {
            self.period = period
            self.currency = currency
            self.sum = sum
            self.count = count
        }
    }
}

/// Calendario de gasto: semanas completas (lunes a domingo) que terminan en la semana de `end`.
public struct SpendingCalendar: Sendable {
    public struct Day: Sendable, Identifiable {
        public let date: String
        /// Gasto del día como número positivo (los gastos llegan en negativo).
        public let amount: Int
        public let count: Int
        /// 0…1 contra el día de más gasto. `nil` para días futuros (después de `end`).
        public let level: Double?
        public var id: String { date }
    }

    public let currency: String
    /// `weeks[semana][día]`, del lunes al domingo; la última semana es la de `end`.
    public let weeks: [[Day]]
    public let maxAmount: Int
    public let total: Int

    /// Primer día (lunes) de la cuadrícula de `weeks` semanas que termina en la semana de `end`.
    public static func start(weeks: Int, end: Date, calendar: Calendar = .current) -> Date {
        var cal = calendar
        cal.firstWeekday = 2
        let monday = cal.dateInterval(of: .weekOfYear, for: end)?.start ?? end
        return cal.date(byAdding: .day, value: -7 * (weeks - 1), to: monday) ?? monday
    }

    public init(buckets: [AggregateResponse.Bucket], currency: String, weeks: Int = 13, end: Date,
                calendar: Calendar = .current) {
        var byDay: [String: (sum: Int, count: Int)] = [:]
        for bucket in buckets where bucket.currency == currency {
            guard let day = bucket.period else { continue }
            let current = byDay[day] ?? (0, 0)
            byDay[day] = (current.sum + bucket.sum, current.count + bucket.count)
        }
        let start = Self.start(weeks: weeks, end: end, calendar: calendar)
        let last = WhisperDate.string(end, calendar: calendar)
        var spent: [(date: String, amount: Int, count: Int)] = []
        for offset in 0..<(weeks * 7) {
            let date = WhisperDate.string(calendar.date(byAdding: .day, value: offset, to: start)!, calendar: calendar)
            let entry = byDay[date] ?? (0, 0)
            spent.append((date, max(-entry.sum, 0), entry.count))
        }
        let max = spent.filter { $0.date <= last }.map(\.amount).max() ?? 0
        self.currency = currency
        self.maxAmount = max
        self.total = spent.filter { $0.date <= last }.reduce(0) { $0 + $1.amount }
        self.weeks = stride(from: 0, to: spent.count, by: 7).map { i in
            spent[i..<(i + 7)].map { d in
                Day(date: d.date, amount: d.amount, count: d.count,
                    level: d.date > last ? nil : (max > 0 ? Double(d.amount) / Double(max) : 0))
            }
        }
    }
}
