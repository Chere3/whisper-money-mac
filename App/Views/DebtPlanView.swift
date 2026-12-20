import SwiftUI
import WisprKit

/// El plan de deudas vive como estado de un widget del dashboard de Wispr (`list_dashboards` +
/// `get_widget`). Solo lectura: el corte del domingo marca los pasos solos a partir de los
/// movimientos reales y deja la evidencia en `doneInfo`.
struct DebtPlanView: View {
    let service: WisprService

    struct Snapshot {
        let plan: DebtPlan?
    }

    var body: some View {
        LiveView(key: 0, load: load) { snapshot in
            if let plan = snapshot.plan, !plan.steps.isEmpty {
                DebtPlanContent(plan: plan, today: WisprDate.string(.now))
            } else {
                ContentUnavailableView("No hay plan cargado en Wispr", systemImage: "checklist",
                                       description: Text("El plan se lee del widget «Plan de deudas» del dashboard de Wispr."))
            }
        }
    }

    private func load() async throws -> Snapshot {
        try await Snapshot(plan: service.debtPlan())
    }
}

struct DebtPlanContent: View {
    let plan: DebtPlan
    /// `YYYY-MM-DD` de hoy; solo decide si las fechas muestran el año.
    let today: String

    static let summaryOrder: [(key: String, label: String)] = [
        ("goal", "Meta"), ("interest", "Intereses"), ("reserve", "Reserva"), ("guard", "Guardia de enero"),
        ("after", "Después"), ("rules", "Reglas"), ("toTry", "Por probar"),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                payments
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 400), spacing: 16, alignment: .top)], spacing: 16) {
                    debts
                    rules
                }
            }
            .padding(24)
        }
        .pageBackground(.orange)
    }

    // MARK: Encabezado

    private var header: some View {
        let completed = plan.completed.count
        let total = plan.steps.count
        return VStack(alignment: .leading, spacing: 12) {
            CardTitle(title: "Plan de deudas", subtitle: plan.planDate.map { "Aprobado \(day($0, withYear: true))" })
            Text(plan.checkedAt.map { "Revisado automáticamente el \(day($0, withYear: true))" }
                 ?? "Aún sin revisión automática")
                .font(.subheadline).foregroundStyle(.secondary)
            if let goal = plan.summary["goal"] {
                Text(goal).font(.title3.weight(.semibold))
            }
            HStack(spacing: 12) {
                ProgressView(value: Double(completed), total: Double(max(total, 1)))
                Text("\(completed) de \(total) pasos")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
        .card()
    }

    // MARK: Próximos pagos

    private var payments: some View {
        let pending = plan.pending
        let overdue = pending.filter(plan.isUnseen).count
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text("Próximos pagos").font(.headline)
                Spacer()
                if overdue > 0 {
                    Pill(text: "\(overdue) \(overdue == 1 ? "no visto" : "no vistos")",
                         symbol: "exclamationmark.circle.fill", tint: .red)
                }
            }
            .padding(.bottom, 8)
            if pending.isEmpty {
                Text("Todos los pasos del plan están hechos.").foregroundStyle(.secondary)
            }
            ForEach(pending) { step in
                pendingRow(step)
            }
            let completed = plan.completed
            if !completed.isEmpty {
                Text("Hechos (\(completed.count))").font(.subheadline.weight(.medium))
                    .padding(.top, 14).padding(.bottom, 4)
                ForEach(completed) { step in
                    doneRow(step)
                }
            }
        }
        .card()
    }

    private func pendingRow(_ step: DebtPlan.Step) -> some View {
        let isOverdue = plan.isUnseen(step)
        return HStack(spacing: 10) {
            Image(systemName: isOverdue ? "exclamationmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(isOverdue ? .red : .secondary)
            Text(day(step.date))
                .font(.subheadline.weight(isOverdue ? .semibold : .regular).monospacedDigit())
                .foregroundStyle(isOverdue ? .red : .secondary)
                .frame(width: 52, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(Text(step.account).fontWeight(.semibold)) · \(step.what)").lineLimit(2)
                if isOverdue, let checked = plan.checkedAt {
                    Text("No visto al \(day(checked, withYear: true))").font(.caption).foregroundStyle(.red)
                }
            }
            Spacer(minLength: 8)
            if let flag = step.flag {
                Pill(text: flag.title, tint: flag.tint)
            }
            if step.amount != 0 {
                Text(Money.format(step.amount, currency: DebtPlan.currency))
                    .font(.system(.body, design: .rounded).weight(.semibold).monospacedDigit())
                    .fixedSize()
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(isOverdue ? Color.red.opacity(0.1) : .clear, in: .rect(cornerRadius: 10))
    }

    private func doneRow(_ step: DebtPlan.Step) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title3)
                .foregroundStyle(.green)
            Text(day(step.date))
                .font(.subheadline.monospacedDigit())
                .frame(width: 52, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(step.account) · \(step.what)").lineLimit(1)
                if let evidence = plan.doneInfo[step.id] {
                    Text(evidence).font(.caption).lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            if step.amount != 0 {
                Text(Money.format(step.amount, currency: DebtPlan.currency)).monospacedDigit().fixedSize()
            }
        }
        .foregroundStyle(.secondary)
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
    }

    // MARK: Deudas

    private var debts: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Deudas").font(.headline).padding(.bottom, 8)
            ForEach(plan.debts) { debt in
                HStack(spacing: 12) {
                    Image(systemName: debt.kind == "loan" ? "banknote.fill" : "creditcard.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background((debt.kind == "loan" ? Color.red : .orange).gradient, in: .rect(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(debt.name).font(.body.weight(.medium))
                        Text("Liquidar: \(debt.payoff.map { day($0, withYear: true) } ?? "cada mes")")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    if let flag = debt.flag {
                        Pill(text: flag.title, tint: flag.tint)
                    }
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(Money.format(debt.amount, currency: DebtPlan.currency))
                            .font(.system(.body, design: .rounded).weight(.semibold).monospacedDigit())
                        Text("al \(day(debt.asOf))").font(.caption).foregroundStyle(.secondary)
                    }
                    .fixedSize()
                }
                .padding(.vertical, 5)
            }
            Divider().padding(.vertical, 6)
            HStack(alignment: .firstTextBaseline) {
                Text("Total (sin las que se pagan cada mes)").foregroundStyle(.secondary)
                Spacer()
                Text(Money.format(plan.totalDebt, currency: DebtPlan.currency))
                    .font(.system(.title3, design: .rounded).weight(.semibold).monospacedDigit())
            }
        }
        .card()
    }

    // MARK: Reglas

    @ViewBuilder
    private var rules: some View {
        let entries = Self.summaryOrder.compactMap { item in
            plan.summary[item.key].map { (label: item.label, text: $0) }
        }
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Reglas").font(.headline)
                Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 10) {
                    ForEach(entries, id: \.label) { entry in
                        GridRow {
                            Text(entry.label).font(.subheadline).foregroundStyle(.secondary)
                            Text(entry.text).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .card()
        }
    }

    // MARK: Fechas

    /// "10 dic"; con año si no es el año en curso o si se pide.
    private func day(_ iso: String, withYear: Bool = false) -> String {
        guard let date = WisprDate.date(iso) else { return iso }
        var style = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_MX"))
        if withYear || !iso.hasPrefix(today.prefix(4)) { style = style.year() }
        return date.formatted(style).replacingOccurrences(of: ".", with: "")
    }
}

private extension DebtPlan.Flag {
    var title: String {
        switch self {
        case .estimate: "estimado"
        case .conditional: "condicional"
        case .late: "tarde"
        case .check: "revisar"
        case .other(let raw): raw
        }
    }

    var tint: Color {
        switch self {
        case .estimate: .blue
        case .conditional: .purple
        case .late: .red
        case .check: .orange
        case .other: .secondary
        }
    }
}

#if DEBUG
#Preview("Plan de deudas") {
    NavigationStack {
        DebtPlanContent(plan: PreviewData.debtPlan, today: WisprDate.string(.now))
            .navigationTitle("Plan de deudas")
    }
    .frame(width: 1080, height: 760)
}
#endif
