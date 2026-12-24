import Foundation

// Escrituras sobre movimientos existentes (requieren un token de lectura y escritura). Nada se
// corrige localmente: después de escribir, la app vuelve a pedir la lista a Whisper Money.

extension WhisperService {
    /// Asigna una categoría o, con `nil`, la quita.
    public func categorize(transactionID: String, categoryID: String?) async throws {
        try await write("categorize_transaction", ["transaction_id": .string(transactionID),
                                                    "category_id": categoryID.map(JSONValue.string) ?? .null])
    }

    public func label(transactionID: String, add: [String], remove: [String]) async throws {
        guard !add.isEmpty || !remove.isEmpty else { return }
        var args: [String: JSONValue] = ["transaction_id": .string(transactionID)]
        if !add.isEmpty { args["add_label_ids"] = .array(add.map(JSONValue.string)) }
        if !remove.isEmpty { args["remove_label_ids"] = .array(remove.map(JSONValue.string)) }
        try await write("label_transaction", args)
    }

    /// Notas de cualquier movimiento (también importados y partes); `nil` o vacío las borra.
    public func setNotes(transactionID: String, notes: String?) async throws {
        let text = notes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        try await write("update_transaction", ["transaction_id": .string(transactionID),
                                                "notes": text.isEmpty ? .null : .string(text)])
    }

    /// Borra el movimiento. Una parte de una división no se puede borrar sola.
    public func deleteTransaction(id: String) async throws {
        try await write("delete_transaction", ["transaction_id": .string(id)])
    }

    /// Reemplaza el movimiento por sus partes (ver `TransactionSplit`).
    public func split(transactionID: String, parts: [TransactionSplit.Part]) async throws {
        let splits: [JSONValue] = parts.map { part in
            var o: [String: JSONValue] = ["amount": .int(part.amount)]
            if let categoryID = part.categoryID { o["category_id"] = .string(categoryID) }
            if !part.labelIDs.isEmpty { o["label_ids"] = .array(part.labelIDs.map(JSONValue.string)) }
            return .object(o)
        }
        try await write("split_transaction", ["transaction_id": .string(transactionID), "splits": .array(splits)])
    }

    /// Vuelve a unir una división a partir de cualquiera de sus partes (borra las partes).
    public func mergeSplits(partID: String) async throws {
        try await write("merge_transaction_splits", ["transaction_id": .string(partID)])
    }
}

/// Reglas de `split_transaction`: de 2 a 20 partes, todas del mismo signo que el original y que sumen
/// exactamente su monto. La app pide las partes extra en positivo y la primera parte es el resto.
public enum TransactionSplit {
    public static let maxParts = 20

    public struct Part: Sendable, Equatable {
        /// Con signo, en unidades menores.
        public let amount: Int
        public let categoryID: String?
        public let labelIDs: [String]

        public init(amount: Int, categoryID: String?, labelIDs: [String] = []) {
            self.amount = amount
            self.categoryID = categoryID
            self.labelIDs = labelIDs
        }
    }

    public enum Problem: Error, Equatable, LocalizedError {
        case tooFewParts, tooManyParts, emptyPart, nothingLeft

        public var errorDescription: String? {
            switch self {
            case .tooFewParts: "Agrega al menos una parte además del resto."
            case .tooManyParts: "Whisper Money acepta hasta \(TransactionSplit.maxParts) partes."
            case .emptyPart: "Cada parte necesita un monto mayor que cero."
            case .nothingLeft: "Las partes suman el monto completo o más: no queda resto para la primera."
            }
        }
    }

    /// Las partes con signo: primero el resto (con `restCategoryID`), luego cada una de `extra`.
    /// - Parameters:
    ///   - total: monto con signo del original.
    ///   - extra: monto en positivo (unidades menores) y categoría de cada parte adicional.
    public static func parts(total: Int, restCategoryID: String?, extra: [(magnitude: Int, categoryID: String?)],
                             labelIDs: [String] = []) throws -> [Part] {
        guard !extra.isEmpty else { throw Problem.tooFewParts }
        guard extra.count + 1 <= maxParts else { throw Problem.tooManyParts }
        guard extra.allSatisfy({ $0.magnitude > 0 }) else { throw Problem.emptyPart }
        let sign = total < 0 ? -1 : 1
        let rest = abs(total) - extra.reduce(0) { $0 + $1.magnitude }
        guard rest > 0 else { throw Problem.nothingLeft }
        return [Part(amount: sign * rest, categoryID: restCategoryID, labelIDs: labelIDs)]
            + extra.map { Part(amount: sign * $0.magnitude, categoryID: $0.categoryID, labelIDs: labelIDs) }
    }
}
