# CLAUDE.md — Whisper Money para Mac

App nativa de macOS (SwiftUI) + widget WidgetKit para Whisper Money self-hosted. Una sola excepción web:
los widgets del asistente en Tableros (ver abajo).
Arquitectura, pantallas y principio "nada pre-cacheado" en `README.md`. Idioma: español.

Los identificadores que ya están guardados en el Mac conservan el nombre anterior (`mx.diego.wisprmac`,
`wisprmac://`, `wispr-money-mcp`, `WISPR_*`): cambiarlos borraría la sesión y los widgets instalados.

## Reglas no negociables

- **Conexión directa, sin caché:** toda cifra viene de una llamada en vivo al MCP de Whisper Money
  (`WhisperMoneyKit/MCPClient`). Nada de persistir montos (ni UserDefaults, ni app group, ni archivos).
  Si una consulta falla se muestra el error, nunca valores anteriores.
- El widget refresca ~cada 15 min pidiendo en vivo, muestra la hora de consulta y "Sin conexión"
  si falla (acordado con Diego).
- Datos financieros reales: no van a commits, tests, fixtures, capturas en el repo ni reportes.
  Los tests usan fixtures sintéticos. Capturas de pantalla solo al scratchpad.
- El token vive en el Llavero (grupo `7QQ3Y399CF.mx.diego.wisprmac.shared`); nunca se imprime.
- Montos en unidades menores (`Money`); la moneda sale de la respuesta, no se hardcodea.
- **Vistas web: solo `App/Views/WidgetWebCell.swift`**, para los widgets que escribió el asistente, y siempre
  con la configuración de `WidgetSandbox`: lista de reglas que bloquea todo, CSP sin red y WebRTC apagado. Si un
  candado no se puede poner, no se carga. Dentro nunca van el token ni el endpoint. Todo lo demás es SwiftUI.
  Dos de los pasos usan API interna de WebKit (`_setPeerConnectionEnabled:` y cerrar el proceso): si macOS quita
  la primera, los widgets dejan de cargarse a propósito. Tras cambiar estos archivos, vuelve a comprobar los
  bloqueos contra receptores locales desde la app firmada, con un control sin candados que sí fugue.

## Compilar, instalar, probar

`xcode-select` apunta a las Command Line Tools: usa siempre
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodegen generate
xcodebuild -project WhisperMac.xcodeproj -scheme WhisperMac -derivedDataPath .build/xcode -allowProvisioningUpdates build
pkill -x WhisperMoney; ditto .build/xcode/Build/Products/Debug/WhisperMoney.app /Applications/WhisperMoney.app && open /Applications/WhisperMoney.app
./scripts/test.sh                      # tests de WhisperMoneyKit
```

Tras reinstalar, el escritorio sigue mostrando la extensión vieja del widget (WidgetKit la cachea si
no cambia la versión): `pkill -f BudgetsWidget.appex; killall chronod` y vuelve a abrir la app.
macOS no previsualiza widgets; la galería `App/Views/WidgetPreviews.swift` los dibuja desde la app.

Ícono: `App/AppIcon.icon` (Icon Composer, el pajarito de la marca Whisper Money; xcodegen lo toma solo).
Para previsualizarlo sin instalar (deja `AppIcon.icns` en `<dir>`):

```sh
xcrun actool App/AppIcon.icon --compile <dir> --platform macosx --minimum-deployment-target 26.0 \
  --app-icon AppIcon --output-partial-info-plist <dir>/p.plist
```

Team ID en `Config/Team.local.xcconfig` (ignorado por git). Instalar en `/Applications` es lo que
hace que macOS registre el widget.

## MCPs del proyecto (`.mcp.json`)

- `xcode` (`xcrun mcpbridge`): RenderPreview, build, DocumentationSearch. Requiere Xcode abierto con
  el proyecto y "Xcode Tools" activado en Settings → Intelligence.
- `peekaboo`: capturas y árbol de accesibilidad de la app real y del widget en el escritorio.
- `sosumi`: docs de Apple, HIG y WWDC.

Skills a usar para UI: `swiftui-expert-skill` (AvdLee), `swiftui-pro`, `swiftui-liquid-glass`,
`macos-design-guidelines`.

## Diseño: design system de Whisper Money (20-dic-2026)

Antes de tocar UI lee la skill `.claude/skills/whisper-design-system/` (copia idéntica en
`../wispr-android`). Neutral primero: grises, IBM Plex Sans (`Shared/Fonts/`, registrada con
`DSFonts.register()` en la app y en el `WidgetBundle`), tarjetas con borde de 1 pt y sin sombra
(`.card()` en `App/Views/Surface.swift`), verde solo para dinero a favor, ámbar para avisos y rojo
solo para errores, nunca para gastos. Todos los colores salen de `Shared/DesignSystem.swift` (`DS.*`,
`LabelPalette`); fuera de ese archivo no van colores del sistema (`.red`, `.green`…). Gráficas con
la paleta `colorful`. Sin modo privacidad por ahora (decisión consciente).

Tableros: la cuadrícula (`DashboardGrid`), la lista y la edición (`DashboardsModel`, `DashboardSource`) viven en
WhisperMoneyKit para poder probarlas; los bloques en `App/Views/Dashboard*.swift`. El servidor admite 60
consultas/min por usuario entre todos los clientes: `RequestLimiter` deja 30 a la app.

Target macOS 26. Cada pantalla es `XView` (carga en `LiveView`) + `XContent` pura con `#Preview` y
datos sintéticos de `Shared/PreviewData.swift`. El vidrio queda para sidebar y toolbar. Anillos en
`Shared/BudgetStyle.swift`, compartidos con el widget; en modo tintado el exceso se lee por opacidad.

Capturas sin Xcode (solo Debug, datos sintéticos, al scratchpad):
`WhisperMoney.app/Contents/MacOS/WhisperMoney -showcase <sección> -snapshot <ruta.png> -appearance light|dark`.
La captura no incluye la barra lateral de vidrio. Para el README: RenderPreview de
`ShowcasePreviews.swift` y `WidgetPreviews.swift` a `raw-*.png` y luego
`uv run --no-project --with pillow python scripts/make-docs-images.py <carpeta>`. Si el MCP `xcode`
no conectó al abrir la sesión (Xcode cerrado), `xcrun mcpbridge` se puede usar como comando
hablando JSON-RPC por stdio, con Xcode abierto. Si Xcode no tiene cuenta (falla la firma), compila
ad-hoc para probar: `xcodebuild … CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=
CODE_SIGN_ENTITLEMENTS= PROVISIONING_PROFILE_SPECIFIER= build` (sin Llavero compartido: solo sirve
para el showcase).

Pendiente de Diego: el `current` de `get_net_worth` no coincide con la suma de cuentas
(préstamos y tarjetas como deuda). Patrimonio muestra la cifra de Whisper Money y, debajo, la suma propia.
Seguimiento en el issue #2. Repo: github.com/Chere3/whisper-money-mac.
