import Foundation
import Testing
@testable import WhisperMoneyKit

/// Servidor de mentira en memoria: guarda tableros y puede perder respuestas o tardarse.
@MainActor
private final class FakeDashboards {
    var boards: [(id: String, name: String, widgets: [String])]
    var lists = 0
    var creates = 0
    var pages = 0
    var losesReplies = false
    var rejects = false
    var offline = false
    var listDelay: Duration = .zero

    init(_ boards: [(id: String, name: String, widgets: [String])] = [("d1", "Casa", ["w1"]), ("d2", "Viaje", [])]) {
        self.boards = boards
    }

    private func snapshot() throws -> DashboardsResponse {
        let json: [String: Any] = [
            "default_dashboard_id": NSNull(),
            "dashboards": boards.map { board -> [String: Any] in
                ["id": board.id, "name": board.name, "widgets": board.widgets.enumerated().map { index, widget -> [String: Any] in
                    ["placement_id": "\(board.id)-\(widget)", "dashboard_id": board.id, "widget_id": widget,
                     "system_widget": NSNull(), "width": "1/2", "height": "m", "position": index]
                }]
            },
            "widgets": ["w1", "w2"].map { ["id": $0, "name": $0, "revision": 1] as [String: Any] },
        ]
        return try WhisperDecoder.decode(DashboardsResponse.self, from: JSONSerialization.data(withJSONObject: json))
    }

    private func reply() throws {
        if losesReplies { throw URLError(.timedOut) }
    }

    private struct Unused: Error {}

    func model(preferring id: String? = nil, remember: @escaping (String) -> Void = { _ in }) -> DashboardsModel {
        DashboardsModel(source: DashboardSource(
            dashboards: {
                self.lists += 1
                if self.offline { throw URLError(.notConnectedToInternet) }
                let answer = try self.snapshot()   // lo que había al preguntar
                let delay = self.listDelay
                if delay > .zero { try await Task.sleep(for: delay) }
                return answer
            },
            widget: { _ in throw Unused() },
            page: { self.pages += 1; if self.offline { throw URLError(.notConnectedToInternet) }; return "página" },
            netWorth: { throw Unused() }, cards: { throw Unused() }, cashflow: { throw Unused() },
            labels: { throw Unused() }, savings: { throw Unused() },
            create: { name in
                self.creates += 1
                try await Task.sleep(for: .milliseconds(20))
                if self.rejects { throw WhisperError.tool("El nombre no se admite.") }
                self.boards.append(("nuevo\(self.creates)", name, []))
                try self.reply()
                return "nuevo\(self.creates)"
            },
            place: { widget, board in
                let index = self.boards.firstIndex { $0.id == board }!
                self.boards[index].widgets.append(widget)
                try self.reply()
            },
            remove: { placement, board in
                let index = self.boards.firstIndex { $0.id == board }!
                self.boards[index].widgets.removeAll { "\(board)-\($0)" == placement }
                try self.reply()
            }), preferredID: id, remember: remember)
    }
}

@MainActor
@Suite struct DashboardsModelTests {
    @Test func createSelectsAndRemembersTheNewDashboard() async {
        let server = FakeDashboards()
        var remembered: [String] = []
        let model = server.model { remembered.append($0) }
        await model.load()
        #expect(model.selected?.id == "d1")
        #expect(await model.create(named: "Ahorro"))
        #expect(model.selected?.name == "Ahorro")
        #expect(remembered == ["nuevo1"])
        #expect(model.isEditing)
    }

    /// Si la respuesta se pierde pero el tablero quedó creado, no se reporta como error: reintentar
    /// dejaría un duplicado que desde aquí no se puede borrar.
    @Test func createWithALostReplyFindsTheDashboard() async {
        let server = FakeDashboards()
        server.losesReplies = true
        let model = server.model()
        await model.load()
        #expect(await model.create(named: "Casa"))   // mismo nombre que uno anterior
        #expect(model.selected?.id == "nuevo1")
        #expect(model.notice == nil)
        #expect(server.creates == 1)
    }

    @Test func rejectedCreateSaysWhyAndKeepsTheSelection() async {
        let server = FakeDashboards()
        server.rejects = true
        let model = server.model(preferring: "d2")
        await model.load()
        #expect(await model.create(named: "Casa") == false)
        #expect(model.notice?.contains("El nombre no se admite.") == true)
        #expect(model.selected?.id == "d2")
        #expect(!model.isEditing)
    }

    @Test func aSecondEditIsIgnoredWhileOneIsOnItsWay() async {
        let server = FakeDashboards()
        let model = server.model()
        await model.load()
        async let first = model.create(named: "Uno")
        async let second = model.create(named: "Dos")
        let results = await [first, second]
        #expect(results.filter { $0 }.count == 1)
        #expect(server.creates == 1)
    }

    /// La lista que se pidió antes de quitar un bloque llega después: no lo revive.
    @Test func aListAskedBeforeAnEditIsDiscarded() async throws {
        let server = FakeDashboards()
        let model = server.model()
        await model.load()
        server.listDelay = .milliseconds(150)
        let stale = Task { await model.load() }
        try await Task.sleep(for: .milliseconds(30))
        server.listDelay = .zero
        await model.remove(try #require(model.selected?.blocks.first))
        #expect(model.selected?.widgets.isEmpty == true)
        await stale.value
        #expect(model.selected?.widgets.isEmpty == true)
        #expect(!model.isLoading)
    }

    @Test func editingReadsTheListOnceAndDoesNotRefreshBlocks() async {
        let server = FakeDashboards()
        let model = server.model()
        await model.load()
        #expect(model.placeable.map(\.id) == ["w2"])
        await model.place(model.placeable[0])
        #expect(server.lists == 2)
        #expect(model.refreshes == 0)
        #expect(model.placeable.isEmpty)
        await model.refresh()
        #expect(model.refreshes == 1)
    }

    @Test func aFailedListShowsTheErrorAndNothingOld() async {
        let server = FakeDashboards()
        let model = server.model()
        await model.load()
        server.offline = true
        await model.load()
        #expect(model.response == nil)
        #expect(model.error != nil)
        #expect(!model.canCreate && !model.canPlace)
        server.offline = false
        await model.load()
        #expect(model.error == nil && model.selected?.id == "d1")
    }

    @Test func widgetPageIsAskedOnceButNotAfterAFailure() async throws {
        let server = FakeDashboards()
        let model = server.model()
        server.offline = true
        await #expect(throws: (any Error).self) { try await model.widgetPage() }
        server.offline = false
        async let a = model.widgetPage()
        async let b = model.widgetPage()
        _ = try await (a, b)
        #expect(server.pages == 2)
    }

    @Test func releasesOnlyWebCellsOutOfView() {
        let model = FakeDashboards().model()
        for index in 1...10 { model.cell("c\(index)", isVisible: true) }
        #expect((1...10).allSatisfy { model.isLive("c\($0)") })   // a la vista nunca se sueltan
        for index in 1...10 { model.cell("c\(index)", isVisible: false) }
        #expect((1...10).filter { model.isLive("c\($0)") } == Array(3...10))
        model.cell("c1", isVisible: true)
        #expect(model.isLive("c1") && !model.isLive("c3"))
        model.forget("c1")
        #expect(!model.isLive("c1"))
    }
}
