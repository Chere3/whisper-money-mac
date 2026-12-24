import SwiftUI
import WhisperMoneyKit

/// El plan de deudas vive como estado de un widget del dashboard de Whisper Money (`list_dashboards` +
/// `get_widget`). Solo lectura: el corte del domingo marca los pasos solos a partir de los
/// movimientos reales y deja la evidencia en `doneInfo`.
struct DebtPlanView: View {
    let service: WhisperService

    struct Snapshot {
        let plan: DebtPlan?
    }

    var body: some View {
        LiveView(key: 0, load: load) { snapshot in
            if let plan = snapshot.plan, !plan.steps.isEmpty {
                DebtPlanContent(plan: plan, today: WhisperDate.string(.now))
            } else {
                ContentUnavailableView("No hay plan cargado en Whisper Money", systemImage: "checklist",
                                       description: Text("El plan se lee del widget «Plan de deudas» del dashboard de Whisper Money."))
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
        .pageBackground()
    }

    // MARK: Encabezado

    private var header: some View {
        let completed = plan.completed.count
        let total = plan.steps.count
        return VStack(alignment: .leading, spacing: 12) {
            CardTitle(title: "Plan de deudas", subtitle: plan.planDate.map { "Aprobado \(day($0, withYear: true))" })
            Text(plan.checkedAt.map { "Revisado automáticamente el \(day($0, withYear: true))" }
                 ?? "Aún sin revisión automática")
                .font(.plex(.subheadline)).foregroundStyle(DS.mutedForeground)
            if let goal = plan.summary["goal"] {
                Text(goal).font(.plex(.title3).weight(.semibold))
            }
            HStack(spacing: 12) {
                UsageBar(fraction: Double(completed) / Double(max(total, 1)), fillIsGood: true)
                Text("\(completed) de \(total) pasos")
                    .font(.plex(.subheadline).monospacedDigit())
                    .foregroundStyle(DS.mutedForeground)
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
                Text("Próximos pagos").font(.plex(size: 15).weight(.semibold))
                Spacer()
                if overdue > 0 {
                    Pill(text: "\(overdue) \(overdue == 1 ? "no visto" : "no vistos")",
                         symbol: "exclamationmark.circle.fill", tone: .warning)
                }
            }
            .padding(.bottom, 8)
            if pending.isEmpty {
                Text("Todos los pasos del plan están hechos.").foregroundStyle(DS.mutedForeground)
            }
            ForEach(pending) { step in
                pendingRow(step)
            }
            let completed = plan.completed
            if !completed.isEmpty {
                Text("Hechos (\(completed.count))").font(.plex(.subheadline).weight(.medium))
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
                .font(.plex(.title3))
                .foregroundStyle(isOverdue ? DS.warning : DS.mutedForeground)
            Text(day(step.date))
                .font(.plex(.subheadline).weight(isOverdue ? .semibold : .regular).monospacedDigit())
                .foregroundStyle(isOverdue ? DS.warning : DS.mutedForeground)
                .frame(width: 52, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(Text(step.account).fontWeight(.semibold)) · \(step.what)").lineLimit(2)
                if isOverdue, let checked = plan.checkedAt {
                    Text("No visto al \(day(checked, withYear: true))").font(.plex(.caption)).foregroundStyle(DS.warning)
                }
            }
            Spacer(minLength: 8)
            if let flag = step.flag {
                Pill(text: flag.title, tone: flag.tone)
            }
            if step.amount != 0 {
                Text(Money.format(step.amount, currency: DebtPlan.currency))
                    .font(.plex(.body).weight(.semibold).monospacedDigit())
                    .fixedSize()
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(isOverdue ? DS.warning.opacity(0.1) : .clear, in: .rect(cornerRadius: DS.radiusMD))
    }

    private func doneRow(_ step: DebtPlan.Step) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.plex(.title3))
                .foregroundStyle(DS.success)
            Text(day(step.date))
                .font(.plex(.subheadline).monospacedDigit())
                .frame(width: 52, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(step.account) · \(step.what)").lineLimit(1)
                if let evidence = plan.doneInfo[step.id] {
                    Text(evidence).font(.plex(.caption)).lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            if step.amount != 0 {
                Text(Money.format(step.amount, currency: DebtPlan.currency)).monospacedDigit().fixedSize()
            }
        }
        .foregroundStyle(DS.mutedForeground)
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
    }

    // MARK: Deudas

    private var debts: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Deudas").font(.plex(size: 15).weight(.semibold)).padding(.bottom, 8)
            ForEach(plan.debts) { debt in
                HStack(spacing: 12) {
                    IconTile(symbol: debt.kind == "loan" ? "banknote.fill" : "creditcard.fill")
                    VStack(alignment: .leading, spacing: 1) {
                        Text(debt.name).font(.plex(.body).weight(.medium))
                        Text("Liquidar: \(debt.payoff.map { day($0, withYear: true) } ?? "cada mes")")
                            .font(.plex(.caption)).foregroundStyle(DS.mutedForeground)
                    }
                    Spacer(minLength: 8)
                    if let flag = debt.flag {
                        Pill(text: flag.title, tone: flag.tone)
                    }
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(Money.format(debt.amount, currency: DebtPlan.currency))
                            .font(.plex(.body).weight(.semibold).monospacedDigit())
                        Text("al \(day(debt.asOf))").font(.plex(.caption)).foregroundStyle(DS.mutedForeground)
                    }
                    .fixedSize()
                }
                .padding(.vertical, 5)
            }
            Divider().padding(.vertical, 6)
            HStack(alignment: .firstTextBaseline) {
                Text("Total (sin las que se pagan cada mes)").foregroundStyle(DS.mutedForeground)
                Spacer()
                Text(Money.format(plan.totalDebt, currency: DebtPlan.currency))
                    .font(.plex(.title3).weight(.semibold).monospacedDigit())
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
                Text("Reglas").font(.plex(size: 15).weight(.semibold))
                Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 10) {
                    ForEach(entries, id: \.label) { entry in
                        GridRow {
                            Text(entry.label).font(.plex(.subheadline)).foregroundStyle(DS.mutedForeground)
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
        guard let date = WhisperDate.date(iso) else { return iso }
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

    var tone: Pill.Tone {
        switch self {
        case .estimate, .conditional, .other: .secondary
        case .late, .check: .warning
        }
    }
}

#if DEBUG
#Preview("Plan de deudas") {
    NavigationStack {
        DebtPlanContent(plan: PreviewData.debtPlan, today: WhisperDate.string(.now))
            .navigationTitle("Plan de deudas")
    }
    .frame(width: 1080, height: 760)
}
#endif
