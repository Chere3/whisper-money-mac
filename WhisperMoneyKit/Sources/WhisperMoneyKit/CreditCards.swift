import Foundation

// Tarjetas de crédito. Whisper Money ya no les lleva saldo: en `get_net_worth` su valor quedó congelado.
// Lo vigente es su *uso* (`credit_card_usage`) y el estado de cuenta estimado (`credit_card_statement`),
// que llegan en cada fila de `list_accounts` y, con la serie diaria, en `get_credit_card_usage`.
// Todo opcional: el servidor manda `null` mientras la tarjeta no tiene límite o fechas de corte.

/// Fechas de corte y límite tal como las capturó el usuario (un ciclo; los siguientes se repiten).
public struct CreditCardDetail: Decodable, Sendable, Hashable {
    public let statementClosingDate: String?
    public let paymentDueDate: String?
    /// `monthly` o `weekly`.
    public let statementFrequency: String?
    public let creditLimit: Int?
}

/// Estimación del siguiente cargo. No es un movimiento: se recalcula con cada compra y pago.
public struct CreditCardStatement: Decodable, Sendable, Hashable {
    public struct NextPayment: Decodable, Sendable, Hashable {
        public let periodFrom: String?
        public let closingDate: String?
        public let dueDate: String?
        public let amount: Int
        /// `false`: el ciclo sigue abierto y el monto todavía puede crecer.
        public let isFinal: Bool?
        public let paid: Int?

        /// Lo que falta pagar de este corte (nunca negativo).
        public var remaining: Int { max(amount - (paid ?? 0), 0) }
    }

    public struct Cycle: Decodable, Sendable, Hashable {
        public let periodFrom: String?
        public let closingDate: String?
        public let dueDate: String?
        public let amount: Int
    }

    public struct Payment: Decodable, Sendable, Hashable {
        public let transactionId: String?
        public let date: String
        public let amount: Int
        public let dueDate: String?
    }

    public struct Previous: Decodable, Sendable, Hashable {
        public let closingDate: String?
        public let dueDate: String?
        public let purchases: Int?
        public let paid: Int?
        public let pending: Int?
    }

    public let nextPayment: NextPayment?
    public let currentCycle: Cycle?
    public let payments: [Payment]?
    public let previousStatement: Previous?
}

/// Cuánto de la tarjeta está en uso: lo que falta por cargar desde `periodFrom`, menos los pagos.
public struct CreditCardUsage: Decodable, Sendable, Hashable {
    /// `nil` mientras la tarjeta no tiene límite capturado.
    public let limit: Int?
    public let used: Int
    /// `limit - used`; negativo = excedida. `nil` sin límite.
    public let available: Int?
    public let periodFrom: String?
    public let periodTo: String?

    /// Fracción usada del límite (1.0 = 100 %, puede pasar de 1). `nil` sin límite.
    public var fraction: Double? {
        guard let limit, limit > 0 else { return nil }
        return Double(used) / Double(limit)
    }

    public var isOverLimit: Bool { (available ?? 0) < 0 }
}

// MARK: get_credit_card_usage

public struct CreditCardUsageResponse: Decodable, Sendable {
    public let creditCards: [Card]

    public struct Card: Decodable, Sendable, Identifiable {
        public let accountId: String
        public let name: String
        public let currency: String
        public let limit: Int?
        public let used: Int
        public let available: Int?
        public let periodFrom: String?
        public let periodTo: String?
        public let daily: [Day]?

        public var id: String { accountId }

        public var usage: CreditCardUsage {
            CreditCardUsage(limit: limit, used: used, available: available, periodFrom: periodFrom, periodTo: periodTo)
        }
    }

    public struct Day: Decodable, Sendable, Identifiable {
        public let date: String
        public let used: Int
        public var id: String { date }
    }
}
