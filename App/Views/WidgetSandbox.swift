import Foundation
import WebKit

/// Aislamiento del único contenido web de la app: los widgets que escribió el asistente del usuario. Su
/// código recibe datos financieros, así que nunca puede sacarlos: ni red, ni navegación, ni disco. Son
/// tres candados independientes y, si alguno no se puede poner, el widget no se carga.
///
/// 1. Lista de reglas de WebKit que bloquea toda petición.
/// 2. CSP en la página: solo código y estilos en línea e imágenes `data:`.
/// 3. Sin WebRTC, que no obedece a los otros dos: se apaga en WebKit y se quita de `window`.
///
/// El token y la dirección del servidor nunca entran a la vista web.
@MainActor
enum WidgetSandbox {
    struct Unavailable: LocalizedError {
        let lock: String
        var errorDescription: String? { "No se pudo aislar el widget (\(lock)), así que no se cargó." }
    }

    static let policy = "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data:; "
        + "font-src data:; connect-src 'none'; frame-src 'none'; form-action 'none'; base-uri 'none'"

    private static let blockEverything = #"[{"trigger":{"url-filter":".*"},"action":{"type":"block"}}]"#
    private static var rules: WKContentRuleList?

    /// Corre antes que cualquier código de la página y también en los marcos que ella cree.
    private static let removeWebRTC = """
    for (const name of ['RTCPeerConnection', 'webkitRTCPeerConnection', 'RTCDataChannel', 'RTCIceTransport']) {
        try { delete window[name]; } catch (_) {}
        try { Object.defineProperty(window, name, { value: undefined, writable: false, configurable: false }); } catch (_) {}
    }
    """

    static func configuration() async throws -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.userContentController.add(try await ruleList())

        // Preferencia interna de WebKit: apaga WebRTC en todos los marcos, no solo en `window`.
        let setter = NSSelectorFromString("_setPeerConnectionEnabled:")
        guard configuration.preferences.responds(to: setter) else { throw Unavailable(lock: "WebRTC") }
        typealias Setter = @convention(c) (AnyObject, Selector, Bool) -> Void
        unsafeBitCast(configuration.preferences.method(for: setter), to: Setter.self)(configuration.preferences, setter, false)
        configuration.userContentController.addUserScript(
            WKUserScript(source: removeWebRTC, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        return configuration
    }

    /// La página del servidor con la CSP como primera etiqueta de `<head>`, antes de cualquier script, y
    /// `css` después de sus estilos.
    static func locked(_ page: String, css: String = "") throws -> String {
        guard let head = page.range(of: "<head>"),
              page.range(of: "<script").map({ head.upperBound <= $0.lowerBound }) ?? true
        else { throw Unavailable(lock: "CSP") }
        // El código de la página puede contener "</head>": el de verdad es el último.
        var locked = page
        if !css.isEmpty, let end = page.range(of: "</head>", options: .backwards) {
            locked.insert(contentsOf: "<style>\(css)</style>", at: end.lowerBound)
        }
        return locked.replacingCharacters(
            in: head, with: "<head><meta http-equiv=\"Content-Security-Policy\" content=\"\(policy)\">")
    }

    private static func ruleList() async throws -> WKContentRuleList {
        if let rules { return rules }
        guard let compiled = try? await WKContentRuleListStore.default()?
            .compileContentRuleList(forIdentifier: "bloquear-todo", encodedContentRuleList: blockEverything)
        else { throw Unavailable(lock: "reglas de red") }
        rules = compiled
        return compiled
    }
}
