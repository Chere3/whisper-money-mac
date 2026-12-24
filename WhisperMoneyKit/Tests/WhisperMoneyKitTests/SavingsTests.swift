import Foundation
import Testing
@testable import WhisperMoneyKit

// Fixtures sintéticos con la forma de list_savings_goals / get_monthly_savings (montos inventados).

@Test func decodesOneOffAndMonthlyGoals() throws {
    let json = """
    {"currency":"MXN","savings_goals":[
     {"id":"g1","name":"Viaje","kind":"one_off","label_id":"l1","archived":false,"target_amount":5000000,"initial_amount":0,
      "target_date":"2026-12-31","progress":{"saved":1250000,"target":5000000,"percentage":25.5,"target_date":"2026-12-31",
      "rate_per_day":1000.5,"expected_today":1500000,"status":"behind","first_check":"2026-02-01","estimated_date":"2027-03-01",
      "required_per_month":420000}},
     {"id":"g2","name":"Colchón","kind":"monthly","label_id":"l2","archived":false,"monthly_target_type":"income_rate",
      "monthly_target_amount":null,"monthly_target_rate":10,"notify_on_month_end_reminder":true,
      "monthly":{"current":{"month":"2026-03","target":400000,"saved":100000,"difference":-300000,"status":"in_progress",
        "income_base":4000000,"remaining":300000,"days_left":12},
       "history":[{"month":"2026-01","target":400000,"saved":450000,"difference":50000,"status":"met","income_base":4000000},
                  {"month":"2026-02","target":400000,"saved":0,"difference":-400000,"status":"partial","income_base":null}],
       "months_met":1,"months_closed":1,"cumulative_difference":50000,"streak":1,"best_streak":1}}
    ]}
    """
    let r = try WhisperDecoder.decode(SavingsGoalsResponse.self, from: Data(json.utf8))
    let trip = r.savingsGoals[0]
    #expect(!trip.isMonthly)
    #expect(trip.progress?.fraction == 0.25)
    #expect(trip.progress?.status == "behind")
    #expect(trip.progress?.percentage == 25.5)
    #expect(trip.monthly == nil)

    let cushion = r.savingsGoals[1]
    #expect(cushion.isMonthly)
    #expect(cushion.progress == nil)
    let monthly = try #require(cushion.monthly)
    #expect(monthly.current?.daysLeft == 12)
    #expect(monthly.history?.map(\.hasVerdict) == [true, false])
    #expect(monthly.monthsMet == 1)
}

@Test func decodesMonthlySavingsWithAndWithoutGoals() throws {
    let empty = """
    {"currency":"MXN","month":"2026-03","saved":0,"target":0,"days_left":12,"goals":[],"last_month":null,
     "saved_formatted":"$0.00","target_formatted":"$0.00"}
    """
    let e = try WhisperDecoder.decode(MonthlySavingsResponse.self, from: Data(empty.utf8))
    #expect(!e.hasGoals)
    #expect(e.fraction == nil)
    #expect(e.lastMonth == nil)

    let full = """
    {"currency":"MXN","month":"2026-03","saved":150000,"target":600000,"days_left":12,
     "goals":[{"id":"g2","name":"Colchón","current":{"month":"2026-03","target":600000,"saved":150000,"difference":-450000,
      "status":"in_progress","income_base":null,"remaining":450000,"days_left":12}}],
     "last_month":{"month":"2026-02","met":1,"total":2}}
    """
    let f = try WhisperDecoder.decode(MonthlySavingsResponse.self, from: Data(full.utf8))
    #expect(f.hasGoals)
    #expect(f.fraction == 0.25)
    #expect(f.lastMonth?.met == 1)
    #expect(f.lastMonth?.total == 2)
    #expect(f.goals?.first?.current?.remaining == 450000)
}
