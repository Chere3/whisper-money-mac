import Charts
import SwiftUI
import WhisperMoneyKit

// Tarjetas nuevas de Flujo: gasto fijo/variable/general con lo reservado en presupuestos, gasto por
// etiqueta y el calendario de gasto diario.

/// Gasto partido por tipo de presupuesto, este periodo contra el anterior, y el margen de cada presupuesto.
struct ExpenseSplitCard: View {
    let current: CashflowResponse.Totals
    let previous: CashflowResponse.Totals
    let currency: String

    private struct Part: Identifiable {
        let id: String
        let period: String
        let amount: Double
    }

    private static let kinds: [(key: String, color: Color)] = [
        ("Fijo", DS.chart(0)), ("Variable", DS.chart(2)), ("General", DS.chart(4)),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                CardTitle(title: "Gasto por tipo", subtitle: "Fijo y variable según tus presupuestos; general es lo que ninguno sigue")
                Spacer()
                if let reserved = current.reserved, reserved != 0 {
                    Figure(label: "Reservado en presupuestos", value: Money.format(reserved, currency: currency))
                        .help("Lo asignado a presupuestos de este periodo que todavía no se gasta.")
                        .fixedSize()
                }
            }
            Chart(parts) { part in
                BarMark(x: .value("Monto", part.amount), y: .value("Periodo", part.period))
                    .foregroundStyle(by: .value("Tipo", part.id.components(separatedBy: "|")[0]))
            }
            .chartForegroundStyleScale(domain: Self.kinds.map(\.key), range: Self.kinds.map(\.color))
            .chartLegend(position: .top, alignment: .leading)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(amount.formatted(.currency(code: currency).notation(.compactName)))
                        }
                    }
                }
            }
            .frame(height: 110)
            HStack(spacing: 24) {
                figure("Fijo", current.fixedExpense, previous.fixedExpense)
                figure("Variable", current.variableExpense, previous.variableExpense)
                figure("General", current.generalExpense, previous.generalExpense)
            }
            if let budgets = current.budgets, !budgets.isEmpty {
                Divider()
                margins(budgets)
            }
        }
        .card()
    }

    private var parts: [Part] {
        func rows(_ t: CashflowResponse.Totals, _ period: String) -> [Part] {
            [("Fijo", t.fixedExpense), ("Variable", t.variableExpense), ("General", t.generalExpense)].map { kind, value in
                Part(id: "\(kind)|\(period)", period: period, amount: Money.double(value ?? 0, currency: currency))
            }
        }
        return rows(current, "Este periodo") + rows(previous, "Anterior")
    }

    private func figure(_ label: String, _ value: Int?, _ before: Int?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.plex(.subheadline)).foregroundStyle(DS.mutedForeground)
            Text(Money.format(value ?? 0, currency: currency))
                .font(.plex(size: 16).weight(.semibold).monospacedDigit())
            if let value, let before, value != before {
                let delta = value - before
                Text("\(delta > 0 ? "+" : "")\(Money.format(delta, currency: currency)) vs. anterior")
                    .font(.plex(.caption).monospacedDigit())
                    .foregroundStyle(delta > 0 ? DS.mutedForeground : DS.success)
            }
        }
    }

    /// Presupuestos del periodo del más justo al más holgado.
    private func margins(_ budgets: [CashflowResponse.BudgetLine]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Margen por presupuesto").font(.plex(.subheadline).weight(.medium))
            ForEach(budgets.sorted { $0.margin < $1.margin }) { budget in
                HStack(spacing: 8) {
                    Circle()
                        .fill(budget.isFixed ? DS.chart(0) : DS.chart(2))
                        .frame(width: 8, height: 8)
                        .help(budget.isFixed ? "Fijo" : "Variable")
                    Text(budget.name).lineLimit(1)
                    Spacer()
                    Text("\(Money.format(budget.spent, currency: currency)) de \(Money.format(budget.allocated, currency: currency))")
                        .font(.plex(.caption).monospacedDigit()).foregroundStyle(DS.mutedForeground)
                    Text(Money.format(budget.margin, currency: currency))
                        .font(.plex(.callout).weight(.semibold).monospacedDigit())
                        .foregroundStyle(budget.margin < 0 ? DS.warning : DS.foreground)
                        .frame(minWidth: 90, alignment: .trailing)
                }
            }
        }
    }
}

/// Gasto por etiqueta del periodo, cada una contra el periodo anterior.
struct LabelSpendingCard: View {
    let response: LabelSpendingResponse

    var body: some View {
        let labels = response.labels.sorted { $0.amount > $1.amount }
        VStack(alignment: .leading, spacing: 16) {
            CardTitle(title: "Gasto por etiqueta",
                      subtitle: "\(Money.format(response.total, currency: response.currency)) etiquetados · sin metas de ahorro")
            if labels.isEmpty {
                Text("Ningún gasto con etiqueta en este periodo.").foregroundStyle(DS.mutedForeground)
            } else {
                Chart(Array(labels.enumerated()), id: \.element.id) { index, item in
                    BarMark(x: .value("Monto", Money.double(item.amount, currency: response.currency)),
                            y: .value("Etiqueta", item.name))
                        .foregroundStyle(LabelPalette.dot(item.color, index: index))
                        .clipShape(.rect(cornerRadius: 5))
                        .annotation(position: .trailing, spacing: 6) {
                            annotation(item)
                        }
                }
                .chartXAxis(.hidden)
                .chartXScale(range: .plotDimension(endPadding: 150))
                .frame(height: CGFloat(labels.count) * 34)
            }
        }
        .card()
    }

    private func annotation(_ item: LabelSpendingResponse.Item) -> some View {
        HStack(spacing: 6) {
            Text(Money.format(item.amount, currency: response.currency))
                .font(.plex(.caption).monospacedDigit())
                .foregroundStyle(DS.mutedForeground)
            if let previous = item.previousAmount, previous > 0 {
                let change = Double(item.amount - previous) / Double(previous)
                Text("\(change > 0 ? "+" : "")\(change.formatted(.percent.precision(.fractionLength(0))))")
                    .font(.plex(.caption2).weight(.semibold).monospacedDigit())
                    .foregroundStyle(change > 0 ? DS.mutedForeground : DS.success)
                    .help("Periodo anterior: \(Money.format(previous, currency: response.currency))")
            }
        }
    }
}

/// Calendario de gasto: una columna por semana (lunes arriba), más intenso cuanto más se gastó.
struct SpendingCalendarCard: View {
    let calendar: SpendingCalendar
    @State private var hovered: SpendingCalendar.Day?

    private static let weekdays = ["L", "M", "M", "J", "V", "S", "D"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                CardTitle(title: "Calendario de gasto",
                          subtitle: "Últimas \(calendar.weeks.count) semanas · \(Money.format(calendar.total, currency: calendar.currency))")
                Spacer()
                Text(detail)
                    .font(.plex(.callout).monospacedDigit())
                    .foregroundStyle(DS.mutedForeground)
                    .contentTransition(.numericText())
            }
            HStack(alignment: .top, spacing: 4) {
                VStack(spacing: 4) {
                    ForEach(Array(Self.weekdays.enumerated()), id: \.offset) { _, day in
                        Text(day).font(.plex(.caption2)).foregroundStyle(DS.mutedForeground).frame(width: 14, height: 18)
                    }
                }
                ForEach(Array(calendar.weeks.enumerated()), id: \.offset) { _, week in
                    VStack(spacing: 4) {
                        ForEach(week) { day in cell(day) }
                    }
                }
            }
            HStack(spacing: 4) {
                Text("Menos").font(.plex(.caption2)).foregroundStyle(DS.mutedForeground)
                ForEach([0.0, 0.25, 0.5, 0.75, 1.0], id: \.self) { level in
                    RoundedRectangle(cornerRadius: 3).fill(color(level)).frame(width: 12, height: 12)
                }
                Text("Más").font(.plex(.caption2)).foregroundStyle(DS.mutedForeground)
            }
        }
        .card()
    }

    private var detail: String {
        guard let day = hovered else { return "Pasa el cursor por un día" }
        let count = day.count == 1 ? "1 movimiento" : "\(day.count) movimientos"
        return "\(ShortDay.text(day.date)): \(Money.format(day.amount, currency: calendar.currency)) · \(count)"
    }

    private func cell(_ day: SpendingCalendar.Day) -> some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(day.level.map(color) ?? .clear)
            .overlay {
                if hovered?.id == day.id {
                    RoundedRectangle(cornerRadius: 4).strokeBorder(DS.foreground, lineWidth: 1.5)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 18, maxHeight: 18)
            .onHover { inside in
                guard day.level != nil else { return }
                hovered = inside ? day : (hovered?.id == day.id ? nil : hovered)
            }
            .accessibilityLabel("\(ShortDay.text(day.date)): \(Money.format(day.amount, currency: calendar.currency))")
    }

    /// `muted` para días sin gasto; un solo slot de gráfica cada vez más intenso hasta el día de más gasto.
    private func color(_ level: Double) -> Color {
        level == 0 ? DS.muted : DS.chart(0).opacity(0.2 + 0.8 * level)
    }
}
