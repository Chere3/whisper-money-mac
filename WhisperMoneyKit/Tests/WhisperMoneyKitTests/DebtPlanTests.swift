import Foundation
import Testing
@testable import WhisperMoneyKit

// Fixtures sintéticos con la forma del estado del widget del plan (nombres y montos inventados).

let dashboardsJSON = """
{"default_dashboard_id":null,"dashboards":[],"widgets":[
 {"id":"w-other","name":"Gastos del mes"},
 {"id":"w-plan","name":"  Debt Plan "}
]}
"""

let planWidgetJSON = """
{"widget":{"id":"w-plan","name":"Debt plan","state":{
 "planDate":{"value":"2026-03-01","updated_at":"2026-03-01T10:00:00+00:00"},
 "summary":{"value":{"goal":"Todo en 0","rules":"Sin compras nuevas","approved":"01-mar"},"updated_at":null},
 "steps":{"value":[
   "p3|2026-03-20|Tarjeta Azul|Pago total|150000|est",
   "p1|2026-03-05|Banco Uno|Revisar el mínimo|0|check",
   "p2|2026-03-10|Préstamo Auto|Mensualidad|80000",
   "p4|2026-03-10|Efectivo|Despensa|25000|raro",
   "roto|sin fecha|X|Y|100|",
   "p5|2026-03|X|Mes sin día|100|",
   "p6|2026-03-12|X|Monto no numérico|cien|"
 ],"updated_at":null},
 "debts":{"value":[
   "Tarjeta Azul|acc-1|card|2026-03-20|150000|2026-02-28|est",
   "Préstamo Auto|acc-2|loan|2026-09-10|900000|2026-03-01",
   "Tarjeta Diaria|acc-3|card|monthly|40000|2026-03-01|",
   "Mal|acc-4|card|pronto|1|2026-03-01|"
 ],"updated_at":null},
 "done":{"value":["p2","fantasma"],"updated_at":null}
}}}
"""

@Test func findsPlanWidgetByNameIgnoringCase() throws {
    #expect(try DebtPlanParser.widgetID(fromDashboards: Data(dashboardsJSON.utf8)) == "w-plan")
    let spanish = #"{"widgets":[{"id":"w9","name":"plan de deudas"}]}"#
    #expect(try DebtPlanParser.widgetID(fromDashboards: Data(spanish.utf8)) == "w9")
}

@Test func widgetNotFoundIsNil() throws {
    let none = #"{"dashboards":[],"widgets":[{"id":"w1","name":"Otro"}]}"#
    #expect(try DebtPlanParser.widgetID(fromDashboards: Data(none.utf8)) == nil)
    #expect(try DebtPlanParser.widgetID(fromDashboards: Data(#"{"dashboards":[]}"#.utf8)) == nil)
}

@Test func parsesPlanStateSortedAndSkipsMalformedRows() throws {
    let plan = try DebtPlanParser.plan(widgetID: "w-plan", fromWidget: Data(planWidgetJSON.utf8))
    #expect(plan.widgetID == "w-plan")
    #expect(plan.planDate == "2026-03-01")
    #expect(plan.summary["goal"] == "Todo en 0")
    #expect(plan.summary["approved"] == "01-mar")

    // Malformados fuera; orden por fecha y, en empate, el del arreglo.
    #expect(plan.steps.map(\.id) == ["p1", "p2", "p4", "p3"])
    let check = plan.steps[0]
    #expect(check.amount == 0)
    #expect(check.flag == .check)
    #expect(check.account == "Banco Uno")
    #expect(plan.steps[1].flag == nil)                     // sin bandera final ni `|`
    #expect(plan.steps[2].flag == .other("raro"))          // bandera desconocida: se conserva
    #expect(plan.steps[3].flag == .estimate)
    #expect(plan.steps[3].amount == 150000)

    // Progreso: solo ids que existen en los pasos.
    #expect(plan.done == ["p2", "fantasma"])
    #expect(plan.completed.map(\.id) == ["p2"])
    #expect(plan.pending.map(\.id) == ["p1", "p4", "p3"])

    #expect(plan.debts.map(\.accountID) == ["acc-1", "acc-2", "acc-3"])
    #expect(plan.debts[0].flag == .estimate)
    #expect(plan.debts[0].asOf == "2026-02-28")
    #expect(plan.debts[1].flag == nil)
    #expect(plan.debts[1].kind == "loan")
    #expect(plan.debts[2].payoff == nil)                   // "monthly"
    #expect(plan.totalDebt == 150000 + 900000)             // sin la mensual
}

@Test func parsesSingleRows() {
    #expect(DebtPlanParser.step("a|2026-01-02|C|Q|500|cond")?.flag == .conditional)
    #expect(DebtPlanParser.step("a|2026-01-02|C|Q|500|late")?.flag == .late)
    #expect(DebtPlanParser.step("a|2026-01-02|C|Q|500|")?.flag == nil)
    #expect(DebtPlanParser.step("a|2026-01-02|C|Q") == nil)
    #expect(DebtPlanParser.step("|2026-01-02|C|Q|500|") == nil)
    #expect(DebtPlanParser.debt("D|x|card|monthly|100|2026-01-01")?.payoff == nil)
    #expect(DebtPlanParser.debt("D|x|card|2026-05-01|100") == nil)
}

@Test func emptyStateDefaults() throws {
    // Así llega un widget recién creado: `summary` vacío es `[]` y `planDate` "".
    let json = """
    {"widget":{"state":{"summary":{"value":[],"updated_at":null},"planDate":{"value":"","updated_at":null},
     "done":{"value":[],"updated_at":null}}}}
    """
    let plan = try DebtPlanParser.plan(widgetID: "w", fromWidget: Data(json.utf8))
    #expect(plan.summary.isEmpty)
    #expect(plan.planDate == nil)
    #expect(plan.steps.isEmpty)
    #expect(plan.debts.isEmpty)
    #expect(plan.totalDebt == 0)
}

@Test func parsesCheckedAtAndDoneInfo() throws {
    let json = """
    {"widget":{"state":{
     "checkedAt":{"value":"2026-03-08"},
     "doneInfo":{"value":{"p2":"10 mar · Pago de préstamo · 800.00"}},
     "steps":{"value":[
       "p1|2026-03-05|A|Uno|100|",
       "p2|2026-03-10|B|Dos|200||regla:x",
       "p3|2026-03-08|C|Tres|300|est|a|b",
       "p4|2026-03-09|D|Cuatro|400|"
     ]},
     "done":{"value":["p2"]}
    }}}
    """
    let plan = try DebtPlanParser.plan(widgetID: "w", fromWidget: Data(json.utf8))
    #expect(plan.checkedAt == "2026-03-08")
    #expect(plan.doneInfo == ["p2": "10 mar · Pago de préstamo · 800.00"])
    // Campos extra (7.º y siguientes) se ignoran.
    #expect(plan.steps.map(\.id) == ["p1", "p3", "p4", "p2"])
    #expect(plan.steps.first { $0.id == "p3" }?.flag == .estimate)
    #expect(plan.steps.first { $0.id == "p2" }?.flag == nil)
    #expect(DebtPlanParser.step("a|2026-01-02|C|Q|500|cond|regla")?.flag == .conditional)
    // "No visto": pendiente con fecha <= checkedAt; el hecho y el futuro no.
    #expect(plan.steps.filter(plan.isUnseen).map(\.id) == ["p1", "p3"])
}

@Test func checkedAtAndDoneInfoDefaults() throws {
    let empty = """
    {"widget":{"state":{"checkedAt":{"value":""},"doneInfo":{"value":[]},
     "steps":{"value":["a|2026-01-02|C|Q|500|"]}}}}
    """
    var plan = try DebtPlanParser.plan(widgetID: "w", fromWidget: Data(empty.utf8))
    #expect(plan.checkedAt == nil)
    #expect(plan.doneInfo.isEmpty)
    #expect(!plan.isUnseen(plan.steps[0]))                 // sin revisión no hay "no visto"

    let missing = #"{"widget":{"state":{"steps":{"value":["a|2026-01-02|C|Q|500|"]}}}}"#
    plan = try DebtPlanParser.plan(widgetID: "w", fromWidget: Data(missing.utf8))
    #expect(plan.checkedAt == nil)
    #expect(plan.doneInfo.isEmpty)
}
