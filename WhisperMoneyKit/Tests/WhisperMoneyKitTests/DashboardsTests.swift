import Foundation
import Testing
@testable import WhisperMoneyKit

// Fixtures sintéticos con la forma de `list_dashboards` y `get_widget`.

private let customDashboardsJSON = """
{"default_dashboard_id":null,"dashboards":[
 {"id":"d1","name":"Casa","is_default":false,"widgets":[
  {"placement_id":"p2","dashboard_id":"d1","widget_id":"w1","system_widget":null,"width":"1/3","height":"a","position":2},
  {"placement_id":"p1","dashboard_id":"d1","widget_id":null,"system_widget":"net-worth","width":"1/1","height":"l","position":1},
  {"placement_id":"p3","dashboard_id":"d1","widget_id":null,"system_widget":"del-futuro","width":"2/5","height":"xl","position":3}]},
 {"id":"d2","name":"Vacío","is_default":false,"widgets":[]}],
 "widgets":[{"id":"w1","name":"Metas","revision":3,"created_via":"mcp",
  "size":{"width":"1/3","height":"a"},"last_error":null,"placements":[]}]}
"""

@Test func decodesDashboardsAndKeepsUnknownBlocks() throws {
    let r = try WhisperDecoder.decode(DashboardsResponse.self, from: Data(customDashboardsJSON.utf8))
    let home = try #require(r.dashboard(preferring: nil))
    #expect(home.id == "d1")
    #expect(home.blocks.map(\.kind) == [.system(.netWorth), .user("w1"), .unknown("del-futuro")])
    #expect(home.blocks[1].size == BlockSize(width: .third, height: .auto))
    #expect(home.blocks[2].size == BlockSize(width: .full, height: .medium))
    #expect(r.widget("w1")?.name == "Metas")
}

/// Un tamaño guardado que el widget dejó de admitir se dibuja con el predeterminado, como en la web.
@Test func blockFallsBackToASizeTheWidgetAdmits() throws {
    func size(_ rules: String) throws -> BlockSize {
        let json = customDashboardsJSON.replacingOccurrences(of: #""size":{"width":"1/3","height":"a"}"#, with: "\"size\":\(rules)")
        let r = try WhisperDecoder.decode(DashboardsResponse.self, from: Data(json.utf8))
        return r.size(of: r.dashboards[0].blocks[1])
    }
    #expect(try size(#"{"width":"1/3","height":"a"}"#) == BlockSize(width: .third, height: .auto))
    #expect(try size(#"{"width":"1/2","height":"m"}"#) == BlockSize(width: .half, height: .medium))
    #expect(try size(#"{"width":"1/2","height":"m","allowed_widths":["1/3","1/2"],"allowed_heights":["m","a"]}"#)
            == BlockSize(width: .third, height: .auto))
}

@Test func picksRememberedThenDefaultThenFirstDashboard() throws {
    let withDefault = customDashboardsJSON.replacingOccurrences(of: #""default_dashboard_id":null"#,
                                                          with: #""default_dashboard_id":"d2""#)
    let r = try WhisperDecoder.decode(DashboardsResponse.self, from: Data(withDefault.utf8))
    #expect(r.dashboard(preferring: "d1")?.id == "d1")
    #expect(r.dashboard(preferring: "borrado")?.id == "d2")
    let none = try WhisperDecoder.decode(DashboardsResponse.self,
                                         from: Data(#"{"default_dashboard_id":null,"dashboards":[],"widgets":[]}"#.utf8))
    #expect(none.dashboard(preferring: "d1") == nil)
}

@Test func gridMatchesTheWebAtEachWidth() {
    let widths: [BlockWidth] = [.third, .full, .third, .third, .half, .half]
    func at(_ available: Double) -> [[Int]] {
        DashboardGrid(widths: widths, available: available).cells.map { [$0.row, $0.column, $0.span] }
    }
    // Ancho: los tercios 2 y 3 llenan el hueco que dejó el primero (acomodo denso).
    #expect(at(1232) == [[0, 0, 4], [1, 0, 12], [0, 4, 4], [0, 8, 4], [2, 0, 6], [2, 6, 6]])
    // Tableta: un tercio ocupa media fila.
    #expect(at(700) == [[0, 0, 6], [1, 0, 12], [0, 6, 6], [2, 0, 6], [2, 6, 6], [3, 0, 6]])
    // Angosto: cada bloque en su fila.
    #expect(at(671) == (0..<6).map { [$0, 0, 12] })
    #expect(DashboardGrid(widths: widths, available: 1232).rowCount == 3)
    #expect(DashboardGrid(widths: [], available: 1232).rowCount == 0)
    #expect(DashboardGrid.width(span: 4, available: 1232).rounded() == 395)
}

@Test func netWorthCarriesAccountInfoAcrossSpaces() throws {
    let json = """
    {"current":{"current":0,"previous":0,"currency_code":"MXN"},"evolution":{"data":[],"accounts":{
      "a":{"id":"a","name":"Visible","type":"savings","currency_code":"MXN","bank":{"id":"b","name":"Banco","logo":null},
           "hidden_on_dashboard":false,"archived_at":null},
      "b":{"id":"b","name":"Oculta","type":"loan","currency_code":"MXN","bank":null,"hidden_on_dashboard":true,"archived_at":null}}}}
    """
    let r = try WhisperDecoder.decode(NetWorthResponse.self, from: Data(json.utf8))
    #expect(r.evolution.accounts["a"]?.isShownOnDashboard == true)
    #expect(r.evolution.accounts["a"]?.bank?.name == "Banco")
    #expect(r.evolution.accounts["b"]?.isShownOnDashboard == false)
    let empty = json.replacingOccurrences(of: #""accounts":\{[\s\S]*\}\}\}"#, with: #""accounts":[]}}"#, options: .regularExpression)
    #expect(try WhisperDecoder.decode(NetWorthResponse.self, from: Data(empty.utf8)).evolution.accounts.isEmpty)
}

private func preview(_ overrides: [String: Any] = [:]) throws -> WidgetPreview {
    let base: [String: Any] = ["widget_id": "w1", "name": "Metas", "revision": 3, "js": "export default 1",
                               "size": ["width": "1/1", "height": "l"], "frame": "card", "data": ["a": 0.1, "ok": true],
                               "lazy_data": [String: Any](), "data_too_large": false, "failures": [Any]()]
    return try WidgetPreview(payload: JSONSerialization.data(withJSONObject: base.merging(overrides) { $1 }))
}

@Test func widgetPreviewReadsWhatDecidesTheCell() throws {
    #expect(try preview().loadsOnDemand == false)
    #expect(try preview(["lazy_data": ["detalle": [1]]]).loadsOnDemand)
    #expect(try preview(["failures": [["key": "detalle", "status": 422, "message": "x", "lazy": true]]]).loadsOnDemand)
    #expect(try preview(["data": NSNull(), "data_too_large": true]).isTooLarge)
    let failing = try preview(["failures": [
        ["key": "detalle", "status": 422, "message": "x", "lazy": true],
        ["key": "saldo", "status": 429, "message": "Too Many Attempts.", "lazy": false],
    ]])
    #expect(failing.blockingFailure?.key == "saldo")
    #expect(failing.blockingFailure?.status == 429)
    #expect(try preview(["failures": [["key": "detalle", "status": 500, "message": "x", "lazy": true]]]).blockingFailure == nil)
    #expect(throws: WidgetPreviewUnsupported.self) { try WidgetPreview(payload: Data("{}".utf8)) }
}

@Test func renderRequestOverridesSizeOnBothSides() throws {
    let text = try preview(["name": "a\u{2028}b"])
        .renderRequest(size: .init(width: .third, height: .auto), width: 395, compact: false, dark: true)
    #expect(!text.contains("\u{2028}"))
    let json = try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    let payload = try #require(json["payload"] as? [String: Any])
    #expect(payload["size"] as? [String: String] == ["width": "1/3", "height": "a"])
    #expect((payload["data"] as? [String: Any])?["ok"] as? Bool == true)
    #expect(json["theme"] as? String == "dark")
    let cell = try #require(json["cell"] as? [String: Any])
    #expect(cell["width"] as? Int == 395)
    #expect(cell["height"] is NSNull)

    func cellOf(compact: Bool) throws -> [String: Any]? {
        let text = try preview().renderRequest(size: .init(width: .half, height: .medium), width: 500, compact: compact, dark: false)
        return (try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])?["cell"] as? [String: Any]
    }
    #expect(try cellOf(compact: false)?["height"] as? Int == 256)
    #expect(try cellOf(compact: true)?["height"] is NSNull)
    #expect(try cellOf(compact: true)?["min_height"] as? Int == 256)
}

// MARK: Ritmo de peticiones

@Test func limiterDelaysOnlyPastTheLimit() async throws {
    let limiter = RequestLimiter(limit: 3, window: .milliseconds(300))
    let clock = ContinuousClock()
    let start = clock.now
    for _ in 0..<3 { try await limiter.waitForTurn() }
    #expect(clock.now - start < .milliseconds(150))
    try await limiter.waitForTurn()
    #expect(clock.now - start >= .milliseconds(290))
}

@Test func limiterPausesAndGivesBackCancelledTurns() async throws {
    let limiter = RequestLimiter(limit: 2, window: .milliseconds(400))
    let clock = ContinuousClock()
    let start = clock.now
    try await limiter.waitForTurn()
    try await limiter.waitForTurn()
    let queued = Task { try await limiter.waitForTurn() }
    try await Task.sleep(for: .milliseconds(30))
    queued.cancel()
    await #expect(throws: CancellationError.self) { try await queued.value }
    try await limiter.waitForTurn()
    #expect(clock.now - start < .milliseconds(700))   // no esperó una ventana extra

    let fresh = RequestLimiter(limit: 10, window: .seconds(60))
    await fresh.pause(for: .milliseconds(200))
    let paused = clock.now
    try await fresh.waitForTurn()
    #expect(clock.now - paused >= .milliseconds(190))
}

/// Una pausa más larga que la ventana no debe soltar juntas a todas las que esperaban.
@Test func limiterKeepsItsPaceAfterALongPause() async throws {
    let window = Duration.milliseconds(300)
    let limiter = RequestLimiter(limit: 2, window: window)
    let clock = ContinuousClock()
    await limiter.pause(for: .milliseconds(1000))
    let sent = try await withThrowingTaskGroup(of: ContinuousClock.Instant.self) { group in
        for _ in 0..<6 { group.addTask { try await limiter.waitForTurn(); return clock.now } }
        return try await group.reduce(into: []) { $0.append($1) }.sorted()
    }
    #expect(sent.count == 6)
    for index in 2..<sent.count { #expect(sent[index] - sent[index - 2] >= .milliseconds(250)) }
}

// MARK: Contra un servidor MCP simulado

/// Contesta lo que diga `reply` por herramienta o método; lleva su propia bitácora.
private final class DashboardServer: URLProtocol, @unchecked Sendable {
    struct Reply { var status = 200; var headers: [String: String] = [:]; var result: [String: Any] = [:]; var delay = 0.0 }
    nonisolated(unsafe) static var reply: (String, [String: Any]) -> Reply = { _, _ in Reply() }
    nonisolated(unsafe) static var calls: [(name: String, params: [String: Any])] = []
    static let lock = NSLock()

    static func names() -> [String] { lock.withLock { calls.map(\.name) } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let body = request.httpBody ?? FakeMCPServer.readAll(request.httpBodyStream)
        let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
        let params = json["params"] as? [String: Any] ?? [:]
        let method = json["method"] as? String ?? ""
        let name = method == "tools/call" ? params["name"] as? String ?? "" : method
        let reply: Reply = Self.lock.withLock {
            Self.calls.append((name, method == "tools/call" ? params["arguments"] as? [String: Any] ?? [:] : params))
            return Self.reply(name, params)
        }
        let payload = try! JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": json["id"] ?? NSNull(),
                                                                   "result": reply.result])
        let me = self
        DispatchQueue.global().asyncAfter(deadline: .now() + reply.delay) {
            let response = HTTPURLResponse(url: me.request.url!, statusCode: reply.status, httpVersion: "HTTP/1.1",
                                           headerFields: ["Content-Type": "application/json"].merging(reply.headers) { $1 })!
            me.client?.urlProtocol(me, didReceive: response, cacheStoragePolicy: .notAllowed)
            me.client?.urlProtocol(me, didLoad: payload)
            me.client?.urlProtocolDidFinishLoading(me)
        }
    }

    static func service(waitsOutRateLimit: Bool = true,
                        _ reply: @escaping (String, [String: Any]) -> Reply) -> WhisperService {
        lock.withLock { calls = []; Self.reply = reply }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DashboardServer.self]
        return WhisperService(client: MCPClient(endpoint: URL(string: "https://example.invalid/mcp")!, token: "tkn",
                                                session: URLSession(configuration: config),
                                                limiter: RequestLimiter(limit: 1000, window: .seconds(60)),
                                                waitsOutRateLimit: waitsOutRateLimit))
    }

    static func text(_ json: String, meta: [String: Any]? = nil) -> [String: Any] {
        var result: [String: Any] = ["content": [["type": "text", "text": json]]]
        if let meta { result["_meta"] = meta }
        return result
    }
}

@Suite(.serialized) struct DashboardServerTests {
    @Test func readsWidgetMetaAndPreviewPage() async throws {
        nonisolated(unsafe) var page = #"<div id="widget-preview"></div><script>window.__whisperMoneyRender</script>"#
        let service = DashboardServer.service { name, _ in
            switch name {
            case "get_widget":
                .init(result: DashboardServer.text("{}", meta: [WidgetPreview.metaKey: ["js": "x", "name": "Metas", "revision": 2, "data": [String: Any]()]]))
            case "resources/read":
                .init(result: ["contents": [["uri": WidgetPreview.pageURI, "mimeType": "text/html", "text": page]]])
            default: .init()
            }
        }
        #expect(try await service.widgetPreview(id: "w1").name == "Metas")
        #expect(try await service.widgetPreviewPage() == page)
        page = "<p>The widget preview is not available right now.</p>"
        await #expect(throws: WidgetPreviewUnsupported.self) { try await service.widgetPreviewPage() }
        let read = DashboardServer.calls.first { $0.name == "resources/read" }
        #expect(read?.params["uri"] as? String == "ui://whisper-money/widget-preview")
    }

    @Test func listsToolsAcrossPages() async throws {
        let service = DashboardServer.service { _, params in
            params["cursor"] as? String == "2" ? .init(result: ["tools": [["name": "b"]]])
                : .init(result: ["tools": [["name": "a"]], "nextCursor": "2"])
        }
        #expect(try await service.client.listTools() == [.object(["name": .string("a")]), .object(["name": .string("b")])])
    }

    @Test func oldServerWithoutMetaSaysSo() async {
        let service = DashboardServer.service { _, _ in .init(result: DashboardServer.text("{}")) }
        await #expect(throws: WidgetPreviewUnsupported.self) { try await service.widgetPreview(id: "w1") }
    }

    /// Bloques que piden lo mismo a la vez comparten la consulta y el saludo; una posterior es otra llamada.
    @Test func joinsIdenticalReadsOnlyWhileInFlight() async throws {
        let service = DashboardServer.service { name, _ in
            .init(result: DashboardServer.text(customDashboardsJSON), delay: name == "list_dashboards" ? 0.1 : 0)
        }
        async let a = service.dashboards()
        async let b = service.dashboards()
        async let c = service.inSpace("otro").dashboards()
        _ = try await (a, b, c)
        #expect(DashboardServer.names() == ["initialize", "notifications/initialized", "list_dashboards"])
        _ = try await service.dashboards()
        #expect(DashboardServer.names().filter { $0 == "list_dashboards" }.count == 2)
    }

    /// Una lectura que salió antes de editar no puede contestarle a la que se pide después.
    @Test func readAfterWriteDoesNotJoinAnOlderRead() async throws {
        let service = DashboardServer.service { name, _ in
            .init(result: DashboardServer.text(name == "list_dashboards" ? customDashboardsJSON : "{}"),
                  delay: name == "list_dashboards" ? 0.2 : 0)
        }
        async let stale = service.dashboards()
        try await Task.sleep(for: .milliseconds(80))
        try await service.placeWidget("w1", onDashboard: "d1")
        _ = try await service.dashboards()
        _ = try await stale
        #expect(DashboardServer.names().filter { $0 == "list_dashboards" }.count == 2)
    }

    @Test func leavingCancelsAReadNobodyWaitsFor() async throws {
        let service = DashboardServer.service { name, _ in
            .init(result: DashboardServer.text(customDashboardsJSON), delay: name == "list_dashboards" ? 5 : 0)
        }
        let task = Task { try await service.dashboards() }
        try await Task.sleep(for: .milliseconds(100))
        let start = ContinuousClock.now
        task.cancel()
        await #expect(throws: (any Error).self) { try await task.value }
        #expect(ContinuousClock.now - start < .seconds(1))
    }

    @Test func honoursRetryAfterOnReadsButNeverRepeatsWrites() async throws {
        nonisolated(unsafe) var rejected = false
        let service = DashboardServer.service { name, _ in
            if name == "list_dashboards", !rejected {
                rejected = true
                return .init(status: 429, headers: ["Retry-After": "1"])
            }
            return name == "place_widget" ? .init(status: 429, headers: ["Retry-After": "1"])
                : .init(result: DashboardServer.text(customDashboardsJSON))
        }
        let start = ContinuousClock.now
        _ = try await service.dashboards()
        #expect(ContinuousClock.now - start >= .milliseconds(950))
        await #expect(throws: WhisperError.rateLimited) { try await service.placeWidget("w1", onDashboard: "d1") }
        #expect(DashboardServer.names().filter { $0 == "place_widget" }.count == 1)
    }

    /// El widget del escritorio falla enseguida para mostrar "Sin conexión".
    @Test func desktopWidgetDoesNotWaitOutA429() async throws {
        let service = DashboardServer.service(waitsOutRateLimit: false) { name, _ in
            .init(status: name == "list_dashboards" ? 429 : 200, headers: ["Retry-After": "30"])
        }
        let start = ContinuousClock.now
        await #expect(throws: WhisperError.rateLimited) { try await service.dashboards() }
        await #expect(throws: WhisperError.rateLimited) { try await service.dashboards() }
        #expect(ContinuousClock.now - start < .seconds(2))
    }

    @Test func writesSendExactlyTheirArguments() async throws {
        let service = DashboardServer.service { _, _ in
            .init(result: DashboardServer.text(#"{"id":"nuevo","name":"Casa","url":"https://example.invalid"}"#))
        }.inSpace("s1")
        #expect(try await service.createDashboard(name: "Casa") == "nuevo")
        try await service.placeWidget("w1", onDashboard: "d1")
        try await service.removeBlock("p1", fromDashboard: "d1")
        let writes = DashboardServer.calls.suffix(3).map { ($0.name, $0.params as? [String: String]) }
        #expect(writes[0].0 == "create_dashboard" && writes[0].1 == ["name": "Casa"])
        #expect(writes[1].0 == "place_widget" && writes[1].1 == ["dashboard_id": "d1", "widget_id": "w1"])
        #expect(writes[2].0 == "remove_widget" && writes[2].1 == ["dashboard_id": "d1", "placement_id": "p1"])
    }
}
