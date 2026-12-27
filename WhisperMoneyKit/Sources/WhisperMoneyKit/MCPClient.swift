import Foundation

public enum WhisperError: Error, LocalizedError, Equatable {
    case http(Int)
    case unauthorized
    /// 429: demasiadas consultas entre todos los clientes de la cuenta.
    case rateLimited
    case rpc(code: Int, message: String)
    case tool(String)
    case badResponse(String)

    public var errorDescription: String? {
        switch self {
        case .http(let code): return "El servidor respondió HTTP \(code)."
        case .unauthorized: return "Token rechazado por Whisper Money."
        case .rateLimited: return "Whisper Money recibió demasiadas consultas. Espera un minuto y reintenta."
        case .rpc(_, let message): return "Error del servidor MCP: \(message)"
        case .tool(let message): return "Whisper Money devolvió un error: \(message)"
        case .badResponse(let detail): return "Respuesta inesperada: \(detail)"
        }
    }
}

/// Cliente MCP (transporte Streamable HTTP, JSON-RPC 2.0) contra el endpoint `/mcp` de Whisper Money.
///
/// Sin caché de ningún tipo: sesión efímera, sin `URLCache` y cada request ignora caché local y remota.
/// Cada llamada a una herramienta es una consulta en vivo al servidor. Lo único que se comparte es una
/// lectura idéntica que sigue en vuelo: quien la pide mientras viaja recibe esa misma respuesta.
public actor MCPClient {
    public static let protocolVersion = "2025-06-18"

    private let endpoint: URL
    private let token: String
    private let session: URLSession
    private let limiter: RequestLimiter
    /// Con un 429: esperar lo que pida el servidor (app) o fallar enseguida (widget del escritorio, que
    /// tiene poco tiempo para contestar y debe mostrar "Sin conexión").
    private let waitsOutRateLimit: Bool
    private var sessionID: String?
    private var initialized = false
    /// Un solo saludo aunque varias consultas arranquen a la vez.
    private var handshake: Task<Void, Error>?
    private var nextID = 1
    private var inFlight: [String: Flight] = [:]

    private struct Flight {
        let id: UUID
        let task: Task<ToolOutput, Error>
        var waiters: Int
    }

    public init(endpoint: URL, token: String, session: URLSession? = nil, limiter: RequestLimiter = .shared,
                waitsOutRateLimit: Bool = true) {
        self.endpoint = endpoint
        self.token = token
        self.limiter = limiter
        self.waitsOutRateLimit = waitsOutRateLimit
        self.session = session ?? MCPClient.makeUncachedSession()
    }

    public static func makeUncachedSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.timeoutIntervalForRequest = 20
        return URLSession(configuration: config)
    }

    /// Llama una herramienta que escribe. Nunca se comparte ni se repite por un 429, y las lecturas que
    /// ya iban en camino dejan de servirle a quien pregunte después: traerían el estado anterior.
    @discardableResult
    public func callTool(_ name: String, arguments: [String: JSONValue] = [:]) async throws -> Data {
        inFlight.removeAll()
        defer { inFlight.removeAll() }
        return try await callToolRenewingSession(name, arguments: arguments).text
    }

    /// Llama una herramienta de solo lectura. Si la misma consulta ya va en camino, espera esa respuesta.
    /// Con un 429 espera lo que pida el servidor y reintenta una vez.
    public func read(_ name: String, arguments: [String: JSONValue] = [:]) async throws -> ToolOutput {
        let key = name + " " + String(decoding: try Self.stableEncoder.encode(arguments), as: UTF8.self)
        let flight = join(key) {
            try await self.waitingOutRateLimit { try await self.callToolRenewingSession(name, arguments: arguments) }
        }
        return try await withTaskCancellationHandler {
            try await flight.task.value
        } onCancel: {
            Task { await self.leave(key, flight: flight.id) }
        }
    }

    /// Texto de un recurso MCP (`resources/read`).
    public func readResource(uri: String) async throws -> String {
        let result = try await waitingOutRateLimit {
            try await self.renewingSession {
                try await self.request(method: "resources/read", params: .object(["uri": .string(uri)]))
            }
        }
        guard let contents = result["contents"] as? [[String: Any]],
              let text = contents.lazy.compactMap({ $0["text"] as? String }).first
        else { throw WhisperError.badResponse("recurso \(uri) sin texto") }
        return text
    }

    private static let stableEncoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return encoder
    }()

    private func join(_ key: String, start: @escaping @Sendable () async throws -> ToolOutput) -> Flight {
        if inFlight[key] != nil {
            inFlight[key]!.waiters += 1
            return inFlight[key]!
        }
        let id = UUID()
        let task = Task {
            defer { finish(key, flight: id) }
            return try await start()
        }
        let flight = Flight(id: id, task: task, waiters: 1)
        inFlight[key] = flight
        return flight
    }

    private func finish(_ key: String, flight: UUID) {
        if inFlight[key]?.id == flight { inFlight[key] = nil }
    }

    /// Alguien dejó de esperar (salió de la pantalla). Sin nadie esperando, la consulta se cancela y no
    /// gasta turno.
    private func leave(_ key: String, flight: UUID) {
        guard inFlight[key]?.id == flight else { return }
        inFlight[key]!.waiters -= 1
        if inFlight[key]!.waiters <= 0 { inFlight.removeValue(forKey: key)?.task.cancel() }
    }

    /// Herramientas que el token puede usar (`tools/list`). Depende del alcance del token y del plan.
    public func listTools() async throws -> [JSONValue] {
        var tools: [Any] = []
        var cursor: String?
        repeat {   // la lista llega por páginas
            let params = cursor.map { ["cursor": JSONValue.string($0)] } ?? [:]
            let page = try await waitingOutRateLimit {
                try await self.renewingSession { try await self.request(method: "tools/list", params: .object(params)) }
            }
            guard let items = page["tools"] as? [Any] else { throw WhisperError.badResponse("tools/list sin lista") }
            tools += items
            cursor = items.isEmpty ? nil : page["nextCursor"] as? String
        } while cursor != nil
        return try JSONDecoder().decode([JSONValue].self, from: JSONSerialization.data(withJSONObject: tools))
    }

    private func callToolRenewingSession(_ name: String, arguments: [String: JSONValue]) async throws -> ToolOutput {
        let result = try await renewingSession {
            try await self.request(method: "tools/call",
                                   params: .object(["name": .string(name), "arguments": .object(arguments)]))
        }
        return try ToolOutput(result: result)
    }

    /// Lecturas: tras un 429 el ritmo ya quedó en pausa hasta que el servidor acepte; reintenta una vez.
    private func waitingOutRateLimit<T>(_ body: () async throws -> T) async throws -> T {
        do {
            return try await body()
        } catch WhisperError.rateLimited where waitsOutRateLimit {
            return try await body()
        }
    }

    /// Hace el saludo si falta y, si la sesión MCP expiró en el servidor (404), la renegocia una vez.
    private func renewingSession(_ body: () async throws -> [String: Any]) async throws -> [String: Any] {
        try await ensureInitialized()
        let used = sessionID
        do {
            return try await body()
        } catch WhisperError.http(404) where used != nil {
            // Otra consulta pudo renovarla mientras ésta fallaba.
            if sessionID == used { resetSession() }
            try await ensureInitialized()
            return try await body()
        }
    }

    private func resetSession() {
        sessionID = nil
        initialized = false
    }

    private func ensureInitialized() async throws {
        if initialized { return }
        if let handshake { return try await handshake.value }
        let task = Task { try await initialize() }
        handshake = task
        defer { handshake = nil }
        try await task.value
    }

    private func initialize() async throws {
        _ = try await request(method: "initialize", params: .object([
            "protocolVersion": .string(Self.protocolVersion),
            "capabilities": .object([:]),
            "clientInfo": .object(["name": .string("WhisperMac"), "version": .string("0.1.0")]),
        ]))
        try await notify(method: "notifications/initialized")
        initialized = true
    }

    private func baseRequest(body: Data) -> URLRequest {
        var req = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData)
        req.httpMethod = "POST"
        req.httpBody = body
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        if initialized { req.setValue(Self.protocolVersion, forHTTPHeaderField: "MCP-Protocol-Version") }
        if let sessionID { req.setValue(sessionID, forHTTPHeaderField: "Mcp-Session-Id") }
        return req
    }

    private func notify(method: String) async throws {
        let body = try JSONEncoder().encode(RPCMessage(id: nil, method: method, params: nil))
        let (_, response) = try await send(body)
        try await check(response)
    }

    /// Única salida a la red: cada petición HTTP espera su turno.
    private func send(_ body: Data) async throws -> (Data, URLResponse) {
        try await limiter.waitForTurn()
        return try await session.data(for: baseRequest(body: body))
    }

    /// `result` tal cual llegó. Sin modelos intermedios: el de un widget puede pesar varios MB.
    private func request(method: String, params: JSONValue) async throws -> [String: Any] {
        let id = nextID
        nextID += 1
        let body = try JSONEncoder().encode(RPCMessage(id: id, method: method, params: params))
        let (data, response) = try await send(body)
        let http = try await check(response)
        if let sid = http.value(forHTTPHeaderField: "Mcp-Session-Id") { sessionID = sid }

        let contentType = http.value(forHTTPHeaderField: "Content-Type") ?? ""
        let reply = contentType.contains("text/event-stream") ? try Self.parseSSE(data, id: id) : try Self.message(data)
        if let error = reply["error"] as? [String: Any] {
            throw WhisperError.rpc(code: error["code"] as? Int ?? 0, message: error["message"] as? String ?? "sin detalle")
        }
        guard let result = reply["result"] as? [String: Any] else { throw WhisperError.badResponse("sin result en \(method)") }
        return result
    }

    @discardableResult
    private func check(_ response: URLResponse) async throws -> HTTPURLResponse {
        guard let http = response as? HTTPURLResponse else { throw WhisperError.badResponse("no es HTTP") }
        switch http.statusCode {
        case 200..<300: return http
        case 401, 403: throw WhisperError.unauthorized
        case 429:
            if waitsOutRateLimit {
                let seconds = http.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init) ?? 60
                await limiter.pause(for: .seconds(min(max(seconds, 1), 120)))
            }
            throw WhisperError.rateLimited
        default: throw WhisperError.http(http.statusCode)
        }
    }

    private static func message(_ data: Data) throws -> [String: Any] {
        guard let message = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw WhisperError.badResponse("no es un mensaje JSON-RPC")
        }
        return message
    }

    /// Extrae de un stream SSE el mensaje JSON-RPC que responde a `id`.
    static func parseSSE(_ data: Data, id: Int) throws -> [String: Any] {
        let text = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\r\n", with: "\n")
        for event in text.components(separatedBy: "\n\n") {
            let payload = event
                .split(separator: "\n", omittingEmptySubsequences: false)
                .filter { $0.hasPrefix("data:") }
                .map { $0.dropFirst(5).drop(while: { $0 == " " }) }
                .joined(separator: "\n")
            guard !payload.isEmpty,
                  let message = try? message(Data(payload.utf8)),
                  message["id"] as? Int == id
            else { continue }
            return message
        }
        throw WhisperError.badResponse("el stream SSE no trajo la respuesta \(id)")
    }
}

struct RPCMessage: Encodable {
    let jsonrpc = "2.0"
    let id: Int?
    let method: String
    let params: JSONValue?

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(jsonrpc, forKey: .jsonrpc)
        try c.encodeIfPresent(id, forKey: .id)
        try c.encode(method, forKey: .method)
        try c.encodeIfPresent(params, forKey: .params)
    }

    enum CodingKeys: String, CodingKey { case jsonrpc, id, method, params }
}

/// Resultado de una herramienta: su texto (JSON) y lo que el servidor adjunta en `_meta`, cada entrada
/// como JSON sin interpretar.
public struct ToolOutput: Sendable {
    public let text: Data
    public let meta: [String: Data]

    init(result: [String: Any]) throws {
        let content = result["content"] as? [[String: Any]] ?? []
        let text = content.first { $0["type"] as? String == "text" }?["text"] as? String ?? ""
        if result["isError"] as? Bool == true { throw WhisperError.tool(text) }
        self.text = Data(text.utf8)
        meta = try (result["_meta"] as? [String: Any] ?? [:]).mapValues {
            try JSONSerialization.data(withJSONObject: $0, options: [.fragmentsAllowed, .sortedKeys])
        }
    }
}
