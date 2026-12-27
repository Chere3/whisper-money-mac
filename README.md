<div align="center">

<img src="docs/banner.png" alt="Whisper Money para Mac: tus finanzas en vivo, nativas en macOS Tahoe" width="100%">

# Whisper Money para Mac

**App nativa de macOS y widget de escritorio para [Whisper Money](#qué-es-whisper-money) self-hosted.**
SwiftUI, sin caché: cada cifra se pide en vivo a tu servidor.

[![macOS 26+](https://img.shields.io/badge/macOS-26%2B%20Tahoe-000000?logo=apple&logoColor=white)](#requisitos)
[![Swift](https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white)](https://swift.org)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-Whisper%20design%20system-171717)](#diseño)
[![WidgetKit](https://img.shields.io/badge/WidgetKit-widget%20de%20escritorio-30D158)](#widget)
[![Licencia MIT](https://img.shields.io/badge/licencia-MIT-lightgrey)](LICENSE)

[Pantallas](#pantallas) · [Widget](#widget) · [Principios](#principio-nada-pre-cacheado) · [Instalar](#compilar-e-instalar) · [Arquitectura](#arquitectura) · [Contribuir](#contribuir)

</div>

> [!NOTE]
> **In English:** a native macOS 26 (Tahoe) client and desktop widget for self-hosted Whisper Money.
> SwiftUI + Swift Charts + WidgetKit, talking straight to the server's MCP endpoint
> (Streamable HTTP + JSON-RPC). No cache: every number is fetched live, and if a request fails you
> see the error, never stale figures. The only web content is the dashboard widgets your AI assistant
> wrote, drawn in an isolated cell with no network access. The UI is in Spanish; contributions in
> English are welcome.

> [!IMPORTANT]
> Cliente **no oficial**, hecho por la comunidad. No está afiliado ni respaldado por Whisper Money.

## Por qué

Whisper Money vive en el navegador. Esta app lo trae al escritorio como una app de Mac de verdad:
barra lateral translúcida, atajos de teclado, gráficas nativas y un widget que ves sin abrir nada.
Todo se consulta en vivo por MCP, el mismo endpoint que usan los asistentes de IA, así que no hay
backend extra ni base de datos local.

## Pantallas

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/presupuestos.png" alt="Presupuestos con anillos de progreso"></td>
    <td width="50%"><img src="docs/screenshots/patrimonio.png" alt="Patrimonio: área apilada de activos y deudas"></td>
  </tr>
  <tr>
    <td><b>Presupuestos</b>: resumen del periodo y anillos tipo Actividad. Al pasar del 100 % el anillo da una segunda vuelta.</td>
    <td><b>Patrimonio</b>: activos arriba, préstamos y tarjetas abajo, la suma como línea y el detalle de cada mes al pasar el cursor.</td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/flujo.png" alt="Flujo de efectivo"></td>
    <td><img src="docs/screenshots/cuentas.png" alt="Cuentas agrupadas por tipo"></td>
  </tr>
  <tr>
    <td><b>Flujo</b>: ingresos, gastos, neto y tasa de ahorro contra el mes anterior, gasto por categoría con desglose y los últimos 6 meses.</td>
    <td><b>Cuentas</b>: débito, tarjetas y préstamos con su saldo más reciente.</td>
  </tr>
  <tr>
    <td colspan="2"><img src="docs/screenshots/tarjetas.png" alt="Tarjetas: uso contra el límite y curva diaria"></td>
  </tr>
  <tr>
    <td colspan="2"><b>Tarjetas</b>: uso contra el límite, pago del corte, ciclo abierto y la curva diaria del uso.</td>
  </tr>
</table>

<sub>Todas las capturas usan datos sintéticos (`Shared/PreviewData.swift`).</sub>

| Sección | Atajo | Herramientas MCP |
|---|---|---|
| Presupuestos: % gastado, restante, excedido | ⌘1 | `list_budgets` |
| Cuentas: saldo de cada cuenta, por tipo; las tarjetas muestran su uso contra el límite | ⌘2 | `list_accounts` + `get_net_worth` (último punto) |
| Movimientos: búsqueda por mes, texto, cuenta y etiqueta; alta manual; editar categoría, etiquetas y notas, dividir, unir partes y eliminar (menú contextual o doble clic) | ⌘3 · ⌘N | `search_transactions`, `create_transaction`, `list_categories`, `list_labels`, `categorize_transaction`, `label_transaction`, `update_transaction`, `split_transaction`, `merge_transaction_splits`, `delete_transaction` |
| Flujo: ingresos, gastos, neto, tasa de ahorro, gasto fijo/variable/general con lo reservado y el margen de cada presupuesto, categorías, etiquetas, tendencia y calendario de gasto de 13 semanas | ⌘4 | `get_cashflow`, `spending_by_category`, `spending_by_label`, `aggregate_transactions` |
| Patrimonio: total contra el periodo anterior, evolución por cuenta | ⌘5 | `get_net_worth` |
| Plan de deudas: próximos pagos, pagos no vistos, deudas y reglas del plan | ⌘6 | `list_dashboards`, `get_widget` (widget "Plan de deudas") |
| Tarjetas: uso contra el límite, pago del corte, ciclo abierto y curva diaria del uso | ⌘7 | `get_credit_card_usage`, `list_accounts` |
| Ahorro: ahorro del mes, metas únicas (avance, fecha estimada) y mensuales (historial, racha) | ⌘8 | `list_savings_goals`, `get_monthly_savings` |
| Tableros: tus tableros personalizados, con los bloques de Whisper Money y los widgets que escribió tu asistente; crear un tablero, agregar widgets y quitar bloques | ⌘9 | `list_dashboards`, `get_widget`, `create_dashboard`, `place_widget`, `remove_widget`, el recurso `ui://whisper-money/widget-preview` y las de cada bloque |

Actualizar en cualquier pantalla: ⌘R.

**Espacios:** si tu cuenta tiene más de un espacio (`list_spaces`), la barra lateral muestra un
selector. Cuentas, movimientos, etiquetas y metas se filtran por el espacio elegido; Presupuestos,
Flujo, Patrimonio, Tarjetas y Tableros siempre cubren toda la cuenta y lo dicen en la toolbar.

### Tableros

Cada bloque consulta, falla y muestra su hora por su cuenta, y solo mientras está a la vista. Los seis
bloques de Whisper Money están hechos en SwiftUI. Los widgets que escribió tu asistente son código web:
se dibujan con la página de tu propio servidor dentro de una celda aislada (ver [Privacidad](#privacidad)).
**Ampliar** abre el widget en grande, con espacio para sus diálogos y menús.

Lo que solo se puede hacer en la web, porque el MCP no lo ofrece: renombrar, reordenar o borrar un tablero
y agregar bloques de Whisper Money. Cambiar el tamaño de un bloque tampoco está aquí: lo movería al final.

Límites de los widgets del asistente dentro de la app:

- No guardan nada: filtros, pestañas, descargas y enlaces a otras páginas no funcionan.
- Si un widget pide datos al interactuar, aquí siempre recibe los iniciales. Esos llevan el aviso
  "Detalle inicial" y un enlace a la web.
- Uno que lee demasiados datos (más de 1 MB) no se dibuja; la celda lo dice.
- Al actualizarse se redibuja y pierde la pestaña abierta. Espera mientras tienes el cursor encima.
- Cada uno es un proceso de WebKit de unos 100 MB. Se sueltan los que salen de la vista a partir de ocho.

## Widget

<img src="docs/screenshots/widget.png" alt="Widget Presupuestos en tamaños pequeño, mediano y grande" width="100%">

Dos widgets, cada uno en tamaño pequeño, mediano y grande:

- **Presupuestos**: anillo del total del periodo y los presupuestos más excedidos primero.
- **Tarjetas y ahorro**: uso de cada tarjeta contra su límite, el próximo pago y el ahorro del mes
  (`get_credit_card_usage`, `list_accounts`, `get_monthly_savings`).

<img src="docs/screenshots/widget-tarjetas.png" alt="Widget Tarjetas y ahorro en tamaños pequeño, mediano y grande" width="100%">

Soporta el **modo tintado y de vidrio** de macOS 26. En esos modos el sistema aplana los colores a
blanco, así que el exceso también se lee por la forma y la opacidad del anillo, no solo por el color.

## Principio: nada pre-cacheado

- Cada pantalla consulta al servidor al abrirse, cada 60 s mientras está visible (Tableros, cada 3 min)
  y con ⌘R. El subtítulo de la ventana dice a qué hora fue la última consulta.
- Whisper Money admite 60 consultas por minuto entre todos tus clientes. La app manda como mucho 30 y, si
  el servidor pide esperar, espera y vuelve a intentar.
- Sesión HTTP efímera, sin `URLCache`, con `reloadIgnoringLocalAndRemoteCacheData`.
- Si una consulta falla se muestra el error, nunca los números de la consulta anterior.
- Lo único que se guarda en la Mac es el endpoint y el token, en el Llavero.

**Límite del widget (lo impone macOS):** un widget no puede tener una conexión viva. El sistema le
pide una "foto" y la muestra hasta la siguiente. Aquí cada foto se pide en vivo a Whisper Money
(`list_budgets`); se renueva cada ~15 min (según el presupuesto de refrescos de macOS) y cada vez
que abres la app. Muestra la hora de consulta y, si no hay red, "Sin conexión" en vez de cifras viejas.

## Diseño

Sigue el [design system de Whisper Money](https://whisper.money/design-system), resumido para
SwiftUI y Compose en la skill `.claude/skills/whisper-design-system/`: interfaz en grises, IBM Plex
Sans, tarjetas con borde y sin sombra, verde solo para dinero a favor, ámbar para avisos y rojo
solo para errores (nunca para gastos). Los tokens viven en `Shared/DesignSystem.swift`. La barra
lateral y la toolbar siguen siendo el vidrio del sistema de macOS 26. Las gráficas son Swift
Charts con la paleta `colorful` de Whisper, con selección por cursor. Cada pantalla se separa en carga en vivo (`XView`) y contenido puro
(`XContent`) con `#Preview` y datos sintéticos, así el diseño se itera sin tocar el servidor.

## Requisitos

- macOS 26 Tahoe o posterior.
- Xcode 26 completo (el widget es una extensión que solo Xcode empaqueta y firma) y
  [XcodeGen](https://github.com/yonaskolb/XcodeGen).
- Un servidor Whisper Money self-hosted con el endpoint MCP (`https://<tu-host>/mcp`) y un token.

## Compilar e instalar

1. Instala Xcode y ejecuta `sudo xcode-select -s /Applications/Xcode.app`.
2. Xcode → Settings → Accounts: agrega tu Apple ID (el equipo personal gratuito basta).
3. Crea `Config/Team.local.xcconfig` con tu Team ID (está en `.gitignore`):
   ```
   WISPR_TEAM_ID = ABCDE12345
   ```
   El Team ID aparece en Xcode → Settings → Accounts → tu equipo. App y widget lo necesitan para
   compartir el token por un grupo de Llavero.
4. Genera el proyecto y compila:
   ```sh
   brew install xcodegen
   xcodegen generate && open WhisperMac.xcodeproj   # ▶︎ con el esquema WhisperMac
   ```
5. Para que macOS registre el widget, instala la app en `/Applications`.
6. En la app, pega el endpoint y el token. La conexión se prueba antes de guardar nada.
7. Agrega el widget: clic derecho en el escritorio → Editar widgets → "Presupuestos" o
   "Tarjetas y ahorro".

Si tu servidor solo es accesible por una VPN (Tailscale, WireGuard…), conéctate antes.

## Arquitectura

```mermaid
flowchart LR
  subgraph Mac
    App["App SwiftUI<br/>(App/)"]
    Widget["Widget<br/>(Widget/)"]
    Shared["Vistas compartidas<br/>(Shared/)"]
    Kit["WhisperMoneyKit<br/>cliente MCP · modelos · Money"]
    Keychain[("Llavero<br/>endpoint + token")]
  end
  Server["Whisper Money<br/>/mcp"]

  App --> Shared
  Widget --> Shared
  App --> Kit
  Widget --> Kit
  Kit --> Keychain
  Kit -- "Streamable HTTP + JSON-RPC<br/>Bearer token" --> Server
```

```
WhisperMoneyKit/   paquete SPM: cliente MCP, modelos, dinero, Llavero (+ tests, + whisper-probe)
App/        app SwiftUI
Widget/     extensión WidgetKit
Shared/     vistas y datos de preview compartidos por la app y el widget
docs/       banner y capturas del README (generadas con scripts/make-docs-images.py)
project.yml definición del proyecto para XcodeGen (el .xcodeproj no se versiona)
```

Los montos viajan en unidades menores (`Money`) y la moneda sale de cada respuesta, nunca se
hardcodea. `whisper-probe` verifica la conexión desde la terminal sin Xcode.

## Tests

```sh
./scripts/test.sh
```

Usa `swift test`. Con solo Command Line Tools, el script agrega las banderas para encontrar Swift
Testing. Los tests usan fixtures sintéticos y un servidor MCP simulado (`URLProtocol`); no tocan
el servidor real ni contienen datos financieros reales.

## Privacidad

- No hay analítica, telemetría ni servidores de terceros: la app habla solo con tu servidor.
- No se guardan montos en disco (ni `UserDefaults`, ni app group, ni archivos).
- El token vive en el Llavero de macOS y nunca se imprime.
- Los widgets de tu asistente reciben tus datos pero no pueden sacarlos: una lista de reglas bloquea toda
  petición, la página lleva una CSP sin red y WebRTC está apagado. Tampoco navegan, abren ventanas,
  descargan ni guardan nada, y nunca reciben el token ni la dirección del servidor. Si alguno de los
  candados no se puede poner, el widget no se carga.

## Qué es Whisper Money

Una app de finanzas personales que puedes alojar en tu propio servidor y que expone sus datos por
MCP (Model Context Protocol). Este repo es solo un cliente para Mac; necesitas tu propia
instancia.

## Contribuir

Issues y PRs son bienvenidos: revisa los [issues abiertos](../../issues), sobre todo los marcados
[`good first issue`](../../issues?q=is%3Aissue+is%3Aopen+label%3A%22good+first+issue%22).
Antes de abrir un PR lee [CONTRIBUTING.md](CONTRIBUTING.md). La regla más importante: **nunca
subas datos financieros reales**, ni en capturas, ni en tests, ni en fixtures.

Si te sirve, deja una ⭐: ayuda a que otros usuarios de Whisper Money encuentren la app.

## Licencia

[MIT](LICENSE)
