import Charts
import SwiftUI
import WhisperMoneyKit

// Los seis bloques propios de Whisper Money, en SwiftUI, y las piezas que comparten todos los bloques.

// MARK: Piezas comunes

/// Mensaje dentro de un bloque: error, vacío o algo que la app no puede mostrar.
struct BlockMessage: View {
    let symbol: String
    let title: String
    let detail: String
    var retry: (() -> Void)?

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 20)).foregroundStyle(DS.mutedForeground)
            Text(title).font(.plex(.body).weight(.semibold))
            Text(detail).font(.plex(.callout)).foregroundStyle(DS.mutedForeground)
            if let retry { Button("Reintentar", action: retry).controlSize(.small) }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: 120, maxHeight: .infinity)
        .card()
    }
}

/// Bloque que todavía no tiene su primera respuesta.
struct BlockSkeleton: View {
    var body: some View {
        RoundedRectangle(cornerRadius: DS.cardRadius)
            .fill(DS.muted)
            .frame(maxWidth: .infinity, minHeight: 160, maxHeight: .infinity)
            .accessibilityLabel("Consultando Whisper Money…")
    }
}

private struct BlockCard<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            CardTitle(title: title, subtitle: subtitle)
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
    }
}

/// Lista que cabe en el alto del bloque o se desplaza dentro de él.
private struct BlockList<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) { content }
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

private struct BlockEmpty: View {
    let text: String

    var body: some View {
        Text(text).font(.plex(.callout)).foregroundStyle(DS.mutedForeground)
    }
}

extension SystemBlock {
    var title: String {
        switch self {
        case .netWorth: "Patrimonio"
        case .accountBalances: "Cuentas"
        case .monthlySavings: "Ahorro del mes"
        case .topCategories: "Categorías con más gasto"
        case .topLabels: "Etiquetas con más gasto"
        case .cashflow: "Flujo del mes"
        }
    }
}

// MARK: Bloques

struct NetWorthBlock: View {
    let worth: NetWorthResponse

    var body: some View {
        let breakdown = NetWorthBreakdown(worth: worth)
        let current = worth.current
        let delta = current.current - current.previous
        BlockCard(title: SystemBlock.netWorth.title, subtitle: "Últimos 12 meses") {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(Money.format(current.current, currency: current.currencyCode))
                    .font(.plex(size: 24).weight(.semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Pill(text: "\(delta >= 0 ? "+" : "")\(Money.format(delta, currency: current.currencyCode)) vs. anterior",
                     symbol: delta >= 0 ? "arrow.up.right" : "arrow.down.right", tone: delta >= 0 ? .success : .muted)
            }
            Chart {
                ForEach(breakdown.layers) { layer in
                    AreaMark(x: .value("Mes", layer.date, unit: .month),
                             yStart: .value("Desde", layer.low), yEnd: .value("Hasta", layer.high))
                        .foregroundStyle(by: .value("Cuenta", layer.series))
                        .opacity(0.8)
                }
                ForEach(breakdown.totals) { total in
                    LineMark(x: .value("Mes", total.date, unit: .month),
                             y: .value("Neto", Money.double(total.net, currency: breakdown.currency)),
                             series: .value("Serie", "Neto"))
                        .foregroundStyle(DS.chartAccountLine)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
            }
            .chartForegroundStyleScale(domain: breakdown.seriesDomain, range: breakdown.seriesColors)
            .chartLegend(.hidden)
            .chartXAxis {
                AxisMarks(values: .stride(by: .month, count: 2)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.month(.abbreviated), centered: true)
                }
            }
            .chartYAxis { compactMoneyAxis(breakdown.currency) }
            .frame(minHeight: 90, idealHeight: 240, maxHeight: .infinity)
        }
    }
}

@AxisContentBuilder
private func compactMoneyAxis(_ currency: String) -> some AxisContent {
    AxisMarks(values: .automatic(desiredCount: 4)) { value in
        AxisGridLine()
        AxisValueLabel {
            if let amount = value.as(Double.self) {
                Text(amount.formatted(.currency(code: currency).notation(.compactName)))
            }
        }
    }
}

/// Saldos de las cuentas visibles en el tablero, de todos los espacios; las tarjetas, por su uso.
struct AccountBalancesBlock: View {
    let worth: NetWorthResponse
    let cards: [CreditCardUsageResponse.Card]

    private struct Row: Identifiable {
        let id: String
        let name: String
        let bank: String?
        let symbol: String
        let amount: Int
        let currency: String
    }

    private var accounts: [Row] {
        let latest = worth.latestBalances
        return worth.evolution.accounts.values
            .filter { $0.isShownOnDashboard && !$0.isCreditCard }
            .compactMap { info in
                latest[info.id].map {
                    Row(id: info.id, name: info.name, bank: info.bank?.name,
                        symbol: info.isLiability ? "building.columns.fill" : "building.columns",
                        amount: info.isLiability ? -abs($0) : $0, currency: worth.current.currencyCode)
                }
            }
            .sorted { ($0.amount, $1.name) > ($1.amount, $0.name) }
    }

    private var visibleCards: [CreditCardUsageResponse.Card] {
        cards.filter { worth.evolution.accounts[$0.accountId]?.isShownOnDashboard ?? true }.sorted { $0.used > $1.used }
    }

    var body: some View {
        BlockCard(title: SystemBlock.accountBalances.title, subtitle: "Saldos y uso de tarjetas") {
            if accounts.isEmpty && visibleCards.isEmpty { BlockEmpty(text: "Ninguna cuenta visible en tus tableros.") }
            BlockList {
                ForEach(accounts) { row in
                    HStack(spacing: 10) {
                        IconTile(symbol: row.symbol, size: 28)
                        name(row.name, row.bank)
                        Spacer(minLength: 8)
                        Text(Money.format(row.amount, currency: row.currency)).font(.plex(.body).weight(.semibold).monospacedDigit())
                    }
                }
                ForEach(visibleCards) { card in
                    HStack(spacing: 10) {
                        IconTile(symbol: "creditcard", size: 28)
                        name(card.name, card.limit.map { "de \(Money.format($0, currency: card.currency))" })
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 4) {
                            Text("\(Money.format(card.used, currency: card.currency)) en uso")
                                .font(.plex(.body).weight(.semibold).monospacedDigit())
                            if let fraction = card.usage.fraction {
                                UsageBar(fraction: fraction, height: 4, fill: DS.chart(1)).frame(width: 110)
                            }
                        }
                    }
                }
            }
        }
    }

    private func name(_ name: String, _ detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name).lineLimit(1)
            if let detail { Text(detail).font(.plex(.caption)).foregroundStyle(DS.mutedForeground).lineLimit(1) }
        }
    }
}

struct MonthlySavingsBlock: View {
    let savings: MonthlySavingsResponse

    var body: some View {
        BlockCard(title: SystemBlock.monthlySavings.title,
                  subtitle: savings.daysLeft.map { $0 == 1 ? "Queda 1 día" : "Quedan \($0) días" } ?? "Metas mensuales") {
            if savings.hasGoals {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Money.format(savings.saved, currency: savings.currency))
                        .font(.plex(size: 24).weight(.semibold).monospacedDigit())
                    Text("de \(Money.format(savings.target, currency: savings.currency))")
                        .font(.plex(.callout).monospacedDigit())
                        .foregroundStyle(DS.mutedForeground)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                UsageBar(fraction: savings.fraction, fillIsGood: true)
                BlockList {
                    ForEach(savings.goals ?? []) { goal in
                        HStack {
                            Text(goal.name).lineLimit(1)
                            Spacer(minLength: 8)
                            if let month = goal.current {
                                Text("\(Money.format(month.saved, currency: savings.currency)) de \(Money.format(month.target, currency: savings.currency))")
                                    .monospacedDigit()
                                    .foregroundStyle(DS.mutedForeground)
                            }
                        }
                        .font(.plex(.callout))
                    }
                    if let last = savings.lastMonth {
                        BlockEmpty(text: "El mes pasado cumpliste \(last.met) de \(last.total).")
                    }
                }
            } else {
                BlockEmpty(text: "No tienes metas de ahorro mensuales.")
            }
        }
    }
}

/// Barras horizontales con monto, compartidas por categorías y etiquetas.
private struct SpendingBars: View {
    struct Item: Identifiable {
        let id: String
        let name: String
        let amount: Int
        let color: Color
    }

    let items: [Item]
    let currency: String

    var body: some View {
        let top = max(items.map(\.amount).max() ?? 0, 1)
        BlockList {
            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(item.name).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(Money.format(item.amount, currency: currency)).monospacedDigit().foregroundStyle(DS.mutedForeground)
                    }
                    .font(.plex(.callout))
                    UsageBar(fraction: Double(max(item.amount, 0)) / Double(top), height: 6, fillIsGood: true, fill: item.color)
                }
            }
        }
    }
}

/// De `get_cashflow`, que convierte monedas; `spending_by_category` las suma sin convertir.
struct TopCategoriesBlock: View {
    let cashflow: CashflowResponse
    let currency: String

    var body: some View {
        let categories = cashflow.sankey.expenseCategories.sorted { $0.amount > $1.amount }.prefix(10)
        BlockCard(title: SystemBlock.topCategories.title, subtitle: "Este mes") {
            if categories.isEmpty { BlockEmpty(text: "Sin gastos este mes.") }
            SpendingBars(items: categories.enumerated().map { index, item in
                .init(id: item.id, name: item.category.name, amount: item.amount,
                      color: LabelPalette.dot(item.category.color, index: index))
            }, currency: currency)
        }
    }
}

struct TopLabelsBlock: View {
    let labels: LabelSpendingResponse

    var body: some View {
        let sorted = labels.labels.sorted { $0.amount > $1.amount }.prefix(10)
        BlockCard(title: SystemBlock.topLabels.title, subtitle: "Últimos 30 días") {
            if sorted.isEmpty { BlockEmpty(text: "Ningún gasto con etiqueta.") }
            SpendingBars(items: sorted.enumerated().map { index, item in
                .init(id: item.id, name: item.name, amount: item.amount, color: LabelPalette.dot(item.color, index: index))
            }, currency: labels.currency)
        }
    }
}

struct CashflowBlock: View {
    let cashflow: CashflowResponse
    let currency: String

    var body: some View {
        let now = cashflow.summary.current, before = cashflow.summary.previous
        BlockCard(title: SystemBlock.cashflow.title, subtitle: "Contra el periodo anterior") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 16, alignment: .topLeading)], alignment: .leading, spacing: 16) {
                figure("Ingresos", now.income, before.income, tint: DS.success, higherIsBetter: true)
                figure("Gastos", now.expense, before.expense, tint: DS.foreground, higherIsBetter: false)
                figure("Neto", now.net, before.net, tint: DS.foreground, higherIsBetter: true)
                VStack(alignment: .leading, spacing: 6) {
                    Figure(label: "Tasa de ahorro",
                           value: now.savingsRate.map { "\($0.formatted(.number.precision(.fractionLength(1)))) %" } ?? "—")
                    UsageBar(fraction: min(max(now.savingsRate ?? 0, 0), 100) / 100, fillIsGood: true)
                }
            }
        }
    }

    private func figure(_ label: String, _ value: Int, _ previous: Int, tint: Color, higherIsBetter: Bool) -> some View {
        let delta = value - previous
        return VStack(alignment: .leading, spacing: 4) {
            Figure(label: label, value: Money.format(value, currency: currency), tint: tint)
            Group {
                if delta == 0 {
                    Text("Sin cambio").foregroundStyle(DS.mutedForeground)
                } else {
                    Label(Money.format(abs(delta), currency: currency), systemImage: delta > 0 ? "arrow.up.right" : "arrow.down.right")
                        .foregroundStyle((delta > 0) == higherIsBetter ? DS.success : DS.mutedForeground)
                }
            }
            .font(.plex(.caption).monospacedDigit())
            .help("Antes: \(Money.format(previous, currency: currency))")
        }
    }
}
