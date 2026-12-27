#if DEBUG
import Foundation
import WhisperMoneyKit

// Un tablero sintético con los seis bloques propios y dos widgets, sin Llavero ni red. La página imita a
// la del servidor: mismo punto de entrada y mismos atributos de estado.
extension PreviewData {
    @MainActor
    static func dashboardsModel() -> DashboardsModel {
        DashboardsModel(source: dashboardSource, preferredID: nil, remember: { _ in })
    }

    static let dashboardSource = DashboardSource(
        dashboards: { dashboards },
        widget: { id in try WidgetPreview(payload: widgetPayload(id)) },
        page: { widgetPage },
        netWorth: { netWorthWithAccounts },
        cards: { creditCardUsage.creditCards },
        cashflow: { (cashflow, currency: "MXN") },
        labels: { labelSpending },
        savings: { monthlySavings },
        create: { _ in "d1" }, place: { _, _ in }, remove: { _, _ in }
    )

    private static let dashboards: DashboardsResponse = {
        func block(_ position: Int, _ width: String, _ height: String, system: String? = nil, widget: String? = nil) -> [String: Any] {
            ["placement_id": "p\(position)", "dashboard_id": "d1", "widget_id": widget ?? NSNull(),
             "system_widget": system ?? NSNull(), "width": width, "height": height, "position": position]
        }
        let widgets: [[String: Any]] = ["w1", "w2", "w3"].map { id in
            ["id": id, "name": ["w1": "Meta del viaje", "w2": "Colchón", "w3": "Suscripciones"][id]!, "revision": 1,
             "size": ["width": "1/3", "height": "m", "allowed_widths": ["1/3", "1/2", "1/1"], "allowed_heights": ["m", "l", "a"]]]
        }
        let json: [String: Any] = [
            "default_dashboard_id": "d1", "widgets": widgets,
            "dashboards": [["id": "d1", "name": "Casa", "is_default": true, "widgets": [
                block(1, "1/2", "m", system: "net-worth"), block(2, "1/2", "m", system: "cashflow"),
                block(3, "1/3", "m", widget: "w1"), block(4, "1/3", "m", system: "monthly-savings"),
                block(5, "1/3", "m", widget: "w2"),
                block(6, "1/2", "l", system: "account-balances"), block(7, "1/2", "m", system: "top-categories"),
                block(8, "1/1", "m", system: "top-labels"),
            ]]],
        ]
        return try! WhisperDecoder.decode(DashboardsResponse.self, from: JSONSerialization.data(withJSONObject: json))
    }()

    /// `netWorth` con la ficha de cuentas que manda el servidor.
    private static let netWorthWithAccounts: NetWorthResponse = {
        let info = Dictionary(uniqueKeysWithValues: accounts.accounts.map { account -> (String, [String: Any]) in
            (account.id, ["id": account.id, "name": account.name, "type": account.type, "currency_code": account.currency,
                          "bank": account.bank.map { ["name": $0] as Any } ?? NSNull(), "hidden_on_dashboard": false,
                          "archived_at": NSNull()])
        })
        let points = netWorth.evolution.data.map { point -> [String: Any] in
            point.balances.mapValues { $0 as Any }.merging(["month": point.label, "timestamp": point.timestamp]) { $1 }
        }
        let current = netWorth.current
        let json: [String: Any] = [
            "current": ["current": current.current, "previous": current.previous, "currency_code": current.currencyCode],
            "evolution": ["data": points, "accounts": info],
        ]
        return try! WhisperDecoder.decode(NetWorthResponse.self, from: JSONSerialization.data(withJSONObject: json))
    }()

    private static func widgetPayload(_ id: String) -> Data {
        let name = dashboards.widget(id)?.name ?? "Widget"
        return try! JSONSerialization.data(withJSONObject: [
            "widget_id": id, "name": name, "revision": 1, "js": "demo", "size": ["width": "1/3", "height": "m"],
            "data": ["fraction": id == "w1" ? 0.62 : 0.35], "failures": [Any](),
            "lazy_data": id == "w2" ? ["detalle": 1] : [String: Int](),
        ] as [String: Any])
    }

    private static let widgetPage = """
    <!DOCTYPE html><html><head><style>
    :root{--bg:#fff;--fg:#0a0a0a;--line:#e5e5e5;--track:#f5f5f5;--soft:#737373}
    .dark{--bg:#1c1c1c;--fg:#fafafa;--line:#343434;--track:#262626;--soft:#a1a1a1}
    body{background:var(--bg);color:var(--fg);font-size:13px}
    [data-render-status]{box-sizing:border-box;border:1px solid var(--line);border-radius:12px;padding:24px}
    h1{font-size:15px;font-weight:600;margin:0 0 16px}b{font-size:24px;font-weight:600}
    i{display:block;height:8px;border-radius:9px;background:var(--track);margin:16px 0;overflow:hidden}
    i>u{display:block;height:100%;background:#8e51ff}p{color:var(--soft);margin:0}
    </style></head><body><div id="widget-preview"></div><script type="module">
    const {payload, theme, cell} = window.__whisperMoneyRender;
    document.documentElement.classList.toggle('dark', theme === 'dark');
    const box = document.createElement('div'), percent = Math.round(payload.data.fraction * 100);
    box.style.cssText = `width:${cell.width}px;height:${cell.height ? cell.height + 'px' : 'auto'};min-height:${cell.min_height ?? 0}px`;
    box.dataset.renderStatus = 'loading';
    document.getElementById('widget-preview').append(box);
    box.innerHTML = `<h1></h1><b>${percent} %</b><i><u style="width:${percent}%"></u></i><p>Widget de ejemplo</p>`;
    box.querySelector('h1').textContent = payload.name;
    box.dataset.renderStatus = 'ready';
    </script></body></html>
    """
}
#endif
