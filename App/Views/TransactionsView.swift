import SwiftUI
import WidgetKit
import WhisperMoneyKit

struct TransactionsView: View {
    let service: WhisperService

    @State private var month = WhisperDate.startOfMonth(.now)
    @State private var search = ""
    @State private var debounced = ""
    @State private var accountID: String?
    @State private var labelID: String?
    @State private var accounts: [Account] = []
    @State private var labels: [LabelsResponse.Label] = []
    @State private var categories: [WhisperMoneyKit.Category] = []
    @State private var showingNew = false
    @State private var reload = 0
    @State private var selection: Set<WhisperMoneyKit.Transaction.ID> = []
    @State private var editing: WhisperMoneyKit.Transaction?
    @State private var splitting: WhisperMoneyKit.Transaction?
    @State private var deleting: WhisperMoneyKit.Transaction?
    @State private var merging: WhisperMoneyKit.Transaction?
    @State private var actionError: String?

    private var filter: TransactionFilter {
        var f = TransactionFilter()
        f.query = debounced
        f.accountID = accountID
        f.labelIDs = labelID.map { [$0] } ?? []
        f.from = WhisperDate.string(WhisperDate.startOfMonth(month))
        f.to = WhisperDate.string(WhisperDate.endOfMonth(month))
        f.limit = 200
        return f
    }

    var body: some View {
        LiveView(key: FilterKey(filter: filter, reload: reload), load: { [filter] in
            try await service.transactions(filter)
        }) { response in
            Table(response.transactions, selection: $selection) {
                TableColumn("Fecha", value: \.date).width(90)
                TableColumn("Descripción") { tx in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            if tx.isSplitPart {
                                Image(systemName: "scissors").foregroundStyle(DS.mutedForeground).help("Parte de un movimiento dividido")
                            }
                            Text(tx.description)
                            if let notes = tx.notes, !notes.isEmpty {
                                Image(systemName: "note.text").foregroundStyle(DS.mutedForeground).help(notes)
                            }
                        }
                        if !tx.labels.isEmpty {
                            Text(tx.labels.map(\.name).joined(separator: ", "))
                                .font(.plex(.caption)).foregroundStyle(DS.mutedForeground)
                        }
                    }
                }
                TableColumn("Cuenta", value: \.account).width(min: 90, ideal: 110)
                TableColumn("Categoría") { tx in
                    Text(tx.category ?? "Sin categoría").foregroundStyle(tx.category == nil ? DS.mutedForeground : DS.foreground)
                }
                .width(min: 100, ideal: 140)
                TableColumn("Monto") { tx in
                    Text((tx.amount > 0 ? "+" : "") + Money.format(tx.amount, currency: tx.currency))
                        .monospacedDigit()
                        .foregroundStyle(tx.amount < 0 ? DS.foreground : DS.success)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .width(min: 90, ideal: 110)
            }
            .contextMenu(forSelectionType: WhisperMoneyKit.Transaction.ID.self) { ids in
                if let tx = only(ids, in: response) {
                    Button("Editar…", systemImage: "pencil") { editing = tx }
                    if tx.isSplitPart {
                        Button("Unir partes…", systemImage: "arrow.triangle.merge") { merging = tx }
                    } else {
                        Button("Dividir…", systemImage: "scissors") { splitting = tx }
                        Divider()
                        Button("Eliminar…", systemImage: "trash", role: .destructive) { deleting = tx }
                    }
                }
            } primaryAction: { ids in
                editing = only(ids, in: response)
            }
            .overlay {
                if response.transactions.isEmpty {
                    ContentUnavailableView.search
                }
            }
            .safeAreaInset(edge: .top) {
                if response.count >= filter.limit {
                    Text("Se muestran los primeros \(filter.limit). Filtra por cuenta o texto para ver el resto.")
                        .font(.plex(.caption)).foregroundStyle(DS.warning).padding(.top, 4)
                }
            }
        }
        .searchable(text: $search, prompt: "Descripción, comercio…")
        .task(id: search) {
            try? await Task.sleep(for: .milliseconds(350))
            if !Task.isCancelled { debounced = search }
        }
        .task {
            async let a = try? service.accounts().accounts
            async let l = try? service.labels().labels
            async let c = try? service.categories().categories
            accounts = await a ?? []
            labels = (await l ?? []).sorted { ($0.isArchived ? 1 : 0, $0.name) < ($1.isArchived ? 1 : 0, $1.name) }
            categories = (await c ?? []).sorted { $0.name < $1.name }
        }
        .toolbar {
            ToolbarItemGroup {
                MonthStepper(month: $month)
                Picker("Cuenta", selection: $accountID) {
                    Text("Todas las cuentas").tag(String?.none)
                    ForEach(accounts) { Text($0.name).tag(Optional($0.id)) }
                }
                .frame(width: 170)
                if !labels.isEmpty {
                    Picker("Etiqueta", selection: $labelID) {
                        Text("Todas las etiquetas").tag(String?.none)
                        ForEach(labels) { label in
                            Text(label.isArchived ? "\(label.name) (archivada)" : label.name).tag(Optional(label.id))
                        }
                    }
                    .frame(width: 170)
                }
                Button { showingNew = true } label: { Label("Nuevo movimiento", systemImage: "plus") }
                    .keyboardShortcut("n", modifiers: .command)
                    .disabled(accounts.isEmpty)
            }
        }
        .sheet(isPresented: $showingNew) {
            NewTransactionView(service: service, accounts: accounts, onSaved: changed)
        }
        .sheet(item: $editing) { tx in
            TransactionEditView(service: service, transaction: tx, categories: categories, labels: labels, onSaved: changed)
        }
        .sheet(item: $splitting) { tx in
            SplitTransactionView(service: service, transaction: tx, categories: categories, onSaved: changed)
        }
        .confirmationDialog("¿Eliminar «\(deleting?.description ?? "")»?", isPresented: present($deleting),
                            titleVisibility: .visible, presenting: deleting) { tx in
            Button("Eliminar", role: .destructive) { run { try await service.deleteTransaction(id: tx.id) } }
        } message: { tx in
            Text(tx.isManual ? "Se borra de Whisper Money." : "Viene del banco: se borra de Whisper Money y la siguiente sincronización no lo vuelve a traer.")
        }
        .confirmationDialog("¿Unir las partes de «\(merging?.description ?? "")»?", isPresented: present($merging),
                            titleVisibility: .visible, presenting: merging) { tx in
            Button("Unir partes") { run { try await service.mergeSplits(partID: tx.id) } }
        } message: { _ in
            Text("Vuelve el movimiento original y se borran las partes con sus categorías, etiquetas y notas.")
        }
        .alert("Whisper Money no aceptó el cambio", isPresented: present($actionError)) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
    }

    /// El movimiento si la selección del menú es exactamente uno.
    private func only(_ ids: Set<WhisperMoneyKit.Transaction.ID>, in response: TransactionsResponse) -> WhisperMoneyKit.Transaction? {
        guard ids.count == 1, let id = ids.first else { return nil }
        return response.transactions.first { $0.id == id }
    }

    /// Tras cualquier escritura: se vuelve a pedir la lista (nada se corrige localmente).
    private func changed() {
        selection = []
        reload += 1
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func run(_ write: @escaping () async throws -> Void) {
        Task {
            do {
                try await write()
            } catch {
                actionError = error.localizedDescription
            }
            changed()
        }
    }

    private func present<T>(_ item: Binding<T?>) -> Binding<Bool> {
        Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
    }

    private struct FilterKey: Hashable {
        let filter: TransactionFilter
        let reload: Int
    }
}

struct NewTransactionView: View {
    let service: WhisperService
    let accounts: [Account]
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var accountID = ""
    @State private var description = ""
    @State private var amount: Decimal?
    @State private var isExpense = true
    @State private var date = Date.now
    @State private var categoryID: String?
    @State private var notes = ""
    @State private var categories: [WhisperMoneyKit.Category] = []
    @State private var saving = false
    @State private var error: String?

    private var currency: String {
        accounts.first(where: { $0.id == accountID })?.currency ?? "MXN"
    }

    var body: some View {
        Form {
            Picker("Cuenta", selection: $accountID) {
                ForEach(accounts) { Text($0.name).tag($0.id) }
            }
            TextField("Descripción", text: $description)
            Picker("Tipo", selection: $isExpense) {
                Text("Gasto").tag(true)
                Text("Ingreso").tag(false)
            }
            .pickerStyle(.segmented)
            TextField("Monto (\(currency))", value: $amount, format: .number.precision(.fractionLength(0...Money.exponent(for: currency))))
            DatePicker("Fecha", selection: $date, displayedComponents: .date)
            Picker("Categoría", selection: $categoryID) {
                Text("Sin categoría").tag(String?.none)
                ForEach(categories.filter { $0.id != nil }, id: \.id) { Text($0.name).tag($0.id) }
            }
            TextField("Notas", text: $notes, axis: .vertical)
            Text("Whisper Money no deduplica: registra aquí solo lo que el banco no va a sincronizar.")
                .font(.plex(.caption)).foregroundStyle(DS.mutedForeground)
            if let error { Text(error).foregroundStyle(DS.destructive) }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Guardar") { Task { await save() } }
                    .disabled(saving || accountID.isEmpty || description.isEmpty || (amount ?? 0) <= 0)
            }
        }
        .task {
            if accountID.isEmpty { accountID = accounts.first?.id ?? "" }
            categories = ((try? await service.categories().categories) ?? []).sorted { $0.name < $1.name }
        }
    }

    private func save() async {
        guard let amount else { return }
        saving = true
        defer { saving = false }
        let minor = Money.minor(fromMajor: amount, currency: currency)
        let new = NewTransaction(accountID: accountID, description: description,
                                 amount: isExpense ? -minor : minor, date: WhisperDate.string(date),
                                 categoryID: categoryID, notes: notes)
        do {
            try await service.createTransaction(new)
            onSaved()
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
