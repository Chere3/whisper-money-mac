import SwiftUI
import WidgetKit
import WhisperMoneyKit

/// Widget de tarjetas y ahorro del mes. Cada actualización consulta en vivo `get_credit_card_usage`,
/// `list_accounts` y `get_monthly_savings`; no guarda montos. Si falla muestra "Sin conexión".
struct CardsSavingsProvider: TimelineProvider {
    func placeholder(in context: Context) -> CardsSavingsEntry {
        CardsSavingsEntry(date: .now, state: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (CardsSavingsEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
            return
        }
        Task { completion(await fetch()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CardsSavingsEntry>) -> Void) {
        Task {
            let entry = await fetch()
            completion(Timeline(entries: [entry], policy: .after(entry.date.addingTimeInterval(BudgetsProvider.refresh))))
        }
    }

    private func fetch() async -> CardsSavingsEntry {
        do {
            guard let credentials = try CredentialStore.fromBundle().load() else {
                return CardsSavingsEntry(date: .now, state: .notConfigured)
            }
            let service = WhisperService(credentials: credentials, waitsOutRateLimit: false)
            async let cards = service.creditCardUsage()
            async let accounts = service.accounts()
            async let savings = service.monthlySavings()
            var next: [String: CreditCardStatement.NextPayment] = [:]
            for account in try await accounts.accounts {
                if let payment = account.creditCardStatement?.nextPayment { next[account.id] = payment }
            }
            let live = CardsSavingsEntry.Live(cards: try await cards.creditCards, nextPayments: next,
                                              savings: try await savings)
            return CardsSavingsEntry(date: .now, state: .live(live))
        } catch {
            return CardsSavingsEntry(date: .now, state: .failed(error.localizedDescription))
        }
    }
}

struct CardsSavingsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "mx.diego.wisprmac.cards", provider: CardsSavingsProvider()) { entry in
            CardsSavingsWidgetView(entry: entry)
        }
        .configurationDisplayName("Tarjetas y ahorro")
        .description("Uso de tus tarjetas, el pago más próximo y el ahorro del mes, consultados en vivo a Whisper Money.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct WhisperWidgets: WidgetBundle {
    init() {
        DSFonts.register()
    }

    var body: some Widget {
        BudgetsWidget()
        CardsSavingsWidget()
    }
}
