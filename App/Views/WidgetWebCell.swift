import SwiftUI
import WebKit
import WhisperMoneyKit

/// Dibuja un widget escrito por el asistente del usuario con la página del propio servidor, dentro de
/// `WidgetSandbox`. Es la única vista web de la app. La página dibuja una sola vez, así que datos, tema o
/// modo nuevos se cargan en una vista nueva que reemplaza a la anterior cuando está lista; el cambio de
/// tamaño lo resuelve el CSS, sin recargar.
struct WidgetWebCell: View {
    enum Fit {
        /// Alto fijo de la cuadrícula: el widget llena la celda.
        case fill
        /// El widget pone su alto (`onHeight`).
        case content
        /// En la hoja ampliada: ancho completo y la página se desplaza.
        case page
    }

    let preview: WidgetPreview
    let page: String
    let size: BlockSize
    let compact: Bool
    let fit: Fit
    var onHeight: (CGFloat) -> Void = { _ in }

    @Environment(\.colorScheme) private var colorScheme
    @State private var phase = Phase.loading
    @State private var attempt = 0

    enum Phase: Equatable {
        case loading, ready
        case failed(String)
    }

    var body: some View {
        ZStack {
            if case .failed(let message) = phase {
                BlockMessage(symbol: "exclamationmark.triangle", title: "El widget no se pudo dibujar", detail: message) {
                    phase = .loading
                    attempt += 1
                }
            } else {
                WidgetWebView(request: .init(preview: preview, size: size, compact: compact, dark: colorScheme == .dark,
                                             fit: fit),
                              page: page, phase: $phase, onHeight: onHeight)
                    .id(attempt)
                    .accessibilityLabel(preview.name)
                if phase == .loading { BlockSkeleton() }
            }
        }
        .onChange(of: preview) { if case .failed = phase { phase = .loading } }
    }
}

private struct WidgetWebView: NSViewRepresentable {
    struct Request: Equatable {
        let preview: WidgetPreview
        let size: BlockSize
        let compact: Bool
        let dark: Bool
        let fit: WidgetWebCell.Fit
    }

    let request: Request
    let page: String
    @Binding var phase: WidgetWebCell.Phase
    let onHeight: (CGFloat) -> Void

    func makeCoordinator() -> WidgetWebLoader { WidgetWebLoader() }

    func makeNSView(context: Context) -> NSView { context.coordinator.container }

    func updateNSView(_ view: NSView, context: Context) {
        let loader = context.coordinator
        loader.onPhase = { phase = $0 }
        loader.onHeight = onHeight
        loader.show(request, page: page)
    }

    static func dismantleNSView(_ view: NSView, coordinator: WidgetWebLoader) { coordinator.close() }
}

/// Ciclo de vida de la vista web de una celda.
@MainActor
final class WidgetWebLoader: NSObject {
    let container = NSView()
    var onPhase: (WidgetWebCell.Phase) -> Void = { _ in }
    var onHeight: (CGFloat) -> Void = { _ in }

    /// Un widget que no termina de dibujar (por ejemplo, en un ciclo sin fin) se detiene.
    static let timeout: Duration = .seconds(20)

    private var request: WidgetWebView.Request?
    private var page: String?
    private var loading: Task<Void, Never>?
    private var current: WidgetPage?
    private var next: WidgetPage?

    fileprivate func show(_ request: WidgetWebView.Request, page: String) {
        // ⌘R también vuelve a pedir la página: si el servidor la cambió, se dibuja de nuevo.
        let isSame = request == self.request && page == self.page
        self.page = page
        guard !isSame else { return }
        self.request = request
        loading?.cancel()
        next?.close()
        next = nil
        loading = Task { [weak self] in
            do {
                try await self?.load(request, page: page)
            } catch is CancellationError {
            } catch {
                self?.fail(error.localizedDescription)
            }
        }
    }

    private func load(_ request: WidgetWebView.Request, page html: String) async throws {
        let configuration = try await WidgetSandbox.configuration()
        try Task.checkCancellation()
        let width = max(Int(container.bounds.width), 320)
        let render = try request.preview.renderRequest(size: request.size, width: width, compact: request.compact, dark: request.dark)
        let view = WidgetPage(configuration: configuration, render: render, scrolls: request.fit == .page)
        next = view
        view.onStatus = { [weak self, weak view] status in
            guard let self, let view else { return }
            self.changed(view, status)
        }
        view.onHeight = { [weak self, weak view] height in
            guard let self, view === self.current || view === self.next, request.fit == .content else { return }
            self.onHeight(height)
        }
        view.frame = container.bounds
        view.autoresizingMask = [.width, .height]
        view.alphaValue = 0
        container.addSubview(view, positioned: .below, relativeTo: current)
        view.loadHTMLString(try WidgetSandbox.locked(html, css: WidgetPageStyle.css(request.fit)), baseURL: nil)

        try await Task.sleep(for: Self.timeout)
        if next === view { fail("Tardó demasiado y se detuvo.") }
    }

    private func changed(_ view: WidgetPage, _ status: String) {
        guard view === next || view === current else { return }
        switch status {
        case "ready":
            guard view === next else { return }
            loading?.cancel()
            current?.close()
            current = view
            next = nil
            view.alphaValue = 1
            onPhase(.ready)
        case "loading": break
        case "crashed", "failed": fail("Su código falló. Pídele a tu asistente que lo corrija.")
        case "terminated": fail("macOS cerró el proceso del widget.")
        default: fail("El servidor no pudo reunir sus datos.")
        }
    }

    private func fail(_ message: String) {
        close()
        onPhase(.failed(message))
    }

    func close() {
        loading?.cancel()
        next?.close()
        current?.close()
        next = nil
        current = nil
        request = nil
        page = nil
    }
}

/// La vista web en sí: no navega, no abre ventanas, no descarga y deja pasar el desplazamiento al tablero.
private final class WidgetPage: WKWebView, WKNavigationDelegate, WKScriptMessageHandler {
    var onStatus: (String) -> Void = { _ in }
    var onHeight: (CGFloat) -> Void = { _ in }
    private let scrolls: Bool
    private var contentScrolls = false
    private var gestureGoesToPage = false

    /// Avisa estado, alto y si bajo el cursor hay algo desplazable. Vive en un mundo aparte: el código
    /// del widget no lo ve ni puede mandar estos avisos.
    private static let observer = """
    (() => {
        const post = message => webkit.messageHandlers.celda.postMessage(message);
        let cell, status, height, scrolls;
        const resized = new ResizeObserver(() => tick());
        const tick = () => {
            const found = document.querySelector('[data-render-status]');
            if (!found) return;
            if (found !== cell) { cell = found; resized.disconnect(); resized.observe(cell); }
            if (cell.dataset.renderStatus !== status) post({ status: status = cell.dataset.renderStatus });
            const now = Math.ceil(cell.getBoundingClientRect().height);
            if (now !== height) post({ height: height = now });
        };
        new MutationObserver(tick).observe(document.documentElement,
            { subtree: true, childList: true, attributes: true, attributeFilter: ['data-render-status'] });
        document.addEventListener('pointerover', event => {
            let found = false;
            for (let node = event.target; node instanceof Element && !found; node = node.parentElement) {
                found = node.scrollHeight > node.clientHeight + 1 && /auto|scroll/.test(getComputedStyle(node).overflowY);
            }
            if (found !== scrolls) post({ scrolls: scrolls = found });
        }, { passive: true });
        tick();
    })();
    """

    init(configuration: WKWebViewConfiguration, render: String, scrolls: Bool) {
        self.scrolls = scrolls
        let content = configuration.userContentController
        content.addUserScript(WKUserScript(source: "window.__whisperMoneyRender = \(render);",
                                           injectionTime: .atDocumentStart, forMainFrameOnly: true))
        content.addUserScript(WKUserScript(source: Self.observer, injectionTime: .atDocumentEnd, forMainFrameOnly: true,
                                           in: .defaultClient))
        super.init(frame: .zero, configuration: configuration)
        content.add(WeakHandler(self), contentWorld: .defaultClient, name: "celda")
        navigationDelegate = self
        allowsLinkPreview = false
        allowsMagnification = false
        allowsBackForwardNavigationGestures = false
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func close() {
        onStatus = { _ in }
        onHeight = { _ in }
        stopLoading()
        navigationDelegate = nil
        configuration.userContentController.removeAllScriptMessageHandlers()
        configuration.userContentController.removeAllUserScripts()
        removeFromSuperview()
        // Un ciclo sin fin sobrevive a la vista: se cierra su proceso.
        let kill = NSSelectorFromString("_killWebContentProcessAndResetState")
        if responds(to: kill) { perform(kill) }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any] else { return }
        if let status = body["status"] as? String { onStatus(status) }
        if let height = body["height"] as? Double { onHeight(min(max(height, 80), 4000)) }
        if let found = body["scrolls"] as? Bool { contentScrolls = found }
    }

    // La única carga permitida es la propia página, que no tiene dirección.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        action.request.url?.scheme == "about" && !action.shouldPerformDownload ? .allow : .cancel
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        response.canShowMIMEType && response.response.url?.scheme == "about" ? .allow : .cancel
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { onStatus("terminated") }

    /// La rueda mueve el tablero salvo que bajo el cursor haya algo que se desplace. Se decide al empezar
    /// el gesto para no cambiar de dueño a la mitad.
    override func scrollWheel(with event: NSEvent) {
        if event.phase == .began || event.phase == .mayBegin || (event.phase.isEmpty && event.momentumPhase.isEmpty) {
            gestureGoesToPage = scrolls || contentScrolls || abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
        }
        if gestureGoesToPage { super.scrollWheel(with: event) } else { nextResponder?.scrollWheel(with: event) }
    }

    /// Sin "Recargar", "Abrir enlace" ni "Descargar": solo copiar.
    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        menu.items.removeAll { $0.identifier?.rawValue != "WKMenuItemIdentifierCopy" }
    }
}

/// `WKUserContentController` retiene a su receptor; esto evita el ciclo.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    private weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}

@MainActor
private enum WidgetPageStyle {
    /// La página llega sin fuentes; estas son las de la app.
    private static let fonts: String = [("Regular", 400), ("Medium", 500), ("SemiBold", 600)].compactMap { face, weight in
        guard let url = Bundle.main.url(forResource: "IBMPlexSans-\(face)", withExtension: "ttf"),
              let data = try? Data(contentsOf: url) else { return nil }
        return "@font-face{font-family:'IBM Plex Sans';font-weight:\(weight);"
            + "src:url(data:font/ttf;base64,\(data.base64EncodedString()))}"
    }.joined()

    static func css(_ fit: WidgetWebCell.Fit) -> String {
        let base = fonts + "html,body{margin:0;font-family:'IBM Plex Sans',sans-serif!important}"
            + "[data-render-status]{width:100%!important}"
        return switch fit {
        case .fill: base + "html,body,#widget-preview{height:100%;overflow:hidden}[data-render-status]{height:100%!important}"
        case .content: base + "html,body{overflow:hidden}"
        case .page: base + "#widget-preview{padding:24px}[data-render-status]{height:auto!important;min-height:calc(100vh - 48px)}"
        }
    }
}
