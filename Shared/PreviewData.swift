#if DEBUG
import Foundation
import WhisperMoneyKit

/// Datos sintéticos solo para `#Preview`. Cifras inventadas; nunca datos reales de Whisper Money.
enum PreviewData {
    static let budgets: BudgetsResponse = decode("""
    {"currency":"MXN","budgets":[
     \(budget("b1", "Comida", spent: 336_000, allocated: 300_000, categories: ["Restaurantes", "Súper"])),
     \(budget("b2", "Transporte", spent: 129_000, allocated: 150_000, categories: ["Gasolina", "Taxis"])),
     \(budget("b3", "Ocio", spent: 87_000, allocated: 150_000, categories: ["Cine", "Conciertos"])),
     \(budget("b4", "Suscripciones", spent: 34_000, allocated: 100_000, categories: ["Streaming"]))
    ]}
    """)

    static let accounts: AccountsResponse = decode("""
    {"space_id":"demo","accounts":[
     {"id":"a1","name":"Nómina","type":"checking","currency":"MXN","bank":"Banco Uno","is_connected":true},
     {"id":"a2","name":"Ahorro","type":"savings","currency":"MXN","bank":"Banco Uno","is_connected":true},
     {"id":"a3","name":"Efectivo","type":"cash","currency":"MXN","bank":null,"is_connected":false},
     {"id":"c1","name":"Tarjeta oro","type":"credit_card","currency":"MXN","bank":"Banco Dos","is_connected":true,
      "credit_card_detail":{"credit_limit":4000000,"statement_frequency":"monthly"},
      "credit_card_statement":{
       "next_payment":{"closing_date":"\(day(-8))","due_date":"\(day(4))","amount":1280000,"is_final":true,"paid":300000},
       "current_cycle":{"closing_date":"\(day(22))","due_date":"\(day(42))","amount":460000}},
      "credit_card_usage":{"limit":4000000,"used":1440000,"available":2560000}},
     {"id":"c2","name":"Tarjeta digital","type":"credit_card","currency":"MXN","bank":"Banco Tres","is_connected":true,
      "credit_card_detail":{"credit_limit":1500000,"statement_frequency":"monthly"},
      "credit_card_statement":{
       "next_payment":{"closing_date":"\(day(-2))","due_date":"\(day(18))","amount":1620000,"is_final":false,"paid":0}},
      "credit_card_usage":{"limit":1500000,"used":1620000,"available":-120000}},
     {"id":"l1","name":"Préstamo auto","type":"loan","currency":"MXN","bank":"Financiera","is_connected":false}
    ]}
    """)

    /// Uso diario de las dos tarjetas desde que abrió su ventana, con los mismos totales que `accounts`.
    static let creditCardUsage: CreditCardUsageResponse = {
        func series(_ total: Int, days: Int) -> [[String: Any]] {
            (0...days).map { i in
                ["date": day(i - days), "used": total * (i * i) / (days * days) / 100 * 100]
            }
        }
        let cards: [[String: Any]] = [
            ["account_id": "c1", "name": "Tarjeta oro", "currency": "MXN", "limit": 4_000_000, "used": 1_440_000,
             "available": 2_560_000, "period_from": day(-38), "period_to": day(0), "daily": series(1_440_000, days: 38)],
            ["account_id": "c2", "name": "Tarjeta digital", "currency": "MXN", "limit": 1_500_000, "used": 1_620_000,
             "available": -120_000, "period_from": day(-32), "period_to": day(0), "daily": series(1_620_000, days: 32)],
        ]
        let data = try! JSONSerialization.data(withJSONObject: ["credit_cards": cards])
        return try! WhisperDecoder.decode(CreditCardUsageResponse.self, from: data)
    }()

    /// Dos metas únicas (una atrasada, otra completa) y una mensual con ocho meses de historial.
    static let savingsGoals: SavingsGoalsResponse = {
        let calendar = Calendar.current
        let thisMonth = WhisperDate.startOfMonth(.now)
        func month(_ offset: Int) -> String {
            String(WhisperDate.string(calendar.date(byAdding: .month, value: offset, to: thisMonth)!).prefix(7))
        }
        let statuses = ["partial", "met", "met", "missed", "met", "met", "missed", "met"]
        let history: [[String: Any]] = statuses.enumerated().map { i, status in
            let saved = status == "met" ? 520_000 + i * 15_000 : 310_000
            return ["month": month(i - statuses.count), "target": 500_000, "saved": saved,
                    "difference": saved - 500_000, "status": status]
        }
        let goals: [[String: Any]] = [
            ["id": "g1", "name": "Viaje a Japón", "kind": "one_off", "archived": false, "target_amount": 8_000_000,
             "initial_amount": 500_000, "target_date": day(220),
             "progress": ["saved": 2_350_000, "target": 8_000_000, "percentage": 29, "target_date": day(220),
                          "expected_today": 2_900_000, "status": "behind", "estimated_date": day(330),
                          "required_per_month": 780_000]],
            ["id": "g3", "name": "Fondo de emergencia", "kind": "one_off", "archived": false, "target_amount": 6_000_000,
             "initial_amount": 0,
             "progress": ["saved": 6_120_000, "target": 6_000_000, "percentage": 102, "status": "completed"]],
            ["id": "g2", "name": "Ahorro de nómina", "kind": "monthly", "archived": false, "monthly_target_type": "amount",
             "monthly": ["current": ["month": month(0), "target": 500_000, "saved": 210_000, "difference": -290_000,
                                     "status": "in_progress", "remaining": 290_000, "days_left": 11],
                         "history": history, "months_met": 5, "months_closed": 7, "streak": 1, "best_streak": 2]],
        ]
        let data = try! JSONSerialization.data(withJSONObject: ["currency": "MXN", "savings_goals": goals])
        return try! WhisperDecoder.decode(SavingsGoalsResponse.self, from: data)
    }()

    static let monthlySavings: MonthlySavingsResponse = decode("""
    {"currency":"MXN","month":"\(String(day(0).prefix(7)))","saved":210000,"target":500000,"days_left":11,
     "goals":[{"id":"g2","name":"Ahorro de nómina","current":{"month":"\(String(day(0).prefix(7)))","target":500000,
      "saved":210000,"difference":-290000,"status":"in_progress","remaining":290000,"days_left":11}}],
     "last_month":{"month":"\(String(day(-31).prefix(7)))","met":1,"total":1}}
    """)

    static let labelSpending: LabelSpendingResponse = decode("""
    {"currency":"MXN","total":1265000,"previous_from":"2026-08-01","previous_to":"2026-08-31","labels":[
     {"label_id":"t1","name":"Viaje a Oaxaca","color":"teal","amount":640000,"previous_amount":0},
     {"label_id":"t2","name":"Trabajo","color":"indigo","amount":310000,"previous_amount":380000},
     {"label_id":"t3","name":"Regalos","color":"pink","amount":205000,"previous_amount":90000},
     {"label_id":"t4","name":"Mascota","color":"amber","amount":110000,"previous_amount":125000}]}
    """)

    /// Gasto por día de las últimas 13 semanas: más los fines de semana y un pico cada quincena.
    static let dailySpending: AggregateResponse = {
        let calendar = Calendar.current
        let buckets: [[String: Any]] = (0..<91).map { i in
            let date = calendar.date(byAdding: .day, value: -i, to: .now)!
            let weekday = calendar.component(.weekday, from: date)
            let dayOfMonth = calendar.component(.day, from: date)
            var amount = [0, 18_000, 32_000, 54_000][(i * 7 + dayOfMonth) % 4]
            if weekday == 1 || weekday == 7 { amount += 85_000 }
            if dayOfMonth == 15 || dayOfMonth == 1 { amount += 240_000 }
            return ["day": WhisperDate.string(date), "currency": "MXN", "sum": -amount, "count": amount == 0 ? 0 : 1 + i % 3]
        }
        let data = try! JSONSerialization.data(withJSONObject: ["buckets": buckets])
        return try! WhisperDecoder.decode(AggregateResponse.self, from: data)
    }()

    /// `YYYY-MM-DD` a `offset` días de hoy: las fechas de los ejemplos siempre caen cerca del presente.
    static func day(_ offset: Int) -> String {
        WhisperDate.string(Calendar.current.date(byAdding: .day, value: offset, to: .now)!)
    }

    /// 12 meses: activos que crecen, tarjetas en negativo y un préstamo que baja.
    static let netWorth: NetWorthResponse = {
        let calendar = Calendar.current
        let start = calendar.date(byAdding: .month, value: -11, to: WhisperDate.startOfMonth(.now))!
        let points: [[String: Any]] = (0..<12).map { i in
            let date = calendar.date(byAdding: .month, value: i, to: start)!
            let label = String(WhisperDate.string(date).prefix(7))
            let wave = Int(sin(Double(i) / 1.7) * 400_000)
            return [
                "month": label,
                "timestamp": Int(date.timeIntervalSince1970),
                "a1": 2_400_000 + i * 90_000 + wave,
                "a2": 5_000_000 + i * 250_000,
                "a3": 300_000 - (i % 3) * 60_000,
                "c1": -(1_200_000 + (i % 4) * 350_000),
                "c2": -(400_000 + (i % 5) * 120_000),
                "l1": 9_000_000 - i * 400_000,
            ]
        }
        let json: [String: Any] = [
            "current": ["current": 4_024_523, "previous": 3_400_000, "currency_code": "MXN"],
            "evolution": ["data": points],
        ]
        return try! WhisperDecoder.decode(NetWorthResponse.self, from: JSONSerialization.data(withJSONObject: json))
    }()

    static let cashflow: CashflowResponse = decode("""
    {"summary":{
      "current":{"income":4500000,"expense":3720000,"net":780000,"savings_rate":17.3,"savings":500000,"investments":0,
       "fixed_expense":1860000,"variable_expense":1340000,"general_expense":520000,"reserved":410000,
       "budgets":[
        {"budget_id":"b5","name":"Renta","expense_type":"fixed","allocated":1400000,"spent":1400000,"margin":0},
        {"budget_id":"b4","name":"Suscripciones","expense_type":"fixed","allocated":100000,"spent":34000,"margin":66000},
        {"budget_id":"b1","name":"Comida","expense_type":"variable","allocated":300000,"spent":336000,"margin":-36000},
        {"budget_id":"b2","name":"Transporte","expense_type":"variable","allocated":150000,"spent":129000,"margin":21000}]},
      "previous":{"income":4500000,"expense":4010000,"net":490000,"savings_rate":10.9,"savings":300000,"investments":0,
       "fixed_expense":1860000,"variable_expense":1590000,"general_expense":560000}},
     "sankey":{"total_income":4500000,"total_expense":3720000,
      "income_categories":[\(category("i1", "Salario", "green", 4500000))],
      "expense_categories":[
       \(category("e1", "Vivienda", "blue", 1400000, children: true)),
       \(category("e2", "Comida", "orange", 820000, children: true)),
       \(category("e3", "Transporte", "teal", 510000)),
       \(category("e4", "Ocio", "purple", 420000)),
       \(category("e5", "Salud", "red", 310000)),
       \(category("e6", "Suscripciones", "pink", 260000))]},
     "trend":{"data":[
      {"month":"2026-04","income":4300000,"expense":3900000,"net":400000},
      {"month":"2026-05","income":4300000,"expense":4400000,"net":-100000},
      {"month":"2026-06","income":4500000,"expense":3600000,"net":900000},
      {"month":"2026-07","income":4500000,"expense":4100000,"net":400000},
      {"month":"2026-08","income":4500000,"expense":4010000,"net":490000},
      {"month":"2026-09","income":4500000,"expense":3720000,"net":780000}]}}
    """)

    private static func budget(_ id: String, _ name: String, spent: Int, allocated: Int, categories: [String]) -> String {
        let refs = categories.enumerated().map { #"{"id":"\#(id)-\#($0.offset)","name":"\#($0.element)"}"# }
        return """
        {"id":"\(id)","name":"\(name)","period_type":"monthly","categories":[\(refs.joined(separator: ","))],"labels":[],
         "current_period":{"start_date":"2026-09-01","end_date":"2026-09-30","allocated_amount":\(allocated),
          "carried_over_amount":0,"spent_amount":\(spent),"remaining_amount":\(allocated - spent),"processing_historical":false}}
        """
    }

    /// Plan de deudas con fechas relativas a hoy: un paso no visto, uno hecho, uno sin monto.
    static let debtPlan: DebtPlan = {
        func day(_ offset: Int) -> String {
            WhisperDate.string(Calendar.current.date(byAdding: .day, value: offset, to: .now)!)
        }
        let state: [String: Any] = [
            "planDate": ["value": day(-7)],
            "summary": ["value": [
                "goal": "Todas las deudas en 0 en seis meses",
                "interest": "~3,000 en intereses hasta liquidar",
                "reserve": "Dos semanas de gastos en la cuenta de ahorro",
                "rules": "Pagar primero la tasa más alta · domiciliar el préstamo",
                "toTry": "Pedir una tasa menor para el préstamo",
            ]],
            "steps": ["value": [
                "d0|\(day(-6))|Efectivo|Despensa de la quincena|60000|",
                "d1|\(day(-2))|Tarjeta oro|Pago mínimo del corte|85000|late",
                "d2|\(day(1))|Nómina|Revisar que el pago se aplicó|0|check",
                "d3|\(day(3))|Préstamo auto|Mensualidad|365000|",
                "d4|\(day(5))|Tarjeta digital|Liquidar saldo|230000|est",
                "d5|\(day(12))|Tarjeta oro|Pago extra si entra el bono|150000|cond",
                "d6|\(day(20))|Préstamo auto|Abono a capital|125000|est",
            ]],
            "debts": ["value": [
                "Tarjeta digital|c2|card|\(day(5))|230000|\(day(-1))|est",
                "Tarjeta oro|c1|card|\(day(40))|980000|\(day(-1))|",
                "Préstamo auto|l1|loan|\(day(200))|7400000|\(day(-3))|",
                "Tarjeta de servicios|c3|card|monthly|120000|\(day(-1))|",
            ]],
            "done": ["value": ["d0"]],
            "checkedAt": ["value": day(-1)],
            "doneInfo": ["value": ["d0": "\(day(-6)) · Despensa · 600.00"]],
        ]
        let data = try! JSONSerialization.data(withJSONObject: ["widget": ["state": state]])
        return try! DebtPlanParser.plan(widgetID: "demo", fromWidget: data)
    }()

    private static func category(_ id: String, _ name: String, _ color: String, _ amount: Int, children: Bool = false) -> String {
        #"{"category_id":"\#(id)","category":{"id":"\#(id)","name":"\#(name)","color":"\#(color)"},"amount":\#(amount),"has_children":\#(children)}"#
    }

    private static func decode<T: Decodable>(_ json: String) -> T {
        try! WhisperDecoder.decode(T.self, from: Data(json.utf8))
    }
}
#endif
