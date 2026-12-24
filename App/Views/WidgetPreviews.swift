#if DEBUG
import SwiftUI
import WidgetKit
import WhisperMoneyKit

// macOS no previsualiza extensiones de widget: esta galería dibuja la vista del widget desde la
// app, a los tamaños del escritorio, con datos sintéticos. La prueba final es el widget real.

private struct WidgetFrame<Content: View>: View {
    let family: WidgetFamily
    @ViewBuilder let content: (WidgetFamily) -> Content

    private var size: CGSize {
        switch family {
        case .systemSmall: CGSize(width: 170, height: 170)
        case .systemMedium: CGSize(width: 364, height: 170)
        default: CGSize(width: 364, height: 382)
        }
    }

    var body: some View {
        content(family)
            .padding(16)
            .frame(width: size.width, height: size.height)
            .background(DS.background, in: .rect(cornerRadius: 24))
            .clipShape(.rect(cornerRadius: 24))
    }
}

/// Las tres familias de un widget más su estado sin conexión, sobre un fondo de escritorio.
struct WidgetGallery<Content: View>: View {
    @ViewBuilder let content: (WidgetFamily, Bool) -> Content

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(spacing: 20) {
                WidgetFrame(family: .systemSmall) { content($0, false) }
                WidgetFrame(family: .systemMedium) { content($0, false) }
                WidgetFrame(family: .systemMedium) { content($0, true) }
            }
            WidgetFrame(family: .systemLarge) { content($0, false) }
        }
        .padding(24)
        .background(LinearGradient(colors: [Color(red: 0.16, green: 0.12, blue: 0.30), Color(red: 0.04, green: 0.18, blue: 0.24)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
    }
}

let offlineReason = "No se pudo conectar con el servidor."

#Preview("Widget") {
    WidgetGallery { family, offline in
        BudgetsWidgetView(entry: BudgetsEntry(date: .now, state: offline ? .failed(offlineReason) : .live(PreviewData.budgets)),
                          familyOverride: family)
    }
}

#Preview("Widget Tarjetas y ahorro") {
    WidgetGallery { family, offline in
        CardsSavingsWidgetView(entry: PreviewData.cardsSavingsEntry(offline: offline), familyOverride: family)
    }
}

extension PreviewData {
    static func cardsSavingsEntry(offline: Bool) -> CardsSavingsEntry {
        if offline { return CardsSavingsEntry(date: .now, state: .failed(offlineReason)) }
        var next: [String: CreditCardStatement.NextPayment] = [:]
        for account in accounts.accounts {
            if let payment = account.creditCardStatement?.nextPayment { next[account.id] = payment }
        }
        return CardsSavingsEntry(date: .now, state: .live(.init(cards: creditCardUsage.creditCards, nextPayments: next,
                                                                savings: monthlySavings)))
    }
}
#endif
