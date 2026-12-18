# LIGOWSKY LAB design system (Flat Glass · Brand Blue)

Source: the **Flat Glass · Brand Blue** theme (`AppTheme.swift`, `AppComponents.swift` and the font files in the
owner's `Theme-Colors` folder, copied from the Android app's `src/ui/tokens.ts`), applied on 3 Nov 2026 in place of the
earlier black‑and‑white system. Code: `Packages/TrapDesign` (SwiftUI). The `BW*` names stayed so screens did not
change; this document maps them to the theme and records where the app departs from it, and why.

## 1. Principles taken from the theme

- **Five brand colours**: blue `#2596BE`, grey `#666666`, light grey `#EBEAEA`, black and white. Green, amber and red only for real status (the G / Y / R results, errors, delete).
- **One flat background per screen**, no gradients: `#EBEAEA` light, black dark.
- **Glass cards**: a light fill with a 1 pt white edge, 16 pt radius and a blue‑tinted shadow. Glass buttons and icon buttons use the same recipe.
- **Two shadows only**, both tinted rgb(20, 71, 108): `control` (0 4 8, 15 %) and `card` (0 8 16, 20 %).
- **Inter for text** (400 / 500 / 600, never bold), **Bebas Neue for display titles and big numbers**.
- **Radii**: chip 10 · buttons, inputs, icon buttons 12 · cards and panels 16 · dialogs 18 · pills capsule.

## 2. Where the app departs from the theme, and why

| Theme | App | Why |
|---|---|---|
| Filled buttons in `#2596BE` with white text | **Deep blue `#1A6F8E`** (`BW.accentFill`, the theme's own link colour) for primary buttons, selected choices and table headers; `#2596BE` (`BW.accent`) for bars, rules, the current target and chart fills | White on `#2596BE` is 3.4:1; the app keeps text at WCAG AA 4.5:1 (5.7:1 on the deep blue). Owner's decision, 3 Nov. |
| System tint brand blue | `BW.tint`: deep blue in light (5.7:1 on white rows), brand blue in dark (5.0:1 on dark rows) | Form buttons and links are text. |
| Dark surfaces are see‑through | The timer readout and the round‑complete panel stay **black in both appearances** (`BW.panel`), with a faint white edge in dark mode | Owner's decision: white digits on black read best in sun on the range. |
| Glass fill white 55 % with backdrop blur | Opaque `BW.paper` (`#F6F6F6` / `#141414`, the same colour the glass shows on the flat background), no blur | Over one flat colour the blur adds nothing; an opaque fill keeps zebra rows and stacked cards one shade. |
| Delete red `#FF2C2C` | `BW.destructive` `#DC3545` / `#DC2626` | White text needs 4.5:1. |
| Theme status green / red | The existing `success` / `warning` / `danger` sets | Already AA‑checked in light and dark, and the G / Y / R results need amber, which the theme lacks. |
| Text sizes in px | Dynamic Type: every Inter and Bebas style uses `Font.custom(_:size:relativeTo:)` on the theme's scale | Accessibility and App Review. Only the timer readout and the scorecard keep fixed sizes. |
| Feather icons | SF Symbols in their `.fill` variants | Built into iOS. |
| Floating bottom nav (`AppBottomNav`) | `BWBottomNav` on iPhone, in place of the system tab bar; the black sidebar stays on iPad | Owner's decision, 4 Nov: iOS 26's tab bar is a fixed capsule (≈ 30 pt container and ≈ 26 pt highlight radii) that cannot take the theme's 16 / 14 pt. |
| Inactive nav items muted | Every icon and label in `BW.tint`; the selected item on a deep‑blue tile in white | Owner's request, 4 Nov. |
| Five or more nav items | Record, Timer, Rounds, Analysis and a **More** menu for Schemes and Settings; the slot takes the open item's icon and title | Six places, five slots on a phone. |
| Section titles without rules | Same: `BWSectionLabel` and `BWCardTitle` lost the 2 pt ink rule | Follows the theme. |
| Screen side padding 20 | `BWMetrics.gutter` stays 16 | Seven‑column tables on a phone need the width. |

## 3. Colour tokens

| Token | Role | Light | Dark |
|---|---|---|---|
| `BW.ink` | strongest text: scores, titles, values | `#000000` | `#FFFFFF` |
| `BW.paper` | cards, sheets (opaque glass) | `#F6F6F6` | `#141414` |
| `BW.surface` | page background (`theme.bg`) | `#EBEAEA` | `#000000` |
| `BW.surfaceAlt` | zebra rows, quiet boxes | `#EFEFEF` | `#1F1F1F` |
| `BW.border` | hairlines, dividers | `#E2E1E1` | `#2E2E2E` |
| `BW.borderStrong` | control borders (`theme.outline`) | `#C4C4C4` | `#333333` |
| `BW.glassBorder` | glass edge on cards and buttons | white 85 % | white 16 % |
| `BW.glassFill` | glass buttons and icon buttons | white 60 % | white 8 % |
| `BW.text` | body text | `#000000` | `#FFFFFF` |
| `BW.textSecondary` | field labels, section titles (7.0:1) | `#4D4D4D` | `#D9D9D9` |
| `BW.textMuted` | hints, units (4.8:1 on `surface`) | `#666666` | `#A6A6A6` |
| `BW.accent` | brand blue for non‑text marks | `#2596BE` | `#2596BE` |
| `BW.accentFill` / `BW.onAccent` | filled controls with white text (5.7:1) | `#1A6F8E` / white | same |
| `BW.accentSoft` | pressed and selected highlights | blue 14 % | blue 24 % |
| `BW.tint` | system tint; bottom-nav icons and labels | `#1A6F8E` | `#2596BE` |
| `BW.navFill` | bottom-nav glass over a frosted backdrop | white 65 % | black 88 % |
| `BW.panel` / `BW.onPanel` | timer readout, round complete, iPad sidebar | black / white | same |
| `BW.panelBorder` | panel edge | none | white 16 % |

Status sets are unchanged, each with foreground, background, border and dot:

| Token | Foreground | Background | Border | Dot |
|---|---|---|---|---|
| `BW.success` | `#065F46` | `#ECFDF5` | `#A7F3D0` | `#10B981` |
| `BW.warning` | `#92400E` | `#FFFBEB` | `#FDE68A` | `#F59E0B` |
| `BW.danger` | `#991B1B` | `#FEF2F2` | `#FECACA` | `#EF4444` |
| `BW.neutral` | text secondary | surface | border | text muted |
| `BW.accentStatus` | white | deep blue | deep blue | white |

In dark mode the status foreground becomes the light border tint and the background becomes the dot colour at 15 % opacity.

Shooting domain mapping (keeps the G / Y / R meaning of the web app):

| Meaning | Token |
|---|---|
| Hit with the first shot (G) | `BW.hitFirst` = success |
| Hit with the second shot (Y) | `BW.hitSecond` = warning |
| Lost (R) | `BW.lost` = danger |
| Delete, NO TARGET | `BW.destructive` `#DC3545` (`#DC2626` dark, for 4.5:1 with white `BW.onDestructive`) |
| Selected direction | `BW.accentStatus` |
| Target number on the Record and Finals panels ("TARGET 13") | `BW.targetNumber` `#B45309` (4.65:1 on `paper`; `#FBBF24` dark). Was `#D97706`, 2.95:1, until 20 Nov 2026 |
| Station number ("STATION 2") | `BW.stationNumber` `#047857` (5.07:1 on `paper`; `#34D399` dark). Was `#059669`, 3.49:1, until 20 Nov 2026 |

## 4. Typography

Fonts live in `Packages/TrapDesign/Sources/TrapDesign/Resources/Fonts` (SIL OFL 1.1, licences beside them) and are
registered by `BWAppearance.install()` in `TrapAppRoot.init`, which also sets the navigation bar titles in Inter
SemiBold. Without registration every style falls back to the system font.

| Theme style | Token | Face, size at default text size |
|---|---|---|
| `type.figure` / `type.hero` | `BWFont.valueLarge`, `BWFont.readout(size:)` | Bebas Neue, tabular digits; the readout is fixed |
| display titles | `.bwDisplay(_:)`, `BWFont.display(_:)` | Bebas Neue × 1.25, uppercase, tracking 1 |
| `type.h1`, `type.title` | `BWFont.heading` | Inter SemiBold 24 |
| `type.subtitle` | `BWFont.subheading` | Inter SemiBold 18 |
| `type.body` | `BWFont.body` | Inter Regular 15 |
| secondary | `BWFont.secondary` | Inter Regular 14 |
| `type.caption` | `BWFont.note` | Inter Regular 13 |
| `type.micro` | `.bwLabel()` | Inter SemiBold 11, uppercase, tracking 0.8 |
| `type.overline` | `BWSectionLabel` | Inter SemiBold 12, uppercase, tracking 0.7, `textSecondary`; **centred in its card** (a trailing control stays on the right edge; `centered: false` for left), owner's choice 13 Nov 2026 |
| values (times, ids, table cells) | `BWFont.value(_:weight:)` | Inter with tabular digits |
| buttons (`type.heading`) | `.bwPrimary`, `.bwDestructive` | Inter SemiBold 16; glass buttons Inter Medium 15 |
| any style, fixed | `BWFont.inter(fixed:weight:)`, `BWFont.numeric(fixed:)` | for the printed scorecard |

## 5. Metrics

| Theme | Token |
|---|---|
| spacing 4 / 8 / 12 / 16 / 20 / 24 / 32 / 48 | `BWMetrics.s1 … s12` |
| radius chip 10, control 12, active nav item 14, card and nav 16, dialog 18, pill | `radiusSM`, `radiusMD`, `radiusItem`, `radiusLG`, `radiusXL`, `Capsule` |
| borders 1 px | `hairline` (1.5 `stroke` for pills) |
| touch: control 48, action 44, icon 44 | `controlHeight`, `actionHeight`, `iconButton` |
| `shadow.primary`, `shadow.secondary` | `Shadow.control`, `.card` (and `.raised`), tint `BWMetrics.shadowTint` |
| motion 180 ms cubic‑bezier(0.22, 1, 0.36, 1), press scale 0.98 | `BWMotion.fast`, `pressedScale` |

## 6. Components

| Theme component | SwiftUI |
|---|---|
| `GlassCard` | `.bwCard()` |
| KPI card | `BWKPITile` (plain card, no accent rule; owner, 14 Nov 2026) |
| identity banner | `.bwCard()` (no accent rule; owner, 14 Nov 2026) |
| `SectionTitle` | `BWSectionLabel`; `BWCardTitle` for Bebas titles |
| field label | `.bwLabel()`, `BWField` |
| `AppBadge`, `StatusBadge` | `BWPill(status:dot:uppercase:)` |
| status dot | `BWStatusDot` |
| `PrimaryButtonStyle` | `.buttonStyle(.bwPrimary)` (deep blue, `control` shadow) |
| `GlassButtonStyle` | `.buttonStyle(.bwSecondary)` |
| destructive | `.buttonStyle(.bwDestructive)` |
| `AppIconButton` (glass) | `.buttonStyle(.bwIcon)` / `onInk: true` on a panel |
| `AppBottomNav` | `BWBottomNav(items:more:selection:)`: 16 pt frosted glass bar (`navFill` over `.regularMaterial`, white edge, `card` shadow), items 52 pt tall, the selected one a 14 pt (`radiusItem`) deep‑blue tile with the `control` shadow. Text capped at Dynamic Type xLarge, with the large content viewer on long press, as a system tab bar does. Hidden while the keyboard is up. |
| table | `BWTableHeader` (deep blue), `.bwTableRow(index:)` |
| black panel | `BWInkPanel` (`BW.panel`) |

## 7. Breakpoints and iPad

| Window width | `Breakpoint` | Layout | Touch target | Navigation |
|---|---|---|---|---|
| < 600 pt | `.phone` | one column | 44 pt | tab bar |
| 600 to 1099 pt (8" iPad, Split View) | `.tabletSmall` | master‑detail 40 / 60 | 48 pt | sidebar 180 pt or tab bar |
| ≥ 1100 pt (11" and 13" iPad landscape) | `.tabletLarge` | master‑detail 35 / 65 where the master gets 375 pt (13" landscape; not 11", see below), three columns where useful | 48 pt | sidebar 220 pt |

The breakpoint is the window; a split lives in the space it is given. Beside the sidebar, `AdaptiveSplit` puts
master and detail side by side only when the master column gets at least a phone's width (375 pt), so an 8" iPad,
a 13" iPad in portrait and an 11" iPad in landscape (1210 pt: 990 pt beside the sidebar, 346 pt for the master) show
Record and Rounds as one column, as on a phone; a 13" iPad in landscape (1376 pt: 404 pt for the master) splits; `\.splitActive` tells rows whether
to select or push.

`BreakpointReader` at the root publishes `\.breakpoint`; `AdaptiveSplit` lays out master and detail; `BWKeys` holds
the hardware‑keyboard shortcuts (Space start/stop, 1 2 3 directions, G Y R results, N no target, ⌘Z undo, arrows
previous/next, ⌘S save, ⌘E share). Safe areas come from the system; split panes respect the trailing inset.

## 8. Where each screen uses it

- **Record**: range data and conditions in glass cards; the 25‑target entry uses deep‑blue selected directions and status pills for results; the current target in the strip has a brand‑blue frame; the ledger is a `BWTableHeader` table with zebra rows; the round‑complete panel is black.
- **Timer**: the readout in Bebas Neue on the black panel (on the Timer page of an iPad or Android tablet at
  `BWFont.readoutLargeSize`, four times the usual size and scaled down to the panel's width; the usual size on a
  phone and beside Record; owner, 11 Dec 2026); the level meter fills brand blue past the threshold; audio‑in line in muted text.
- **Rounds**: list rows with a leading accent for the selected round; KPI tiles at the top (rounds, hit rate, average 1st shot).
- **Analysis**: `BWSectionLabel` per dimension, `BWTableHeader` tables, `BWKPITile` overview, brand‑blue trend bars and bullets.
- **Schemes**: deep‑blue header table, 15 machines per scheme.
- **Settings**: grouped cards; destructive actions in `.bwDestructive`.
- **iPad**: `NavigationSplitView` with a black sidebar (`BW.panel`), the active item on deep blue with white text.
- **Scorecard (PNG / PDF)**: white page, deep‑blue header band and table header, Bebas Neue for the brand line and the score, Inter elsewhere with tabular digits.

## 9. Logo mark and the opening animation

The opening animation (plan of 9 Dec 2026; owner: the caption shows only there) draws the logo's emblem as vectors,
not the raster logo. Source: `Tools/brand/make_logo_mark.js`, which writes `Tools/brand/logo-mark/`:

| File | Use |
|---|---|
| `logo-mark.svg` | the emblem on a light ground, one group per layer, every path with an id |
| `logo-mark-dark.svg` | the same on a dark ground (only the crosshair changes, as in the dark PNG) |
| `logo-mark-intro.svg` | the last frame: emblem and caption |
| `logo-mark.json` | path data, colours and caption: what the Flutter painter and the SwiftUI `Canvas` are generated from |

Shapes are traced from `logo.jpeg` (1600 × 800) in its coordinates, frame `220 40 1170 460`. To change one, move its
edge points in the script and run `node Tools/brand/make_logo_mark.js`; never edit the outputs. The same run writes
`ligowsky_flutter/packages/trap_design/lib/src/logo_mark_data.g.dart` and
`Packages/TrapDesign/Sources/TrapDesign/LogoMarkData.generated.swift`, which `LogoMarkPainter` / `LogoMark` and the
`LogoIntro` overlay of each app draw from (ADR-029).

| Layer (draw order) | Paths | Moment in the animation |
|---|---|---|
| `layer-loop` | `loop-blue`, `loop-orange-inner`, `loop-right`, `loop-upper-strand` | drawn on by trimming `guide-loop` (a thick stroke used as a mask) |
| `layer-speed-lines` | `speed-a`, `speed-b`, `speed-c` | streak in behind the clay |
| `layer-crosshair` | `ring-1`…`ring-4`, `tick-top`, `tick-right`, `tick-bottom` | close in and lock on: **PRECISION** |
| `layer-clay` | `clay-rim`, `clay-face`, `clay-dome`, `clay-top` | rides `guide-flight`, then breaks: **PERFORMANCE** |
| `layer-caption` | `caption-precision`, `-performance`, `-intelligence` | word by word; **INTELLIGENCE** on the hold |
| `guides` (not drawn) | `guide-loop`, `guide-flight` | motion paths only |

Logo colours (teal and orange) belong to the mark only, like the PNG; they are not UI tokens and never appear on a
control. The caption is text, not artwork: "Precision · Performance · Intelligence", Inter SemiBold, upper case,
tracking 0.12 em, words in the caption ink (`#2E3A46` light, `#E6EAEE` dark), separators in the logo orange. In the
app it is one constant (`brandTagline`) and drawn with `BWFont`, so it follows Dynamic Type and stacks on three lines
when it does not fit. The wordmark "LIGOWSKY LAB" stays the raster image.
