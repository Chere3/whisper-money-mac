---
name: whisper-design-system
description: Design system de Whisper Money (whisper.money/design-system) traducido a SwiftUI (wispr-mac) y Jetpack Compose (wispr-android). Úsala SIEMPRE antes de crear o retocar una pantalla, tarjeta, gráfica, widget o color en wispr-mac o wispr-android, aunque no se diga "design system": tokens claro/oscuro en hex, tipografía IBM Plex Sans, reglas de color para montos, tendencias, presupuestos y gráficas, tarjetas con borde sin sombra.
---

# Design system de Whisper Money para las apps nativas

Fuente: `docs/design-system.md`, `resources/css/app.css` y `resources/css/theme.css` de
github.com/whisper-money/whisper-money, commit `b09d6e4` (19-dic-2026). Vista en vivo:
https://whisper.money/design-system. Si el upstream cambia, el código upstream manda: vuelve a
convertir los valores (oklch → sRGB con script, nunca a ojo) y actualiza esta skill.

Copia idéntica en `wispr-mac/.claude/skills/` y `wispr-android/.claude/skills/`: si cambias una,
cambia la otra.

## Principios (no negociables)

1. **Neutral primero.** La interfaz es en grises. Hay solo tres colores de significado: un verde
   para dinero a favor del usuario (`success`), un ámbar para avisos (`warning`) y un rojo para
   errores y acciones destructivas (`destructive`). Lo demás que tenga color son datos (gráficas,
   colores de etiqueta/categoría que eligió el usuario).
2. **Tokens, nunca colores del sistema.** Nada de `.red`, `.green`, `.orange`, `Color.Blue`,
   `MaterialTheme` dinámico, etc. en pantallas: todo sale de la capa de tokens de abajo. Los
   tokens ya traen su par oscuro.
3. **Claro y oscuro siempre.** Revisa las dos apariencias antes de dar algo por hecho.
4. **El gasto no es un error.** Un gasto, una deuda o un saldo negativo se muestran en color
   normal (`foreground`) con su signo `−`. El rojo es solo para errores y "Eliminar".
5. **La privacidad es una función.** Upstream todo monto pasa por un componente que se puede
   enmascarar. En las apps nativas aún no hay modo privacidad (decisión consciente); si se
   agrega, que sea un solo componente de monto, no `if` regados.

## Tokens (hex sRGB, claro / oscuro)

| Token | Claro | Oscuro | Uso |
|---|---|---|---|
| `background` | `#ffffff` | `#1c1c1c` | Fondo de página |
| `foreground` | `#0a0a0a` | `#fafafa` | Texto normal, montos (también negativos) |
| `card` / `cardForeground` | `#ffffff` / `#0a0a0a` | `#1c1c1c` / `#fafafa` | Tarjetas (igual que el fondo; las separa el borde) |
| `popover` | `#ffffff` | `#0a0a0a` | Menús, popovers |
| `primary` / `primaryForeground` | `#171717` / `#fafafa` | `#fafafa` / `#171717` | Acción principal, relleno de barras de progreso |
| `secondary` / `muted` / `accent` | `#f5f5f5` | `#262626` | Rellenos tranquilos, pista de barras, hover |
| `mutedForeground` | `#737373` | `#a1a1a1` | Texto secundario, etiquetas, tendencia desfavorable |
| `border` | `#e5e5e5` | `#343434` | Bordes de tarjeta, separadores |
| `input` | `#e5e5e5` | `#4a4a4a` | Borde de campos |
| `ring` | `#d4d4d4` | `#525252` | Foco |
| `success` | `#007136` | `#5bcc80` | Ingresos (con `+`), tendencias favorables, presupuesto en orden |
| `warning` | `#bb4d00` | `#ffb900` | Avisos accionables, presupuesto ≥ 80 %, tarjeta excedida |
| `warningForeground` | `#fafafa` | `#171717` | Texto sobre relleno `warning` |
| `destructive` | `#e7000b` | `#ff6467` | Errores, botón/menú "Eliminar" |

Insignias (`Badge`): `success`/`warning` = texto del token sobre el mismo token al 10 % con borde
al 20 %; `destructive` = relleno `destructive` (60 % en oscuro) con texto blanco; `secondary` =
relleno `secondary`. Esquinas de 6 pt (`rounded-md`), texto `caption` medium.

## Gráficas: tema `colorful` fijo

Upstream el usuario elige tema de gráficas; `colorful` es el predeterminado y es el **único** que
implementan las apps nativas (sin selector). Las series usan solo `chart1…chart10` o un token de
rol; **nunca** `success`/`destructive` en una serie.

| Slot | Claro | Oscuro | | Rol | Claro | Oscuro |
|---|---|---|---|---|---|---|
| `chart1` | `#155dfc` | `#51a2ff` | | `chartIncome` (ingresos) | `#00bc7d` | `#00d492` |
| `chart2` | `#00bc7d` | `#00d492` | | `chartExpense` (gastos) | `#fb2c36` | `#ff6467` |
| `chart3` | `#fe9a00` | `#ffb900` | | `chartAccountLine` (saldo) | `#27272a` | `#fafafa` |
| `chart4` | `#ff2056` | `#ff637e` | | `chartAccountGain` / `chartEquity` | `#00bc7d` | `#00bc7d` |
| `chart5` | `#8e51ff` | `#a684ff` | | `chartMortgage` | `#fe9a00` | `#fe9a00` |
| `chart6` | `#00b8db` | `#00d3f2` | | `chartLiability` (deudas) | = `destructive` | = `destructive` |
| `chart7` | `#ff6900` | `#ff8904` | | `spent` (gastado) | `#155dfc` | `#51a2ff` |
| `chart8` | `#00bba7` | `#00d5be` | | `allocated` (asignado) | `#bedbff` | `#193cb8` |
| `chart9` | `#fb64b6` | `#fda5d5` | | `spentPrev` (periodo anterior) | `#51a2ff` | `#155dfc` |
| `chart10` | `#7c86ff` | `#a3b3ff` | | | | |

- Ingresos siempre con el mismo color (`chartIncome`) en todas las gráficas.
- El uso de una tarjeta de crédito se dibuja con `chart2` (área con degradado hacia transparente).
- Series por categoría/etiqueta: el color propio de la categoría/etiqueta (tono 500 de la tabla de
  abajo); si no tiene, `chart1…8` por índice.
- Mapa de calor (calendario de gasto): rampa de un solo slot (`chart1`) por opacidad, celda vacía
  en `muted`.

### Colores de etiqueta y categoría (datos del usuario)

El servidor manda el nombre de color de Tailwind. Chip: texto 700/300 sobre fondo 100 (claro) o
900 al 30 % (oscuro). Punto o serie de gráfica: 500.

| Nombre | 100 | 300 | 500 | 700 | 900 |
|---|---|---|---|---|---|
| amber | `#fef3c6` | `#ffd230` | `#fe9a00` | `#bb4d00` | `#7b3306` |
| blue | `#dbeafe` | `#8ec5ff` | `#2b7fff` | `#1447e6` | `#1c398e` |
| cyan | `#cefafe` | `#53eafd` | `#00b8db` | `#007595` | `#104e64` |
| emerald | `#d0fae5` | `#5ee9b5` | `#00bc7d` | `#007a55` | `#004f3b` |
| fuchsia | `#fae8ff` | `#f4a8ff` | `#e12afb` | `#a800b7` | `#721378` |
| gray | `#f3f4f6` | `#d1d5dc` | `#6a7282` | `#364153` | `#101828` |
| green | `#dcfce7` | `#7bf1a8` | `#00c950` | `#008236` | `#0d542b` |
| indigo | `#e0e7ff` | `#a3b3ff` | `#615fff` | `#432dd7` | `#312c85` |
| lime | `#ecfcca` | `#bbf451` | `#7ccf00` | `#497d00` | `#35530e` |
| neutral | `#f5f5f5` | `#d4d4d4` | `#737373` | `#404040` | `#171717` |
| orange | `#ffedd4` | `#ffb86a` | `#ff6900` | `#ca3500` | `#7e2a0c` |
| pink | `#fce7f3` | `#fda5d5` | `#f6339a` | `#c6005c` | `#861043` |
| purple | `#f3e8ff` | `#dab2ff` | `#ad46ff` | `#8200db` | `#59168b` |
| red | `#ffe2e2` | `#ffa2a2` | `#fb2c36` | `#c10007` | `#82181a` |
| rose | `#ffe4e6` | `#ffa1ad` | `#ff2056` | `#c70036` | `#8b0836` |
| slate | `#f1f5f9` | `#cad5e2` | `#62748e` | `#314158` | `#0f172b` |
| stone | `#f5f5f4` | `#d6d3d1` | `#79716b` | `#44403b` | `#1c1917` |
| teal | `#cbfbf1` | `#46ecd5` | `#00bba7` | `#00786f` | `#0b4f4a` |
| violet | `#ede9fe` | `#c4b4ff` | `#8e51ff` | `#7008e7` | `#4d179a` |
| yellow | `#fef9c2` | `#ffdf20` | `#f0b100` | `#a65f00` | `#733e0a` |

Nombre desconocido → `neutral`.

## Tipografía

- **IBM Plex Sans** en todo (Regular, Medium, SemiBold, Bold; OFL, archivos TTF estáticos de
  github.com/IBM/plex). Nada de SF Rounded / `design: .rounded`, ni Google Sans Flex, ni serifas.
- Cifras alineadas en columna: dígitos tabulares (`.monospacedDigit()` /
  `fontFeatureSettings = "tnum"`). Upstream usa Google Sans Code para IDs y columnas de cifras;
  en las apps nativas basta con dígitos tabulares.
- Montos: `semibold` + tabulares. Cifra protagonista de una tarjeta ≈ `text-2xl` (24 pt), fila de
  cifras dentro de una tarjeta ≈ 16 pt, cuadrícula de cifras ≈ 18 pt. El encabezado héroe
  (patrimonio, flujo) puede ir a `text-4xl` (36 pt).
- Etiqueta de una cifra: `caption`/12 pt en `mutedForeground`. Título de página: semibold 20 pt
  (escritorio) / 26 pt (teléfono). Título de tarjeta: semibold, 16 pt.

## Superficies y forma

- **Tarjeta** = fondo `card` + borde de 1 pt `border` + esquinas de **12 pt** (`rounded-xl`) +
  **sin sombra, sin material, sin degradados**. Relleno: 24 pt (tarjeta en página), 16 pt
  (tarjeta chica en cuadrícula, dentro de hoja/diálogo), 0 (lista cuyas filas traen su relleno,
  con separadores `border`).
- `--radius` = 10 pt: botones y campos 8 pt, insignias 6 pt, mosaicos `muted` 8 pt.
- **Mosaico de cifra (`StatTile`)**: etiqueta `caption` `mutedForeground`, valor semibold
  tabular, opcional tendencia y descripción. Variante `muted`: fondo `muted` al 50 %, 16 pt de
  relleno, 8 pt de esquinas, sin borde.
- **Barra de progreso**: pista `secondary`, relleno `primary`, cápsula; nunca pasa del 100 % (el
  exceso se dice en texto). Excedida: relleno `warning`.
- **Estado vacío**: icono `mutedForeground` + texto corto que diga qué llenará el espacio; dentro
  de una tarjeta sin marco extra.
- **Carga**: esqueletos con la forma del contenido; spinner solo para acciones en curso.
- Fondo de página liso (`background`). Sin velos o degradados de color por sección. En Mac la
  barra lateral y la toolbar siguen siendo del sistema (vidrio); el contenido es plano.
- Espaciado: 16 pt de relleno de página, 24 pt entre bloques, 8 pt entre etiqueta y control.

## Reglas de color por caso

| Caso | Color |
|---|---|
| Ingreso / monto a favor | `success` con signo `+` |
| Gasto, deuda, saldo negativo | `foreground` con signo `−` (nunca rojo) |
| Tendencia favorable (más ingreso/ahorro, menos gasto/deuda) | `success` (a veces al 70 %) + flecha |
| Tendencia desfavorable | `mutedForeground` + flecha (nunca rojo) |
| Presupuesto < 80 % | cifras `success`; barra `primary` |
| Presupuesto 80–99 % | cifras `warning` al 70 % |
| Presupuesto ≥ 100 % | cifras `warning`; barra `warning` llena; insignia `warning` |
| Tarjeta sobre el límite | cifras y barra `warning`; insignia "Excedida" `destructive` |
| Pago vencido / acción pendiente | `warning` (no es un error del sistema) |
| Error de conexión, de validación, "Eliminar" | `destructive` |
| Meta cumplida / completada | insignia `success` |
| Meta atrasada / no cumplida | insignia `warning` / `secondary` |
| Estado informativo ("estimado", "en curso") | insignia `secondary` |
| Iconos de tipo de cuenta | `mutedForeground` sobre `muted` (sin color por tipo) |

En el widget (modo tintado/vidrio solo sobrevive la opacidad) aplica lo mismo; marca con
`widgetAccentable()` solo lo que sea relleno de datos.

## SwiftUI (wispr-mac)

- Tokens en `Shared/DesignSystem.swift`: `enum DS` con `Color` dinámicos claro/oscuro
  (`NSColor(name:dynamicProvider:)`). Fuente: `Font.plex(_ style:)` y `Font.plex(size:)` (IBM
  Plex Sans con `relativeTo:` para Dynamic Type); las TTF van en `Shared/Fonts/` y se registran
  con `DSFonts.register()` en la app y en el `WidgetBundle`.
- Tarjeta: `.card()` (24 pt) / `.card(.small)` (16 pt) de `App/Views/Surface.swift`. Mosaico:
  `Figure` (`size: .small/.medium/.large`). Insignia: `Pill(text:, tone:)` con tonos `.secondary`,
  `.muted` (tendencia desfavorable), `.success`, `.warning`, `.destructive` (relleno
  `DS.destructiveFill`, al 60 % en oscuro). Icono de fila: `IconTile`.
- Área de contenido: `.contentStyle()` (Plex, `DS.background`, tinte `DS.controlTint`). El tinte
  de controles no es `primary`: macOS pone texto blanco sobre el tinte, así que en oscuro usa
  `ring` (#525252) para que botones y casillas se lean.
- Las gráficas de Swift Charts reciben colores `DS.chart*` o de rol (sin `.gradient` en series,
  salvo el área de uso: de `chart2` al 30 % a transparente).
- Widget: el texto tenue usa `.secondary` (jerárquico), no `DS.mutedForeground`, y las pistas de
  anillos y barras van por opacidad cuando `widgetRenderingMode != .fullColor`: en modo
  tintado/vidrio un color opaco se vuelve blanco entero.
- Verificación: `grep -rnE '\.(red|green|orange|yellow|blue|teal|indigo|purple|pink|mint|cyan|brown)\b|design: \.rounded|regularMaterial' App Shared Widget`
  no debe encontrar nada fuera de `Shared/DesignSystem.swift`.

## Jetpack Compose (wispr-android)

- `ui/theme/`: un `WisprColors` (data class) con los tokens de arriba para claro y oscuro,
  expuesto con un `CompositionLocal`; mapea a `MaterialTheme.colorScheme` así: `background`/
  `surface` = `background`, `onSurface` = `foreground`, `surfaceVariant`/`surfaceContainer*` =
  `muted`, `onSurfaceVariant` = `mutedForeground`, `outline` = `border`, `outlineVariant` =
  `border`, `primary` = `primary`, `onPrimary` = `primaryForeground`, `error` = `destructive`.
  Sin dynamic color.
- Tipografía: `FontFamily(Font(R.font.ibm_plex_sans_regular, W400), …medium W500, …semibold W600,
  …bold W700)` en todos los estilos de `Typography`; cifras con
  `TextStyle(fontFeatureSettings = "tnum")`.
- Tarjeta: `OutlinedCard`/`Card` con `colors = CardDefaults.cardColors(containerColor =
  background)`, `border = BorderStroke(1.dp, border)`, `shape = RoundedCornerShape(12.dp)`,
  `elevation = 0.dp`.
- Material 3 Expressive se puede seguir usando para componentes (navegación, indicadores), pero
  con este esquema fijo y estas formas: nada de colores por sección ni velos.
- Glance: mismos hex (`ColorProvider(day = …, night = …)`).

## Qué no hacer

- Rojo para gastos, deudas o tendencias malas.
- Verde/rojo del sistema o de la paleta directo en una vista (`.green`, `Color.Red`,
  `Color(0xFF…)` fuera de la capa de tokens).
- `success`/`destructive` como color de una serie de gráfica.
- Tarjetas con sombra, material, vidrio o degradado; velos de color por pantalla.
- Fuentes redondeadas o del sistema en el contenido.
- Valores convertidos a ojo: si cambian, se regeneran desde el oklch con un script.
