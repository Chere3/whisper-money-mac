import Foundation
import Testing
@testable import WhisperMoneyKit

// Fixtures sintéticos con la forma de list_accounts / get_credit_card_usage (montos inventados).

@Test func decodesCreditCardFieldsOnAccounts() throws {
    let json = """
    {"space_id":"s1","accounts":[
     {"id":"c1","name":"Oro","type":"credit_card","currency":"MXN","bank":"Banco","is_connected":true,"ownership_percentage":100,
      "credit_card_detail":{"statement_closing_date":"2026-01-05","payment_due_date":"2026-01-25","statement_frequency":"monthly","credit_limit":2000000},
      "credit_card_statement":{
        "next_payment":{"period_from":"2025-12-06","closing_date":"2026-01-05","due_date":"2026-01-25","amount":300000,"is_final":true,"paid":100000},
        "current_cycle":{"period_from":"2026-01-06","closing_date":"2026-02-05","due_date":"2026-02-25","amount":50000},
        "payments":[{"transaction_id":"t1","date":"2026-01-10","amount":100000,"period_from":"2025-12-06","closing_date":"2026-01-05","due_date":"2026-01-25"}],
        "previous_statement":{"period_from":"2025-11-06","closing_date":"2025-12-05","due_date":"2025-12-25","purchases":250000,"paid":250000,"pending":0,"has_recorded_purchases":true}},
      "credit_card_usage":{"limit":2000000,"used":250000,"available":1750000,"period_from":"2025-12-06","period_to":"2026-01-12"}},
     {"id":"c2","name":"Sin límite","type":"credit_card","currency":"MXN","bank":null,"is_connected":false,
      "credit_card_detail":null,"credit_card_statement":null,
      "credit_card_usage":{"limit":null,"used":90000,"available":null,"period_from":"2026-01-01","period_to":"2026-01-12"}},
     {"id":"a1","name":"Nómina","type":"checking","currency":"MXN","bank":"Banco","is_connected":true}
    ]}
    """
    let r = try WhisperDecoder.decode(AccountsResponse.self, from: Data(json.utf8))
    let gold = r.accounts[0]
    #expect(gold.isCreditCard)
    #expect(gold.creditCardDetail?.creditLimit == 2_000_000)
    let next = try #require(gold.creditCardStatement?.nextPayment)
    #expect(next.remaining == 200_000)
    #expect(next.isFinal == true)
    #expect(gold.creditCardStatement?.payments?.count == 1)
    #expect(gold.creditCardUsage?.fraction == 0.125)
    #expect(gold.creditCardUsage?.isOverLimit == false)

    let noLimit = try #require(r.accounts[1].creditCardUsage)
    #expect(noLimit.fraction == nil)
    #expect(noLimit.isOverLimit == false)
    #expect(r.accounts[2].creditCardUsage == nil)
    #expect(!r.accounts[2].isCreditCard)
}

@Test func decodesCreditCardUsageSeries() throws {
    let json = """
    {"credit_cards":[{"account_id":"c1","name":"Oro","currency":"MXN","limit":100000,"used":120000,"available":-20000,
      "period_from":"2026-01-01","period_to":"2026-01-03","used_formatted":"$1,200.00",
      "daily":[{"date":"2026-01-01","used":0},{"date":"2026-01-02","used":80000},{"date":"2026-01-03","used":120000}]}]}
    """
    let r = try WhisperDecoder.decode(CreditCardUsageResponse.self, from: Data(json.utf8))
    let card = try #require(r.creditCards.first)
    #expect(card.daily?.count == 3)
    #expect(card.usage.isOverLimit)
    #expect(card.usage.fraction == 1.2)
}

@Test func nextPaymentRemainingNeverNegative() throws {
    let json = #"{"amount":100,"paid":250}"#
    let p = try WhisperDecoder.decode(CreditCardStatement.NextPayment.self, from: Data(json.utf8))
    #expect(p.remaining == 0)
}
