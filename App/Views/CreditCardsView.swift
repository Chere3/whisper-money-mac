import Charts
import SwiftUI
import WisprKit

/// Tarjetas: uso contra el límite con su serie diaria (`get_credit_card_usage`, toda la cuenta) y el
/// siguiente pago estimado (`credit_card_statement` de `list_accounts`). Las tarjetas ya no tienen saldo.
struct CreditCardsView: View {
    let service: WisprService

    struct Snapshot {
        let cards: [CreditCardUsageResponse.Card]
        let accounts: [String: Account]
    }

    var body: some View {
        LiveView(load: load) { snapshot in
            if snapshot.cards.isEmpty {
                ContentUnavailableView("Sin tarjetas de crédito", systemImage: "creditcard",
                                       description: Text("Wispr no reporta tarjetas activas."))
            } else {
                CreditCardsContent(snapshot: snapshot)
            }
        }
    }

    private func load() async throws -> Snapshot {
        async let usage = service.creditCardUsage()
        async let accounts = service.accounts()
        let (cards, list) = try await (usage.creditCards, accounts.accounts)
        return Snapshot(cards: cards, accounts: Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }))
    }
}

struct CreditCardsContent: View {
    let snapshot: CreditCardsView.Snapshot

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                summary
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 420), spacing: 16, alignment: .top)], spacing: 16) {
                    ForEach(sortedCards) { card in
                        CreditCardTile(card: card, account: snapshot.accounts[card.accountId])
                    }
                }
            }
            .padding(24)
        }
        .pageBackground(.orange)
    }

    /// Las más usadas (proporción del límite) primero; las que no tienen límite al final.
    private var sortedCards: [CreditCardUsageResponse.Card] {
        snapshot.cards.sorted { ($0.usage.fraction ?? -1) > ($1.usage.fraction ?? -1) }
    }

    /// Suma de todas las tarjetas, solo si comparten moneda (nunca se suman monedas distintas).
    @ViewBuilder
    private var summary: some View {
        let currencies = Set(snapshot.cards.map(\.currency))
        if currencies.count == 1, let currency = currencies.first {
            let used = snapshot.cards.reduce(0) { $0 + $1.used }
            let limited = snapshot.cards.filter { $0.limit != nil }
            let limit = limited.reduce(0) { $0 + ($1.limit ?? 0) }
            let usedOfLimited = limited.reduce(0) { $0 + $1.used }
            let fraction = limit > 0 ? Double(usedOfLimited) / Double(limit) : nil
            let over = snapshot.cards.filter(\.usage.isOverLimit).count
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    CardTitle(title: "Uso de tus tarjetas",
                              subtitle: "\(snapshot.cards.count) \(snapshot.cards.count == 1 ? "tarjeta" : "tarjetas") · lo que falta por cargar")
                    Spacer()
                    if over > 0 {
                        Pill(text: "\(over) \(over == 1 ? "excedida" : "excedidas")",
                             symbol: "exclamationmark.triangle.fill", tint: .red)
                    }
                }
                HStack(alignment: .top, spacing: 32) {
                    Figure(label: "En uso", value: Money.format(used, currency: currency), size: .system(.largeTitle, design: .rounded))
                    if limit > 0 {
                        Figure(label: "Límite total", value: Money.format(limit, currency: currency))
                        Figure(label: "Disponible", value: Money.format(limit - usedOfLimited, currency: currency),
                               tint: limit - usedOfLimited < 0 ? .red : .primary)
                    }
                    if let next = nextDue {
                        Figure(label: "Próximo vencimiento", value: "\(ShortDay.text(next.date)) · \(next.name)")
                    }
                }
                if fraction != nil {
                    UsageBar(fraction: fraction, height: 10)
                }
            }
            .card()
        }
    }

    /// El vencimiento más cercano con algo pendiente de pagar.
    private var nextDue: (date: String, name: String)? {
        snapshot.cards.compactMap { card -> (date: String, name: String)? in
            guard let next = snapshot.accounts[card.accountId]?.creditCardStatement?.nextPayment,
                  next.remaining > 0, let due = next.dueDate else { return nil }
            return (due, card.name)
        }
        .min { $0.date < $1.date }
    }
}

/// Una tarjeta: uso, siguiente pago, ciclo abierto y la curva diaria del uso.
struct CreditCardTile: View {
    let card: CreditCardUsageResponse.Card
    let account: Account?

    var body: some View {
        let usage = card.usage
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "creditcard.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(Color.orange.gradient, in: .rect(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 1) {
                    Text(card.name).font(.headline)
                    if let bank = account?.bank { Text(bank).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                if usage.isOverLimit {
                    Pill(text: "Excedida", symbol: "exclamationmark.triangle.fill", tint: .red)
                } else if let fraction = usage.fraction {
                    Pill(text: BudgetPeriod.percentText(fraction), tint: BudgetTone.color(for: fraction))
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(money(usage.used))
                        .font(.system(.title2, design: .rounded).weight(.semibold).monospacedDigit())
                    if let limit = usage.limit {
                        Text("de \(money(limit))").foregroundStyle(.secondary).monospacedDigit()
                    }
                    Spacer()
                    if let available = usage.available {
                        Text(available < 0 ? "\(money(-available)) sobre el límite" : "\(money(available)) disponible")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(available < 0 ? .red : .secondary)
                    }
                }
                if usage.limit != nil {
                    UsageBar(fraction: usage.fraction)
                } else {
                    Text("Sin límite capturado en Wispr").font(.caption).foregroundStyle(.secondary)
                }
            }

            if let statement = account?.creditCardStatement {
                statementView(statement)
            }

            if let daily = card.daily, daily.count > 1 {
                chart(daily)
            }
        }
        .card()
    }

    @ViewBuilder
    private func statementView(_ statement: CreditCardStatement) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let next = statement.nextPayment {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Pago del corte").font(.subheadline.weight(.medium))
                        Text(nextSubtitle(next)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if next.isFinal == false {
                        Pill(text: "estimado", tint: .blue)
                    }
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(money(next.remaining))
                            .font(.system(.body, design: .rounded).weight(.semibold).monospacedDigit())
                            .foregroundStyle(next.remaining == 0 ? .green : dueTint(next))
                        if let paid = next.paid, paid > 0 {
                            Text("pagado \(money(paid)) de \(money(next.amount))")
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if let cycle = statement.currentCycle {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ciclo abierto").font(.subheadline.weight(.medium))
                        if let closing = cycle.closingDate {
                            Text("corta el \(ShortDay.text(closing))").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Text(money(cycle.amount))
                        .font(.system(.body, design: .rounded).monospacedDigit())
                }
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
    }

    private func nextSubtitle(_ next: CreditCardStatement.NextPayment) -> String {
        var parts: [String] = []
        if let due = next.dueDate {
            let days = ShortDay.daysUntil(due)
            let when = switch days {
            case .some(0): "vence hoy"
            case .some(1): "vence mañana"
            case .some(let d) where d < 0: "venció el \(ShortDay.text(due))"
            default: "vence el \(ShortDay.text(due))"
            }
            parts.append(when)
        }
        if let closing = next.closingDate { parts.append("cortó el \(ShortDay.text(closing))") }
        return parts.joined(separator: " · ")
    }

    private func dueTint(_ next: CreditCardStatement.NextPayment) -> Color {
        guard let due = next.dueDate, let days = ShortDay.daysUntil(due) else { return .primary }
        if days < 0 { return .red }
        return days <= 5 ? .orange : .primary
    }

    private func chart(_ daily: [CreditCardUsageResponse.Day]) -> some View {
        let points = daily.compactMap { day in
            WisprDate.date(day.date).map { (date: $0, value: Money.double(day.used, currency: card.currency)) }
        }
        return Chart(points, id: \.date) { point in
            AreaMark(x: .value("Día", point.date), y: .value("En uso", point.value))
                .foregroundStyle(Color.orange.opacity(0.18).gradient)
                .interpolationMethod(.stepEnd)
            LineMark(x: .value("Día", point.date), y: .value("En uso", point.value))
                .foregroundStyle(Color.orange)
                .interpolationMethod(.stepEnd)
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let amount = value.as(Double.self) {
                        Text(amount.formatted(.currency(code: card.currency).notation(.compactName)))
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) {
                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
            }
        }
        .frame(height: 110)
        .accessibilityLabel("Uso diario de \(card.name)")
    }

    private func money(_ minor: Int) -> String { Money.format(minor, currency: card.currency) }
}

#if DEBUG
#Preview("Tarjetas") {
    NavigationStack {
        CreditCardsContent(snapshot: PreviewData.creditCardsSnapshot)
            .navigationTitle("Tarjetas")
    }
    .frame(width: 1080, height: 760)
}

extension PreviewData {
    static var creditCardsSnapshot: CreditCardsView.Snapshot {
        .init(cards: creditCardUsage.creditCards,
              accounts: Dictionary(accounts.accounts.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }))
    }
}
#endif
