#if DEBUG
import SwiftUI
import WebKit
import WhisperMoneyKit

// La app completa (barra lateral + pantalla) con datos sintéticos, para las capturas del README
// (`docs/screenshots/`). Nunca uses datos reales aquí. Además de los #Preview, una compilación Debug
// abierta con `-showcase <sección>` (p. ej. `open WhisperMoney.app --args -showcase tarjetas`) dibuja esa
// pantalla con datos sintéticos, sin Llavero ni red.

enum ShowcaseMode {
    static var requested: AppSection? {
        UserDefaults.standard.string(forKey: "showcase").flatMap(AppSection.init(rawValue:))
    }

    /// Con `-snapshot <ruta.png>`, la ventana se guarda a sí misma en PNG y la app se cierra. No pide
    /// permiso de grabación de pantalla porque solo dibuja su propia vista.
    static func snapshotIfRequested() {
        // `-appearance light|dark` fuerza la apariencia, para revisar los dos temas.
        switch UserDefaults.standard.string(forKey: "appearance") {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: break
        }
        guard let path = UserDefaults.standard.string(forKey: "snapshot") else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            if let view = NSApp.windows.first(where: \.isVisible)?.contentView,
               let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep)
                await drawWebViews(of: view, in: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            }
            NSApp.terminate(nil)
        }
    }

    /// `cacheDisplay` deja en blanco las vistas web, que se dibujan en otro proceso: se piden aparte.
    @MainActor
    static func drawWebViews(of root: NSView, in rep: NSBitmapImageRep) async {
        func all(_ view: NSView) -> [WKWebView] { (view as? WKWebView).map { [$0] } ?? view.subviews.flatMap(all) }
        for web in all(root) {
            guard let image = try? await web.takeSnapshot(configuration: nil) else { continue }
            var frame = web.convert(web.bounds, to: root)
            if root.isFlipped { frame.origin.y = root.bounds.height - frame.maxY }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            image.draw(in: frame)
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    @MainActor @ViewBuilder
    static func screen(_ section: AppSection) -> some View {
        Showcase(section: section) {
            switch section {
            case .presupuestos: BudgetsContent(response: PreviewData.budgets)
            case .cuentas:
                AccountsContent(snapshot: .init(accounts: PreviewData.accounts.accounts,
                                                balances: PreviewData.netWorth.latestBalances))
            case .movimientos: TransactionsView(service: demoService)
            case .flujo:
                CashflowContent(snapshot: PreviewData.cashflowSnapshot,
                                month: WhisperDate.date("2026-09-01")!, service: demoService)
            case .patrimonio: NetWorthContent(worth: PreviewData.netWorth, accounts: PreviewData.accounts.accounts)
            case .deudas: DebtPlanContent(plan: PreviewData.debtPlan, today: WhisperDate.string(.now))
            case .tarjetas: CreditCardsContent(snapshot: PreviewData.creditCardsSnapshot)
            case .ahorro: SavingsContent(snapshot: .init(goals: PreviewData.savingsGoals, month: PreviewData.monthlySavings))
            case .tableros: DashboardsView(model: PreviewData.dashboardsModel())
            }
        }
    }
}

private struct Showcase<Content: View>: View {
    let section: AppSection
    @ViewBuilder let content: Content

    var body: some View {
        NavigationSplitView {
            List(AppSection.allCases, selection: .constant(section)) { item in
                Label(item.title, systemImage: item.symbol).tag(item)
            }
            .navigationSplitViewColumnWidth(190)
        } detail: {
            NavigationStack {
                content
                    .navigationTitle(section.title)
                    .navigationSubtitle("En vivo · 9:41:00 a.m.")
            }
            .contentStyle()
        }
        .frame(width: 1280, height: 800)
    }
}

private let demoService = WhisperService(credentials: Credentials(endpoint: URL(string: "https://example.invalid/mcp")!,
                                                                token: "preview"))

#Preview("Presupuestos") {
    Showcase(section: .presupuestos) { BudgetsContent(response: PreviewData.budgets) }
}

#Preview("Patrimonio") {
    Showcase(section: .patrimonio) {
        NetWorthContent(worth: PreviewData.netWorth, accounts: PreviewData.accounts.accounts)
    }
}

#Preview("Flujo") {
    Showcase(section: .flujo) {
        CashflowContent(snapshot: PreviewData.cashflowSnapshot,
                        month: WhisperDate.date("2026-09-01")!, service: demoService)
    }
}

#Preview("Tableros") {
    Showcase(section: .tableros) { DashboardsView(model: PreviewData.dashboardsModel()) }
        .environment(AppModel())
}

#Preview("Tarjetas") {
    Showcase(section: .tarjetas) { CreditCardsContent(snapshot: PreviewData.creditCardsSnapshot) }
}

#Preview("Cuentas") {
    Showcase(section: .cuentas) {
        AccountsContent(snapshot: .init(accounts: PreviewData.accounts.accounts,
                                        balances: PreviewData.netWorth.latestBalances))
    }
}
#endif
