import Foundation
import Testing
@testable import WhisperMoneyKit

@Test func splitPartsPutTheRestFirstWithTheOriginalSign() throws {
    let parts = try TransactionSplit.parts(total: -10_000, restCategoryID: "food",
                                           extra: [(3_000, "home"), (2_500, nil)], labelIDs: ["l1"])
    #expect(parts.map(\.amount) == [-4_500, -3_000, -2_500])
    #expect(parts.map(\.amount).reduce(0, +) == -10_000)
    #expect(parts.map(\.categoryID) == ["food", "home", nil])
    #expect(parts.allSatisfy { $0.labelIDs == ["l1"] })

    let income = try TransactionSplit.parts(total: 900, restCategoryID: nil, extra: [(100, nil)])
    #expect(income.map(\.amount) == [800, 100])
}

@Test func splitRejectsInvalidParts() {
    #expect(throws: TransactionSplit.Problem.tooFewParts) {
        try TransactionSplit.parts(total: -100, restCategoryID: nil, extra: [])
    }
    #expect(throws: TransactionSplit.Problem.emptyPart) {
        try TransactionSplit.parts(total: -100, restCategoryID: nil, extra: [(0, nil)])
    }
    #expect(throws: TransactionSplit.Problem.nothingLeft) {
        try TransactionSplit.parts(total: -100, restCategoryID: nil, extra: [(60, nil), (40, nil)])
    }
    #expect(throws: TransactionSplit.Problem.tooManyParts) {
        try TransactionSplit.parts(total: -10_000, restCategoryID: nil, extra: Array(repeating: (1, nil), count: 20))
    }
}

@Test func decodesTransactionEditFields() throws {
    let json = """
    {"count":2,"space_id":"s1","transactions":[
     {"id":"t1","date":"2026-01-02","description":"Súper","amount":-1000,"currency":"MXN","category_id":null,"category":null,
      "category_source":null,"account_id":"a1","account":"Nómina","source":"manually_created","creditor_name":null,
      "debtor_name":null,"notes":"con tarjeta","split_parent_id":null,"labels":[]},
     {"id":"t2","date":"2026-01-02","description":"Súper","amount":-500,"currency":"MXN","category_id":"c1","category":"Comida",
      "account_id":"a1","account":"Nómina","source":"imported","notes":null,"split_parent_id":"t0","labels":[{"id":"l1","name":"Casa"}]}]}
    """
    let r = try WhisperDecoder.decode(TransactionsResponse.self, from: Data(json.utf8))
    #expect(r.transactions[0].isManual)
    #expect(!r.transactions[0].isSplitPart)
    #expect(r.transactions[0].notes == "con tarjeta")
    #expect(!r.transactions[1].isManual)
    #expect(r.transactions[1].isSplitPart)
}

@Test func labelFilterIsSentAsLabelIDs() {
    var filter = TransactionFilter()
    filter.labelIDs = ["l1", "l2"]
    #expect(filter.arguments["label_ids"] == .array([.string("l1"), .string("l2")]))
    #expect(TransactionFilter().arguments["label_ids"] == nil)
}

extension HandshakeTests {
    @Test func writeToolsSendTheServerSchema() async throws {
        FakeMCPServer.toolCalls = []
        let service = makeService()
        try await service.categorize(transactionID: "t1", categoryID: nil)
        try await service.categorize(transactionID: "t1", categoryID: "c1")
        try await service.label(transactionID: "t1", add: ["l1"], remove: [])
        try await service.label(transactionID: "t1", add: [], remove: [])          // no-op: no llama
        try await service.setNotes(transactionID: "t1", notes: "  ")
        try await service.deleteTransaction(id: "t1")
        try await service.split(transactionID: "t1", parts: [.init(amount: -60, categoryID: "c1", labelIDs: ["l1"]),
                                                            .init(amount: -40, categoryID: nil)])
        try await service.mergeSplits(partID: "p1")
        #expect(FakeMCPServer.toolCalls.map(\.name) == [
            "categorize_transaction", "categorize_transaction", "label_transaction", "update_transaction",
            "delete_transaction", "split_transaction", "merge_transaction_splits",
        ])
        #expect(FakeMCPServer.toolCalls.map(\.arguments) == [
            #"{"category_id":null,"transaction_id":"t1"}"#,
            #"{"category_id":"c1","transaction_id":"t1"}"#,
            #"{"add_label_ids":["l1"],"transaction_id":"t1"}"#,
            #"{"notes":null,"transaction_id":"t1"}"#,
            #"{"transaction_id":"t1"}"#,
            #"{"splits":[{"amount":-60,"category_id":"c1","label_ids":["l1"]},{"amount":-40}],"transaction_id":"t1"}"#,
            #"{"transaction_id":"p1"}"#,
        ])
    }
}

extension HandshakeTests {
    @Test func spaceGoesOnlyToSpaceScopedTools() async throws {
        FakeMCPServer.toolCalls = []
        let shared = makeService().inSpace("sp2")
        _ = try await shared.budgets()                                  // toda la cuenta: sin space
        try await shared.categorize(transactionID: "t1", categoryID: "c1")
        _ = try await makeService().budgets()                           // personal: nunca manda space
        try await makeService().deleteTransaction(id: "t1")
        #expect(FakeMCPServer.toolCalls.map(\.arguments) == [
            "{}",
            #"{"category_id":"c1","space":"sp2","transaction_id":"t1"}"#,
            "{}",
            #"{"transaction_id":"t1"}"#,
        ])
    }
}
