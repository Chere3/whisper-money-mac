import Foundation
import Observation
import SwiftUI
import WidgetKit
import WhisperMoneyKit

enum AppSection: String, CaseIterable, Identifiable {
    case presupuestos, cuentas, movimientos, flujo, patrimonio, deudas, tarjetas, ahorro, tableros

    var id: String { rawValue }

    var title: String {
        switch self {
        case .presupuestos: "Presupuestos"
        case .cuentas: "Cuentas"
        case .movimientos: "Movimientos"
        case .flujo: "Flujo"
        case .patrimonio: "Patrimonio"
        case .deudas: "Plan de deudas"
        case .tarjetas: "Tarjetas"
        case .ahorro: "Ahorro"
        case .tableros: "Tableros"
        }
    }

    var symbol: String {
        switch self {
        case .presupuestos: "chart.bar.fill"
        case .cuentas: "building.columns"
        case .movimientos: "list.bullet.rectangle"
        case .flujo: "arrow.left.arrow.right"
        case .patrimonio: "chart.line.uptrend.xyaxis"
        case .deudas: "checklist"
        case .tarjetas: "creditcard"
        case .ahorro: "banknote"
        case .tableros: "square.grid.2x2"
        }
    }

    var shortcut: KeyEquivalent {
        switch self {
        case .presupuestos: "1"
        case .cuentas: "2"
        case .movimientos: "3"
        case .flujo: "4"
        case .patrimonio: "5"
        case .deudas: "6"
        case .tarjetas: "7"
        case .ahorro: "8"
        case .tableros: "9"
        }
    }

    /// Pantallas cuyas cifras cubren toda la cuenta, sin importar el espacio elegido.
    var isWholeAccount: Bool {
        switch self {
        case .presupuestos, .flujo, .patrimonio, .tarjetas, .tableros: true
        case .cuentas, .movimientos, .deudas, .ahorro: false
        }
    }
}

@MainActor
@Observable
final class AppModel {
    var section: AppSection = .presupuestos
    private(set) var endpoint: URL?
    private var baseService: WhisperService?
    /// Espacios disponibles; el selector solo aparece si hay más de uno.
    private(set) var spaces: [SpacesResponse.Space] = []
    /// Espacio elegido (`nil` = personal). Es una preferencia, no un dato financiero.
    var spaceID: String? = UserDefaults.standard.string(forKey: "spaceID") {
        didSet { UserDefaults.standard.set(spaceID, forKey: "spaceID") }
    }

    var service: WhisperService? { baseService?.inSpace(spaceID) }
    var keychainError: String?

    private let store = CredentialStore.fromBundle()

    init() {
        do {
            if let credentials = try store.load() { use(credentials) }
        } catch {
            keychainError = error.localizedDescription
        }
    }

    /// Prueba la conexión con una consulta real antes de guardar nada en el Llavero.
    func connect(endpoint: URL, token: String) async throws {
        let credentials = Credentials(endpoint: endpoint, token: token)
        let candidate = WhisperService(credentials: credentials)
        _ = try await candidate.budgets()
        try store.save(credentials)
        use(credentials)
        WidgetCenter.shared.reloadAllTimelines()
    }

    func disconnect() {
        try? store.delete()
        baseService = nil
        spaces = []
        endpoint = nil
        WidgetCenter.shared.reloadAllTimelines()
    }

    func open(_ url: URL) {
        guard url.scheme == "wisprmac", let host = url.host(), let target = AppSection(rawValue: host) else { return }
        section = target
    }

    private func use(_ credentials: Credentials) {
        baseService = WhisperService(credentials: credentials)
        endpoint = credentials.endpoint
        Task { await loadSpaces() }
    }

    func loadSpaces() async {
        guard let baseService, let list = try? await baseService.spaces().spaces else { return }
        spaces = list
        // Si el espacio guardado ya no existe, vuelve al personal.
        if let spaceID, !list.contains(where: { $0.id == spaceID }) { self.spaceID = nil }
    }
}
