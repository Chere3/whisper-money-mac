import SwiftUI
import WisprKit

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        if let service = model.service {
            NavigationSplitView {
                List(AppSection.allCases, selection: Binding($model.section)) { section in
                    Label(section.title, systemImage: section.symbol).tag(section)
                }
                .navigationSplitViewColumnWidth(min: 170, ideal: 190)
                .safeAreaInset(edge: .bottom) {
                    if model.spaces.count > 1 {
                        Picker("Espacio", selection: $model.spaceID) {
                            ForEach(model.spaces) { space in
                                Text(space.name).tag(space.isPersonal ? String?.none : Optional(space.id))
                            }
                        }
                        .help("Cuentas, movimientos y metas del espacio elegido")
                        .padding(12)
                    }
                }
            } detail: {
                NavigationStack {
                    switch model.section {
                    case .presupuestos: BudgetsView(service: service)
                    case .cuentas: AccountsView(service: service)
                    case .movimientos: TransactionsView(service: service)
                    case .flujo: CashflowView(service: service)
                    case .patrimonio: NetWorthView(service: service)
                    case .deudas: DebtPlanView(service: service)
                    case .tarjetas: CreditCardsView(service: service)
                    case .ahorro: SavingsView(service: service)
                    }
                }
                .font(.plex(.body))
                .background(DS.background)
                .tint(DS.primary)
                .navigationTitle(model.section.title)
                .toolbar {
                    if model.spaces.count > 1 && model.section.isWholeAccount {
                        ToolbarItem(placement: .navigation) {
                            Pill(text: "Toda la cuenta", symbol: "square.stack.3d.up")
                                .help("Estas cifras cubren todos tus espacios")
                        }
                    }
                }
                // Al cambiar de espacio cada pantalla se vuelve a crear y consulta de nuevo.
                .id(model.spaceID)
            }
        } else {
            SetupView()
        }
    }
}
