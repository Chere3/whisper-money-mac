import SwiftUI
import WisprKit

/// Ahorro: el mes en curso de las metas mensuales (`get_monthly_savings`) y cada meta con su avance
/// (`list_savings_goals`). Las aportaciones son los movimientos con la etiqueta de la meta.
struct SavingsView: View {
    let service: WisprService

    struct Snapshot {
        let goals: SavingsGoalsResponse
        let month: MonthlySavingsResponse
    }

    var body: some View {
        LiveView(load: load) { snapshot in
            if snapshot.goals.savingsGoals.isEmpty {
                ContentUnavailableView("Sin metas de ahorro", systemImage: "banknote",
                                       description: Text("Crea una meta en Wispr y aparecerá aquí."))
            } else {
                SavingsContent(snapshot: snapshot)
            }
        }
    }

    private func load() async throws -> Snapshot {
        async let goals = service.savingsGoals()
        async let month = service.monthlySavings()
        return try await Snapshot(goals: goals, month: month)
    }
}

struct SavingsContent: View {
    let snapshot: SavingsView.Snapshot

    private var active: [SavingsGoal] { snapshot.goals.savingsGoals.filter { !$0.isArchived } }
    private var archived: [SavingsGoal] { snapshot.goals.savingsGoals.filter(\.isArchived) }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if snapshot.month.hasGoals {
                    thisMonth(snapshot.month)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 380), spacing: 16, alignment: .top)], spacing: 16) {
                    ForEach(active) { goal in
                        SavingsGoalTile(goal: goal, currency: snapshot.goals.currency)
                    }
                }
                if !archived.isEmpty {
                    archivedList
                }
            }
            .padding(24)
        }
        .pageBackground(.green)
    }

    private func thisMonth(_ m: MonthlySavingsResponse) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                CardTitle(title: "Ahorro de este mes", subtitle: monthName(m.month))
                Spacer()
                if let last = m.lastMonth {
                    Pill(text: "Mes pasado: \(last.met) de \(last.total) \(last.total == 1 ? "meta cumplida" : "metas cumplidas")",
                         symbol: last.met == last.total ? "checkmark.seal.fill" : "seal",
                         tint: last.met == last.total ? .green : .orange)
                }
            }
            HStack(alignment: .top, spacing: 32) {
                Figure(label: "Ahorrado", value: Money.format(m.saved, currency: m.currency),
                       size: .system(.largeTitle, design: .rounded))
                Figure(label: "Meta del mes", value: Money.format(m.target, currency: m.currency))
                Figure(label: "Falta", value: Money.format(max(m.target - m.saved, 0), currency: m.currency))
                if let days = m.daysLeft {
                    Figure(label: "Quedan", value: "\(days) \(days == 1 ? "día" : "días")")
                }
            }
            UsageBar(fraction: m.fraction, height: 10, fillIsGood: true)
        }
        .card()
    }

    private var archivedList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Archivadas").font(.headline)
            ForEach(archived) { goal in
                HStack {
                    Text(goal.name)
                    Spacer()
                    if let p = goal.progress {
                        Text("\(Money.format(p.saved, currency: snapshot.goals.currency)) de \(Money.format(p.target, currency: snapshot.goals.currency))")
                            .monospacedDigit()
                    }
                }
                .foregroundStyle(.secondary)
            }
        }
        .card()
    }

    private func monthName(_ raw: String) -> String {
        guard let text = WisprDate.date(raw)?.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "es_MX"))) else { return raw }
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}

/// Una meta: única (avance hacia un total) o mensual (mes en curso e historial).
struct SavingsGoalTile: View {
    let goal: SavingsGoal
    let currency: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: goal.isMonthly ? "calendar.badge.clock" : "flag.checkered")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(Color.green.gradient, in: .rect(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 1) {
                    Text(goal.name).font(.headline)
                    Text(goal.isMonthly ? "Meta mensual" : "Meta única").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if let pill = statusPill { pill }
            }
            if goal.isMonthly {
                monthlyBody
            } else if let progress = goal.progress {
                oneOffBody(progress)
            }
        }
        .card()
    }

    private var statusPill: Pill? {
        let status = goal.isMonthly ? goal.monthly?.current?.status : goal.progress?.status
        return switch status {
        case "completed": Pill(text: "Completada", symbol: "checkmark.circle.fill", tint: .green)
        case "ahead": Pill(text: "Adelantada", symbol: "hare.fill", tint: .green)
        case "on_track": Pill(text: "A tiempo", tint: .blue)
        case "behind": Pill(text: "Atrasada", symbol: "tortoise.fill", tint: .orange)
        case "starting": Pill(text: "Empezando", tint: .secondary)
        case "in_progress": Pill(text: "En curso", tint: .blue)
        case "met": Pill(text: "Cumplida", symbol: "checkmark.circle.fill", tint: .green)
        case "missed": Pill(text: "No cumplida", tint: .red)
        default: nil
        }
    }

    private func oneOffBody(_ p: SavingsGoal.Progress) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(money(p.saved)).font(.system(.title2, design: .rounded).weight(.semibold).monospacedDigit())
                Text("de \(money(p.target))").foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                Text(BudgetPeriod.percentText(p.fraction)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
            UsageBar(fraction: p.fraction, fillIsGood: true)
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                if let date = p.targetDate {
                    row("Fecha meta", ShortDay.text(date, withYear: true))
                }
                if let expected = p.expectedToday, p.status != "completed" {
                    row("Esperado a hoy", money(expected))
                }
                if let perMonth = p.requiredPerMonth, perMonth > 0, p.status != "completed" {
                    row("Hace falta al mes", money(perMonth))
                }
                if let estimated = p.estimatedDate, p.status != "completed" {
                    row("A este ritmo", "la alcanzas el \(ShortDay.text(estimated, withYear: true))")
                }
            }
            .font(.subheadline)
        }
    }

    @ViewBuilder
    private var monthlyBody: some View {
        if let monthly = goal.monthly {
            VStack(alignment: .leading, spacing: 10) {
                if let current = monthly.current {
                    HStack(alignment: .firstTextBaseline) {
                        Text(money(current.saved)).font(.system(.title2, design: .rounded).weight(.semibold).monospacedDigit())
                        Text("de \(money(current.target)) este mes").foregroundStyle(.secondary).monospacedDigit()
                        Spacer()
                        if let days = current.daysLeft {
                            Text("quedan \(days) \(days == 1 ? "día" : "días")").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    UsageBar(fraction: current.fraction, fillIsGood: true)
                }
                if let history = monthly.history, !history.isEmpty {
                    MonthStrip(months: history.suffix(12), currency: currency)
                }
                HStack(spacing: 16) {
                    if let met = monthly.monthsMet, let closed = monthly.monthsClosed, closed > 0 {
                        Label("\(met) de \(closed) meses cumplidos", systemImage: "checkmark.seal")
                    }
                    if let streak = monthly.streak, streak > 0 {
                        Label("racha de \(streak)", systemImage: "flame")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text(value).monospacedDigit()
        }
    }

    private func money(_ minor: Int) -> String { Money.format(minor, currency: currency) }
}

/// Un cuadro por mes: verde cumplido, rojo fallado, azul en curso, gris sin veredicto.
private struct MonthStrip: View {
    let months: ArraySlice<SavingsGoal.Month>
    let currency: String

    var body: some View {
        HStack(spacing: 4) {
            ForEach(months) { month in
                RoundedRectangle(cornerRadius: 4)
                    .fill(color(month.status).gradient)
                    .frame(width: 18, height: 18)
                    .help("\(label(month.month)): \(Money.format(month.saved, currency: currency)) de \(Money.format(month.target, currency: currency)) · \(statusText(month.status))")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Historial: \(months.filter { $0.status == "met" }.count) meses cumplidos")
    }

    private func color(_ status: String) -> Color {
        switch status {
        case "met": .green
        case "missed": .red
        case "in_progress": .blue
        default: .gray.opacity(0.5)
        }
    }

    private func statusText(_ status: String) -> String {
        switch status {
        case "met": "cumplida"
        case "missed": "no cumplida"
        case "in_progress": "en curso"
        case "partial": "mes parcial, sin veredicto"
        case "archived": "archivada, sin veredicto"
        default: status
        }
    }

    private func label(_ raw: String) -> String {
        WisprDate.date(raw).map { $0.formatted(.dateTime.month(.abbreviated).year().locale(Locale(identifier: "es_MX"))) } ?? raw
    }
}

#if DEBUG
#Preview("Ahorro") {
    NavigationStack {
        SavingsContent(snapshot: .init(goals: PreviewData.savingsGoals, month: PreviewData.monthlySavings))
            .navigationTitle("Ahorro")
    }
    .frame(width: 1080, height: 760)
}
#endif
