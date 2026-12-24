import Charts
import SwiftUI
import WhisperMoneyKit

struct CashflowView: View {
    let service: WhisperService
    @State private var month = WhisperDate.startOfMonth(.now)

    struct Snapshot {
        let month: CashflowResponse
        let trend: [CashflowResponse.TrendPoint]
        /// Moneda base de la cuenta (el cashflow no la trae; `list_budgets` sí).
        let currency: String
        let labels: LabelSpendingResponse
        let calendar: SpendingCalendar
    }

    var body: some View {
        LiveView(key: month, load: { [month] in try await load(month) }) { snapshot in
            CashflowContent(snapshot: snapshot, month: month, service: service)
        }
        .toolbar { ToolbarItem { MonthStepper(month: $month) } }
    }

    private func load(_ month: Date) async throws -> Snapshot {
        let end = WhisperDate.endOfMonth(month)
        let sixBack = Calendar.current.date(byAdding: .month, value: -5, to: month) ?? month
        async let current = service.cashflow(from: WhisperDate.string(month), to: WhisperDate.string(end))
        async let history = service.cashflow(from: WhisperDate.string(sixBack), to: WhisperDate.string(end))
        async let base = service.budgets()
        async let labels = service.spendingByLabel(from: WhisperDate.string(month), to: WhisperDate.string(end))
        // Calendario: 13 semanas hasta el fin del mes elegido (o hoy, si es el mes en curso).
        let calendarEnd = min(end, Date.now)
        let calendarStart = SpendingCalendar.start(weeks: 13, end: calendarEnd)
        async let days = service.aggregate(from: WhisperDate.string(calendarStart), to: WhisperDate.string(calendarEnd),
                                           groupBy: ["day"], types: ["expense"])
        let currency = try await base.currency
        return try await Snapshot(month: current, trend: history.trend.data, currency: currency, labels: labels,
                                  calendar: SpendingCalendar(buckets: days.buckets, currency: currency, end: calendarEnd))
    }
}

struct CashflowContent: View {
    let snapshot: CashflowView.Snapshot
    let month: Date
    let service: WhisperService

    private var currency: String { snapshot.currency }

    var body: some View {
        let s = snapshot.month.summary
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 16)], spacing: 16) {
                    StatCard(title: "Ingresos", value: s.current.income, previous: s.previous.income,
                             currency: currency, tint: DS.success, higherIsBetter: true)
                    StatCard(title: "Gastos", value: s.current.expense, previous: s.previous.expense,
                             currency: currency, tint: DS.foreground, higherIsBetter: false)
                    StatCard(title: "Neto", value: s.current.net, previous: s.previous.net,
                             currency: currency, tint: DS.foreground, higherIsBetter: true)
                    savingsRate(s)
                }
                if s.current.hasExpenseSplit {
                    ExpenseSplitCard(current: s.current, previous: s.previous, currency: currency)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 380), spacing: 16, alignment: .top)], spacing: 16) {
                    expenses(snapshot.month.sankey.expenseCategories)
                    trend(snapshot.trend)
                    LabelSpendingCard(response: snapshot.labels)
                    SpendingCalendarCard(calendar: snapshot.calendar)
                }
            }
            .padding(24)
        }
        .pageBackground()
    }

    private func savingsRate(_ s: CashflowResponse.Summary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Figure(label: "Tasa de ahorro",
                   value: s.current.savingsRate.map { "\($0.formatted(.number.precision(.fractionLength(1)))) %" } ?? "—")
            UsageBar(fraction: min(max(s.current.savingsRate ?? 0, 0), 100) / 100, fillIsGood: true)
            Spacer(minLength: 0)
        }
        .card(.small)
    }

    private func expenses(_ categories: [CategoryAmount]) -> some View {
        let sorted = categories.sorted { $0.amount > $1.amount }
        return VStack(alignment: .leading, spacing: 16) {
            CardTitle(title: "Gasto por categoría", subtitle: month.formatted(.dateTime.month(.wide).year()).capitalized)
            Chart(Array(sorted.enumerated()), id: \.element.id) { index, item in
                BarMark(x: .value("Monto", Money.double(item.amount, currency: currency)),
                        y: .value("Categoría", item.category.name))
                    .foregroundStyle(LabelPalette.dot(item.category.color, index: index))
                    .clipShape(.rect(cornerRadius: 5))
                    .annotation(position: .trailing, spacing: 6) {
                        Text(Money.format(item.amount, currency: currency))
                            .font(.plex(.caption).monospacedDigit())
                            .foregroundStyle(DS.mutedForeground)
                    }
            }
            .chartXAxis(.hidden)
            .chartXScale(range: .plotDimension(endPadding: 90))
            .frame(height: CGFloat(max(sorted.count, 1)) * 34)
            let withChildren = sorted.filter(\.hasChildren)
            if !withChildren.isEmpty {
                Divider()
                ForEach(withChildren) { item in
                    if let id = item.categoryId {
                        NavigationLink {
                            SubcategoryView(service: service, parent: item.category, parentID: id, month: month, currency: currency)
                        } label: {
                            HStack {
                                Text("Desglose de \(item.category.name)")
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(DS.mutedForeground)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .font(.plex(.callout))
                    }
                }
            }
        }
        .card()
    }

    private func trend(_ points: [CashflowResponse.TrendPoint]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            CardTitle(title: "Últimos 6 meses", subtitle: "Ingresos contra gastos")
            Chart(points) { p in
                BarMark(x: .value("Mes", monthLabel(p.month)), y: .value("Monto", Money.double(p.income, currency: currency)))
                    .foregroundStyle(by: .value("Tipo", "Ingresos"))
                    .position(by: .value("Tipo", "Ingresos"))
                    .clipShape(.rect(cornerRadius: 4))
                BarMark(x: .value("Mes", monthLabel(p.month)), y: .value("Monto", Money.double(p.expense, currency: currency)))
                    .foregroundStyle(by: .value("Tipo", "Gastos"))
                    .position(by: .value("Tipo", "Gastos"))
                    .clipShape(.rect(cornerRadius: 4))
            }
            .chartForegroundStyleScale(["Ingresos": DS.chartIncome, "Gastos": DS.chartExpense])
            .chartLegend(position: .top, alignment: .leading)
            .chartYAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(amount.formatted(.currency(code: currency).notation(.compactName)))
                        }
                    }
                }
            }
            .frame(height: 240)
        }
        .card()
    }

    /// "2026-04" → "abr".
    private func monthLabel(_ raw: String) -> String {
        WhisperDate.date(raw).map { $0.formatted(.dateTime.month(.abbreviated)) } ?? raw
    }
}

private struct StatCard: View {
    let title: String
    let value: Int
    let previous: Int
    let currency: String
    let tint: Color
    let higherIsBetter: Bool

    var body: some View {
        let delta = value - previous
        let good = (delta >= 0) == higherIsBetter
        VStack(alignment: .leading, spacing: 10) {
            Figure(label: title, value: Money.format(value, currency: currency), tint: tint)
            if delta != 0 {
                Pill(text: "\(delta > 0 ? "+" : "")\(Money.format(delta, currency: currency))",
                     symbol: delta > 0 ? "arrow.up.right" : "arrow.down.right",
                     tone: good ? .success : .muted)
                    .help("Contra el periodo anterior: \(Money.format(previous, currency: currency))")
            } else {
                Text("Igual que el periodo anterior").font(.plex(.caption)).foregroundStyle(DS.mutedForeground)
            }
            Spacer(minLength: 0)
        }
        .card(.small)
    }
}

private struct SubcategoryView: View {
    let service: WhisperService
    let parent: WhisperMoneyKit.Category
    let parentID: String
    let month: Date
    let currency: String

    var body: some View {
        LiveView(load: {
            try await service.spending(from: WhisperDate.string(month),
                                       to: WhisperDate.string(WhisperDate.endOfMonth(month)),
                                       parentCategoryID: parentID)
        }) { response in
            List(response.categories.sorted { $0.amount > $1.amount }) { item in
                HStack {
                    Text(item.category.name)
                    Spacer()
                    Text(Money.format(item.amount, currency: currency)).monospacedDigit()
                }
            }
        }
        .navigationTitle(parent.name)
    }
}


#if DEBUG
extension PreviewData {
    static var cashflowSnapshot: CashflowView.Snapshot {
        .init(month: cashflow, trend: cashflow.trend.data, currency: "MXN", labels: labelSpending,
              calendar: SpendingCalendar(buckets: dailySpending.buckets, currency: "MXN", end: .now))
    }
}

#Preview("Flujo") {
    NavigationStack {
        CashflowContent(snapshot: PreviewData.cashflowSnapshot,
                        month: WhisperDate.date("2026-09-01")!,
                        service: WhisperService(credentials: Credentials(endpoint: URL(string: "https://example.invalid/mcp")!, token: "preview")))
            .navigationTitle("Flujo")
    }
    .frame(width: 1080, height: 720)
}

#Preview("Flujo, ancho mínimo") {
    NavigationStack {
        CashflowContent(snapshot: PreviewData.cashflowSnapshot,
                        month: WhisperDate.date("2026-09-01")!,
                        service: WhisperService(credentials: Credentials(endpoint: URL(string: "https://example.invalid/mcp")!, token: "preview")))
    }
    .frame(width: 630, height: 720)
}
#endif
