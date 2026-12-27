import Foundation

/// Ritmo de peticiones HTTP a Whisper Money. El servidor admite 60 por minuto por usuario y las reparte
/// entre la app, el widget y los asistentes conectados, así que cada proceso se queda en la mitad: al
/// agotarla las peticiones esperan su turno en vez de fallar. Un 429 detiene a todas hasta que el
/// servidor vuelva a aceptar.
public actor RequestLimiter {
    /// Compartido por todas las ventanas y clientes del proceso.
    public static let shared = RequestLimiter(limit: 30, window: .seconds(60))

    private let limit: Int
    private let window: Duration
    private let clock = ContinuousClock()
    /// Salidas de la última ventana, en orden.
    private var turns: [ContinuousClock.Instant] = []
    private var blockedUntil: ContinuousClock.Instant?

    public init(limit: Int, window: Duration) {
        self.limit = limit
        self.window = window
    }

    /// Espera el turno de una petición. Lanza `CancellationError` si la tarea se cancela esperando.
    public func waitForTurn() async throws {
        // El turno se cuenta al salir y no al formarse: tras una pausa siguen saliendo a su ritmo.
        while true {
            try Task.checkCancellation()
            let now = clock.now
            turns.removeAll { $0 + window <= now }
            if let blockedUntil, blockedUntil > now {
                try await clock.sleep(until: blockedUntil)
            } else if turns.count >= limit, let oldest = turns.first {
                try await clock.sleep(until: oldest + window)
            } else {
                turns.append(now)
                return
            }
        }
    }

    /// El servidor contestó 429: nadie más pregunta hasta que pase `delay`.
    public func pause(for delay: Duration) {
        blockedUntil = max(blockedUntil ?? clock.now, clock.now + delay)
    }
}
