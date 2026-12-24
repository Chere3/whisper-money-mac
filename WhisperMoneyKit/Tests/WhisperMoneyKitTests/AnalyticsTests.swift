import Foundation
import Testing
@testable import WhisperMoneyKit

// Fixtures sintéticos con la forma de get_cashflow / spending_by_label / aggregate_transactions.

@Test func decodesCashflowExpenseSplitAndBudgets() throws {
    let json = """
    {"currency":"MXN","summary":{
      "current":{"income":100,"expense":-90,"net":10,"savings_rate":10.0,"savings":0,"investments":0,"reserved":40,
       "fixed_expense":-50,"variable_expense":-30,"general_expense":-10,
       "budgets":[{"budget_id":"b1","budget_period_id":"p1","name":"Renta","start_date":"2026-01-01","end_date":"2026-01-31",
        "expense_type":"fixed","allocated":50,"spent":50,"margin":0}]},
      "previous":{"income":100,"expense":-80,"net":20,"savings_rate":20.0,"savings":0,"investments":0,
       "fixed_expense":-50,"variable_expense":-20,"general_expense":-10}},
     "sankey":{"income_categories":[],"expense_categories":[],"total_income":100,"total_expense":90},
     "trend":{"data":[]}}
    """
    let r = try WhisperDecoder.decode(CashflowResponse.self, from: Data(json.utf8))
    let current = r.summary.current
    #expect(current.hasExpenseSplit)
    #expect(current.fixedExpense! + current.variableExpense! + current.generalExpense! == current.expense)
    #expect(current.reserved == 40)
    #expect(current.budgets?.first?.isFixed == true)
    #expect(r.summary.previous.budgets == nil)
    #expect(r.summary.previous.reserved == nil)
}

@Test func decodesCashflowWithoutSplit() throws {
    let json = """
    {"summary":{"current":{"income":1,"expense":1,"net":0,"savings_rate":null,"savings":0,"investments":0},
     "previous":{"income":1,"expense":1,"net":0,"savings_rate":null,"savings":0,"investments":0}},
     "sankey":{"income_categories":[],"expense_categories":[],"total_income":1,"total_expense":1},"trend":{"data":[]}}
    """
    let r = try WhisperDecoder.decode(CashflowResponse.self, from: Data(json.utf8))
    #expect(!r.summary.current.hasExpenseSplit)
}

@Test func decodesLabelSpendingAndLabels() throws {
    let spending = """
    {"currency":"MXN","total":3000,"total_formatted":"$30.00","previous_from":"2025-12-01","previous_to":"2025-12-31",
     "labels":[{"label_id":"l1","name":"Viaje","color":"blue","amount":2000,"amount_formatted":"$20.00","previous_amount":500}]}
    """
    let s = try WhisperDecoder.decode(LabelSpendingResponse.self, from: Data(spending.utf8))
    #expect(s.labels.first?.previousAmount == 500)

    let labels = """
    {"space_id":"s1","labels":[{"id":"l1","name":"Viaje","color":"blue","archived":false,"archived_at":null},
     {"id":"l2","name":"Viejo","color":"gray","archived":true,"archived_at":"2026-01-01T00:00:00Z"}]}
    """
    let l = try WhisperDecoder.decode(LabelsResponse.self, from: Data(labels.utf8))
    #expect(l.labels.map(\.isArchived) == [false, true])
}

@Test func decodesAggregateBucketsByPeriod() throws {
    let json = """
    {"space_id":"s1","group_by":["day"],"metrics":["sum","count"],"from":"2026-01-05","to":"2026-01-06",
     "buckets":[{"day":"2026-01-05","currency":"MXN","sum":-1500,"count":2,"sum_formatted":"-$15.00"},
                {"day":"2026-01-06","currency":"USD","sum":-100,"count":1}]}
    """
    let r = try WhisperDecoder.decode(AggregateResponse.self, from: Data(json.utf8))
    #expect(r.buckets.map(\.period) == ["2026-01-05", "2026-01-06"])
    #expect(r.buckets[0].sum == -1500)
}

@Test func spendingCalendarBuildsMondayWeeksAndLevels() throws {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "America/Mexico_City")!
    // Miércoles 7 de enero de 2026.
    let end = cal.date(from: DateComponents(year: 2026, month: 1, day: 7))!
    let buckets: [AggregateResponse.Bucket] = [
        .init(period: "2026-01-05", currency: "MXN", sum: -1000, count: 1),   // lunes
        .init(period: "2026-01-07", currency: "MXN", sum: -4000, count: 3),   // miércoles (máximo)
        .init(period: "2026-01-06", currency: "MXN", sum: 500, count: 1),     // reembolso: cuenta como 0
        .init(period: "2026-01-07", currency: "USD", sum: -9999, count: 1),   // otra moneda: fuera
        .init(period: "2026-01-09", currency: "MXN", sum: -9000, count: 1),   // futuro: fuera del máximo
    ]
    let grid = SpendingCalendar(buckets: buckets, currency: "MXN", weeks: 2, end: end, calendar: cal)
    #expect(grid.weeks.count == 2)
    #expect(grid.weeks.allSatisfy { $0.count == 7 })
    #expect(grid.weeks[0][0].date == "2025-12-29")          // lunes de la semana anterior
    let thisWeek = grid.weeks[1]
    #expect(thisWeek[0].date == "2026-01-05")
    #expect(thisWeek[0].level == 0.25)
    #expect(thisWeek[1].amount == 0)
    #expect(thisWeek[2].level == 1)
    #expect(thisWeek[2].count == 3)
    #expect(thisWeek[4].level == nil)                       // viernes 9: futuro
    #expect(grid.maxAmount == 4000)
    #expect(grid.total == 5000)
}
