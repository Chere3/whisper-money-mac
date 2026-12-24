import SwiftUI
import WidgetKit
import WhisperMoneyKit

/// Una "foto" del widget Tarjetas y ahorro: uso de tarjetas (`get_credit_card_usage`), siguiente
/// pago (`list_accounts`) y el ahorro del mes (`get_monthly_savings`), o por qué falló la consulta.
struct CardsSavingsEntry: TimelineEntry {
    struct Live {
        let cards: [CreditCardUsageResponse.Card]
        /// Siguiente pago estimado de cada tarjeta, por id de cuenta.
        let nextPayments: [String: CreditCardStatement.NextPayment]
        let savings: MonthlySavingsResponse
    }

    enum State {
        case placeholder
        case live(Live)
        case notConfigured
        case failed(String)
    }

    let date: Date
    let state: State
}

/// Vista del widget "Tarjetas y ahorro". Vive en Shared para poder previsualizarla desde la app.
struct CardsSavingsWidgetView: View {
    @Environment(\.widgetFamily) private var environmentFamily
    let entry: CardsSavingsEntry
    /// Solo para previews en la app: macOS no previsualiza extensiones de widget.
    var familyOverride: WidgetFamily?

    private var family: WidgetFamily { familyOverride ?? environmentFamily }

    var body: some View {
        content
            .containerBackground(for: .widget) { DS.background }
            .widgetURL(URL(string: "wisprmac://tarjetas"))
    }

    @ViewBuilder
    private var content: some View {
        switch entry.state {
        case .placeholder:
            live(Self.sample).redacted(reason: .placeholder)
        case .live(let data):
            live(data)
        case .notConfigured:
            message("Abre Whisper Money para conectar tu servidor.", symbol: "key")
        case .failed(let reason):
            message(reason, symbol: "wifi.exclamationmark", title: "Sin conexión")
        }
    }

    @ViewBuilder
    private func live(_ data: CardsSavingsEntry.Live) -> some View {
        let cards = data.cards.sorted { ($0.usage.fraction ?? -1) > ($1.usage.fraction ?? -1) }
        VStack(alignment: .leading, spacing: 0) {
            header
            if cards.isEmpty && !data.savings.hasGoals {
                Spacer()
                Text("Sin tarjetas ni metas mensuales").font(.plex(.caption)).foregroundStyle(.secondary)
                Spacer()
            } else {
                switch family {
                case .systemSmall: small(cards, data)
                case .systemMedium: list(Array(cards.prefix(3)), data, showDue: false)
                default: list(Array(cards.prefix(5)), data, showDue: true)
                }
            }
        }
    }

    private var header: some View {
        HStack {
            Text("Tarjetas y ahorro").font(.plex(.caption).bold())
            Spacer()
            Text(Stamp.time(entry.date)).font(.plex(.caption2)).foregroundStyle(.secondary)
        }
    }

    /// Total en uso (si todas comparten moneda), cuántas van excedidas y el pago más próximo.
    private func small(_ cards: [CreditCardUsageResponse.Card], _ data: CardsSavingsEntry.Live) -> some View {
        let currencies = Set(cards.map(\.currency))
        let limited = cards.filter { $0.limit != nil }
        let limit = limited.reduce(0) { $0 + ($1.limit ?? 0) }
        let used = cards.reduce(0) { $0 + $1.used }
        let over = cards.filter(\.usage.isOverLimit).count
        return VStack(alignment: .leading, spacing: 6) {
            Spacer(minLength: 0)
            if currencies.count == 1, let currency = currencies.first {
                Text("En uso").font(.plex(.caption2)).foregroundStyle(.secondary)
                Text(Money.format(used, currency: currency))
                    .font(.plex(.title3).bold().monospacedDigit())
                    .minimumScaleFactor(0.6).lineLimit(1)
                    .widgetAccentable()
                if limit > 0 {
                    UsageBar(fraction: Double(limited.reduce(0) { $0 + $1.used }) / Double(limit), height: 6, fill: DS.chart(1))
                }
            }
            if over > 0 {
                Text("\(over) \(over == 1 ? "excedida" : "excedidas")").font(.plex(.caption2).weight(.semibold)).foregroundStyle(DS.warning)
            } else if let due = nextDue(cards, data) {
                Text("Pago \(ShortDay.text(due.date)) · \(due.name)").font(.plex(.caption2)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if data.savings.hasGoals { savingsLine(data.savings) }
        }
    }

    private func list(_ cards: [CreditCardUsageResponse.Card], _ data: CardsSavingsEntry.Live, showDue: Bool) -> some View {
        VStack(alignment: .leading, spacing: showDue ? 10 : 7) {
            ForEach(cards) { card in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(card.name).font(.plex(.caption).weight(.medium)).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(usageText(card))
                            .font(.plex(.caption2).monospacedDigit())
                            .foregroundStyle(card.usage.isOverLimit ? AnyShapeStyle(DS.warning) : AnyShapeStyle(.secondary))
                            .lineLimit(1)
                    }
                    UsageBar(fraction: card.usage.fraction, height: 5, fill: DS.chart(1))
                    if showDue, let next = data.nextPayments[card.accountId], next.remaining > 0, let due = next.dueDate {
                        Text("Pago del corte: \(Money.format(next.remaining, currency: card.currency)) · vence \(ShortDay.text(due))")
                            .font(.plex(.caption2).monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
            if data.savings.hasGoals { savingsLine(data.savings) }
        }
        .padding(.top, 10)
    }

    private func savingsLine(_ savings: MonthlySavingsResponse) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text("Ahorro del mes").font(.plex(.caption2).weight(.medium))
                Spacer(minLength: 4)
                Text("\(Money.format(savings.saved, currency: savings.currency)) de \(Money.format(savings.target, currency: savings.currency))")
                    .font(.plex(.caption2).monospacedDigit()).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            }
            UsageBar(fraction: savings.fraction, height: 5, fillIsGood: true)
        }
    }

    private func usageText(_ card: CreditCardUsageResponse.Card) -> String {
        let used = Money.format(card.used, currency: card.currency)
        guard let limit = card.limit else { return used }
        return "\(used) de \(Money.format(limit, currency: card.currency))"
    }

    private func nextDue(_ cards: [CreditCardUsageResponse.Card], _ data: CardsSavingsEntry.Live) -> (date: String, name: String)? {
        cards.compactMap { card -> (date: String, name: String)? in
            guard let next = data.nextPayments[card.accountId], next.remaining > 0, let due = next.dueDate else { return nil }
            return (due, card.name)
        }
        .min { $0.date < $1.date }
    }

    private func message(_ text: String, symbol: String, title: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol).font(.title3).foregroundStyle(title == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(DS.destructive)).widgetAccentable()
            if let title { Text(title).font(.plex(.caption).bold()) }
            Text(text).font(.plex(.caption2)).foregroundStyle(.secondary).lineLimit(4)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Solo para el placeholder redactado (se ve como barras grises, nunca como números).
    static let sample: CardsSavingsEntry.Live = {
        let cards = """
        {"credit_cards":[{"account_id":"a","name":"Tarjeta","currency":"MXN","limit":100,"used":60,"available":40},
                         {"account_id":"b","name":"Tarjeta","currency":"MXN","limit":100,"used":30,"available":70}]}
        """
        let savings = #"{"currency":"MXN","month":"2026-01","saved":40,"target":100,"days_left":10,"goals":[]}"#
        return .init(cards: try! WhisperDecoder.decode(CreditCardUsageResponse.self, from: Data(cards.utf8)).creditCards,
                     nextPayments: [:],
                     savings: try! WhisperDecoder.decode(MonthlySavingsResponse.self, from: Data(savings.utf8)))
    }()
}
