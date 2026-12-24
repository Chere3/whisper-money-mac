import SwiftUI
import WhisperMoneyKit

/// Editar un movimiento: categoría, etiquetas y notas (se pueden cambiar en cualquier movimiento,
/// también importados y partes de una división). Solo se mandan los cambios.
struct TransactionEditView: View {
    let service: WhisperService
    let transaction: WhisperMoneyKit.Transaction
    let categories: [WhisperMoneyKit.Category]
    let labels: [LabelsResponse.Label]
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var categoryID: String?
    @State private var labelIDs: Set<String> = []
    @State private var notes = ""
    @State private var saving = false
    @State private var error: String?

    private var originalLabels: Set<String> { Set(transaction.labels.map(\.id)) }

    /// Etiquetas activas, más las archivadas que el movimiento ya trae (no se pueden asignar nuevas).
    private var choosableLabels: [LabelsResponse.Label] {
        labels.filter { !$0.isArchived || originalLabels.contains($0.id) }
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Descripción", value: transaction.description)
                LabeledContent("Monto", value: Money.format(transaction.amount, currency: transaction.currency))
                LabeledContent("Fecha", value: ShortDay.text(transaction.date, withYear: true))
                LabeledContent("Cuenta", value: transaction.account)
                if transaction.isSplitPart {
                    Text("Es una parte de un movimiento dividido.").font(.plex(.caption)).foregroundStyle(DS.mutedForeground)
                }
            }
            Section {
                Picker("Categoría", selection: $categoryID) {
                    Text("Sin categoría").tag(String?.none)
                    ForEach(categories.filter { $0.id != nil }, id: \.id) { Text($0.name).tag($0.id) }
                }
                TextField("Notas", text: $notes, axis: .vertical)
                    .lineLimit(2...5)
            }
            if !choosableLabels.isEmpty {
                Section("Etiquetas") {
                    ForEach(choosableLabels) { label in
                        Toggle(isOn: binding(for: label.id)) {
                            HStack(spacing: 6) {
                                Circle().fill(LabelPalette.dot(label.color)).frame(width: 8, height: 8)
                                Text(label.name)
                                if label.isArchived {
                                    Text("archivada").font(.plex(.caption)).foregroundStyle(DS.mutedForeground)
                                }
                            }
                        }
                        .disabled(label.isArchived && !labelIDs.contains(label.id))
                    }
                }
            }
            if let error { Text(error).foregroundStyle(DS.destructive) }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .frame(minHeight: 420)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Guardar") { Task { await save() } }
                    .disabled(saving || !hasChanges)
            }
        }
        .onAppear {
            categoryID = transaction.categoryId
            labelIDs = originalLabels
            notes = transaction.notes ?? ""
        }
    }

    private var hasChanges: Bool {
        categoryID != transaction.categoryId || labelIDs != originalLabels || notes != (transaction.notes ?? "")
    }

    private func binding(for id: String) -> Binding<Bool> {
        Binding(get: { labelIDs.contains(id) },
                set: { on in if on { labelIDs.insert(id) } else { labelIDs.remove(id) } })
    }

    private func save() async {
        saving = true
        defer { saving = false }
        do {
            if categoryID != transaction.categoryId {
                try await service.categorize(transactionID: transaction.id, categoryID: categoryID)
            }
            if labelIDs != originalLabels {
                try await service.label(transactionID: transaction.id,
                                        add: labelIDs.subtracting(originalLabels).sorted(),
                                        remove: originalLabels.subtracting(labelIDs).sorted())
            }
            if notes != (transaction.notes ?? "") {
                try await service.setNotes(transactionID: transaction.id, notes: notes)
            }
            onSaved()
            dismiss()
        } catch {
            // Lo que alcanzó a guardarse ya está en Whisper Money: la lista se vuelve a pedir igual.
            onSaved()
            self.error = error.localizedDescription
        }
    }
}

/// Dividir un movimiento en partes con su propia categoría. La primera parte es el resto, así la
/// suma siempre cuadra con el original. Las etiquetas del original se copian a cada parte.
struct SplitTransactionView: View {
    let service: WhisperService
    let transaction: WhisperMoneyKit.Transaction
    let categories: [WhisperMoneyKit.Category]
    let onSaved: () -> Void

    private struct Draft: Identifiable {
        let id = UUID()
        var amount: Decimal?
        var categoryID: String?
    }

    @Environment(\.dismiss) private var dismiss
    @State private var restCategoryID: String?
    @State private var drafts: [Draft] = [Draft()]
    @State private var saving = false
    @State private var error: String?

    private var currency: String { transaction.currency }

    private var result: Result<[TransactionSplit.Part], TransactionSplit.Problem> {
        let extra = drafts.map { draft in
            (magnitude: Money.minor(fromMajor: draft.amount ?? 0, currency: currency), categoryID: draft.categoryID)
        }
        do {
            return .success(try TransactionSplit.parts(total: transaction.amount, restCategoryID: restCategoryID,
                                                       extra: extra, labelIDs: transaction.labels.map(\.id)))
        } catch let problem as TransactionSplit.Problem {
            return .failure(problem)
        } catch {
            return .failure(.emptyPart)
        }
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Movimiento", value: transaction.description)
                LabeledContent("Monto original", value: Money.format(transaction.amount, currency: currency))
            }
            Section("Partes") {
                HStack {
                    categoryPicker($restCategoryID)
                    Spacer()
                    Text(restText).monospacedDigit().foregroundStyle(DS.mutedForeground)
                }
                ForEach($drafts) { $draft in
                    HStack {
                        categoryPicker($draft.categoryID)
                        TextField("Monto", value: $draft.amount,
                                  format: .number.precision(.fractionLength(0...Money.exponent(for: currency))))
                            .multilineTextAlignment(.trailing)
                            .frame(width: 110)
                        Button {
                            drafts.removeAll { $0.id == draft.id }
                        } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless)
                        .disabled(drafts.count == 1)
                    }
                }
                Button("Agregar parte", systemImage: "plus") { drafts.append(Draft()) }
                    .disabled(drafts.count + 1 >= TransactionSplit.maxParts)
            }
            Text("Whisper Money reemplaza el movimiento por sus partes. Para deshacerlo usa «Unir partes» en cualquiera de ellas.")
                .font(.plex(.caption)).foregroundStyle(DS.mutedForeground)
            if case .failure(let problem) = result, drafts.contains(where: { $0.amount != nil }) {
                Text(problem.localizedDescription).foregroundStyle(DS.warning)
            }
            if let error { Text(error).foregroundStyle(DS.destructive) }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .frame(minHeight: 380)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Dividir") { Task { await save() } }
                    .disabled(saving || (try? result.get()) == nil)
            }
        }
        .onAppear { restCategoryID = transaction.categoryId }
    }

    /// Lo que queda para la primera parte.
    private var restText: String {
        let extra = drafts.reduce(0) { $0 + Money.minor(fromMajor: $1.amount ?? 0, currency: currency) }
        let rest = abs(transaction.amount) - extra
        return "Resto: \(Money.format(transaction.amount < 0 ? -rest : rest, currency: currency))"
    }

    private func categoryPicker(_ selection: Binding<String?>) -> some View {
        Picker("Categoría", selection: selection) {
            Text("Sin categoría").tag(String?.none)
            ForEach(categories.filter { $0.id != nil }, id: \.id) { Text($0.name).tag($0.id) }
        }
        .labelsHidden()
        .frame(maxWidth: 220)
    }

    private func save() async {
        guard case .success(let parts) = result else { return }
        saving = true
        defer { saving = false }
        do {
            try await service.split(transactionID: transaction.id, parts: parts)
            onSaved()
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
