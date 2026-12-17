# Sky web -> Flutter port checklist (PORTING.md)

Oracle: `apps/sky_web/` (React 19 + Vite + Tailwind v4). **Frozen** as of this
checklist: bugfix-only from here on; feature work goes to `apps/sky_flutter/`
or `packages/sky_core/`.
Target: `apps/sky_flutter/` (Flutter 3.50, native Linux desktop first,
`material_ui` imported app-wide).
Target form (Step 1, settled, recorded in `AGENTS.md`): **embedded core** —
the Flutter app depends on `packages/sky_core` by path, imports
`package:sky_core/sky_core.dart`, and calls the typed `SkyBackend` facade
directly. There is no HTTP/SSE client, no `baseUrl`, and no embedded HTTP
server in the Flutter app. Platforms: Linux desktop and Android; web only as
the frozen oracle.
`packages/sky_server` stays the web-only thin shelf adapter over the same
facade; every route calls it 1:1.

## Step 0 inventory

### Tokens (`apps/sky_web/src/index.css`)

Both schemes, copied into `lib/theme/app_theme.dart` (`SkyColors`) and checked
against this stylesheet by `test/theme_test.dart` (colors + all five shadow
lists).

| Token | Dark (default in `:root`) | Light (`:root[data-theme='light']`) |
|---|---|---|
| `--color-canvas` | `#0b0c0e` | `#f2f4f6` |
| `--color-surface` | `#111316` | `#f8f9fb` |
| `--color-surface-2` | `#181b1f` | `#ffffff` |
| `--color-surface-3` | `#23272d` | `#e6e9ed` |
| `--color-ink` | `#f1f3f5` | `#101317` |
| `--color-muted` | `#a4acb7` | `#58616d` |
| `--color-primary` | `#f1f3f5` | `#101317` |
| `--color-on-primary` | `#0b0c0e` | `#fbfcfd` |
| `--color-line` | `#2b3037` | `#dce0e6` |
| `--color-line-strong` | `#404852` | `#b7bec8` |
| `--color-danger` | `#f1f3f5` | `#101317` |
| `--color-ok` | `#f1f3f5` | `#101317` |
| `--color-canvas-glow` | `#13161a` | `#ffffff` |
| `--color-primary-hover` | `#ffffff` | `#000000` |
| `--color-surface-3-hover` | `#2d3239` | `#dadee4` |

Shadows (CSS box-shadow lists; Flutter `List<BoxShadow>`, two layers each):

| Token | Dark | Light |
|---|---|---|
| `--shadow-elevation-1` | `0 1px 2px rgba(0,0,0,.4), 0 1px 3px rgba(0,0,0,.22)` | `0 1px 2px rgba(16,19,23,.07), 0 1px 3px rgba(16,19,23,.05)` |
| `--shadow-elevation-2` | `0 2px 6px rgba(0,0,0,.42), 0 1px 2px rgba(0,0,0,.3)` | `0 2px 6px rgba(16,19,23,.08), 0 1px 2px rgba(16,19,23,.05)` |
| `--shadow-elevation-3` | `0 10px 24px rgba(0,0,0,.45), 0 3px 8px rgba(0,0,0,.32)` | `0 10px 24px rgba(16,19,23,.08), 0 3px 8px rgba(16,19,23,.05)` |
| `--shadow-float` | `0 14px 32px rgba(0,0,0,.5), 0 4px 10px rgba(0,0,0,.35)` | `0 16px 36px rgba(16,19,23,.11), 0 4px 10px rgba(16,19,23,.06)` |
| `--shadow-composer-focus` | `0 18px 40px rgba(0,0,0,.55), 0 6px 14px rgba(0,0,0,.35)` | `0 18px 40px rgba(16,19,23,.14), 0 6px 14px rgba(16,19,23,.08)` |

- `color-scheme`: dark default; light on `[data-theme='light']`.
- Font: `--font-sans: 'JetBrains Mono', ui-monospace, monospace`; web
  `@font-face` points at `src/assets/fonts/JetBrainsMono.ttf`. Flutter bundles
  the same TTF as family `JetBrainsMono` (`assets/fonts/JetBrainsMono.ttf`).
  There is no separate mono family on the web; code/tables inherit JetBrains
  Mono too.
- Breakpoints: Tailwind defaults, **no** `--breakpoint-*` overrides — `sm` 640,
  `md` 768, `lg` 1024, `xl` 1280 (`lib/theme/breakpoints.dart`). Only `sm:` and
  `md:` classes exist in the web source now (`md:` only on the theme radio
  label/flex alignment inside Button/Settings); implement every responsive rule
  from the viewport width, not a parent's `LayoutBuilder` width.
- `@utility` / component CSS:
  - `pressable`: 120ms cubic-bezier(0.2,0,0,1) transform, 150ms bg/shadow/color/opacity;
    `:active:not(:disabled)` scale 0.98.
  - `focus-ring-within`: 2px solid ink outline with 2px offset.
  - `message-enter`: opacity 0 + translateY(6px) -> 1/0, 220ms cubic-bezier(0.22,1,0.36,1) both.
  - `page-enter`: opacity 0 + translateY(5px) -> 1/0, 200ms same curve.
  - `skeleton-pulse`: 1.6s ease-in-out infinite opacity 1 <-> .45.
  - `wait-dot`: 1.1s ease-in-out 3-dot wave, 0/80/100% opacity .25 translateY 0,
    40% opacity 1 translateY(-3px), 160ms delay per dot.
  - `material-surface`: `radial-gradient(120% 72% at 50% 0%, canvas-glow 0%, canvas 56%)`.
  - `composer-shell`: 2px outline transparent offset 2; transition box-shadow
    160ms / outline-color 140ms; `:focus-within` outline ink + shadow-composer-focus;
    `[data-invalid='true']` dashed ink outline.
  - `.brand-badge`: dark = primary bg/on-primary; light = surface-3 bg/ink +
    line-strong border.
  - `.appearance-switcher`: line 85% border-ish, surface-3/62% bg; light =
    surface-3 solid. `.appearance-thumb`: line-strong border, surface-3 bg,
    elevation-1 shadow; light = line border, surface-2 bg.
  - Slim 6px arrow-free scrollbars on `.chat-scroll` / `.composer-scroll`
    (thumb muted at 38%-48% mix, transparent track).
  - `::selection` ink bg/canvas ink; focus-visible outline ink 2px offset 2.
  - `prefers-reduced-motion`: disables message/page/skeleton/wait animations and
    forces instant transitions/scroll.
- Markdown CSS (`.markdown`): spacing .6em block margins, h1 1.35em/h2 1.2em/h3
  1.08em/h4 1em weight 600 line-height 1.3 tracking -0.01em, lists padding-left
  1.35em/disc/decimal, li margin .22em, markers muted, strong 600, links ink
  underline offset 2 color muted hover ink, inline code radius 6px surface-3
  padding .12em .36em size .86em, pre surface-2 border line radius 12px padding
  .85em 1em, pre code transparent size .84em line-height 1.6, blockquote 2px
  line-strong left padding .9em muted, hr line, table border-collapse line
  borders th/td padding .4em .65em left, th surface-3 weight 600, img radius 10,
  checkbox accent ink.

### Every file under `apps/sky_web/src/` accounted for

- `app/App.tsx` -> `apps/sky_flutter/lib/app.dart` (screen state chat/settings,
  owns controllers; `SettingsScreen` shown only when settings route active,
  chat kept mounted/hidden with inert on web -> `IndexedStack` + state).
- `main.tsx` -> `apps/sky_flutter/lib/main.dart` + `app.dart` (MaterialApp,
  startup open/failure/retry, lifecycle close).
- `index.css` -> `lib/theme/app_theme.dart`, `lib/shared/ui/*` primitives,
  `lib/shared/ui/sky_markdown.dart` (styles), `lib/shared/ui/sky_material_surface.dart`
  (gradient); tokens verified by `test/theme_test.dart`.
- `config/app.ts` -> app title/name constants in screens; storage keys
  `sky.theme`/`sky.apiKey` in `lib/data/settings_store.dart`. `API_BASE` and
  `BACKEND_UNREACHABLE` are **not ported** (embedded core has no HTTP).
- `shared/api.ts` -> **not ported** (no HTTP/SSE client). `ApiError` becomes the
  core `ApiFailure(statusCode, message, field)`; controllers catch it directly.
- `shared/ui/Button.tsx` -> `lib/shared/ui/sky_button.dart` (variants primary/
  secondary/ghost; sizes md/sm/icon/iconSm; shapes pill/soft; pressable scale
  0.98; disabled opacity .4/no shadow; focus ring; hover states).
- `shared/ui/SkyLogo.tsx` -> `assets/sky_logo.svg` + `lib/shared/ui/sky_logo.dart`
  (`SkyIcon`/`flutter_svg`); `.brand-badge` -> `lib/shared/ui/sky_brand_badge.dart`.
- `features/chat/types.ts` -> **no duplicated models**: core `ChatMessage`,
  `PendingAction`, `SentExchange`, `ActionResponse`, `ChatContract`,
  `ApiFailure`, `SkyChatEvent`; UI `SendError` is `ApiFailure` (message/field),
  `StreamStatus` is `SkyChatStatus(phase, round)`.
- `features/chat/chatApi.ts` -> `lib/data/sky_api.dart` (`SkyApi` interface +
  `SkyBackendApi` delegating to `SkyBackend`; no fetch/SSE parser/fallback POST).
- `features/chat/useChat.ts` -> `lib/features/chat/chat_controller.dart`
  (optimistic messages, pending id reuse for same text, frame-batched deltas,
  reset/done/error, merge sent exchange, apply action response, new chat,
  disabled/load/error flags; no HTTP fallback).
- `features/chat/format.ts` -> **screen agent** (time formatting, message count
  label, Sky/You author labels; no backend rule).
- `features/chat/components/ChatScreen.tsx` -> `lib/features/chat/chat_screen.dart`
  placeholder with the exact web Props; **screen agent** implements body.
- `features/chat/components/Composer.tsx` -> **screen agent** (inside chat
  feature; use `contract.textMaxLength`, `SkyTextField`/`SkyIcon`/`SkyButton`).
- `features/chat/components/MessageList.tsx` -> **screen agent** (use
  `SkyMarkdown`, `SkyIcon`, auto-scroll, actions).
- `features/settings/useSettings.ts` -> `lib/data/settings_store.dart` +
  `lib/features/settings/settings_controller.dart` (API key in
  `flutter_secure_storage`, never shared_preferences).
- `features/settings/useTheme.ts` -> `lib/theme/theme_preference.dart` +
  `lib/features/settings/settings_controller.dart` + `app.dart`
  (`shared_preferences` key `sky.theme`; System resolves via platform brightness).
- `features/settings/components/SettingsScreen.tsx` ->
  `lib/features/settings/settings_screen.dart` placeholder with the exact web
  Props; **screen agent** implements body.
- `assets/fonts/JetBrainsMono.ttf` -> copied to
  `apps/sky_flutter/assets/fonts/JetBrainsMono.ttf`, declared in pubspec.

### Screens, Props and states

- **Shell (`App.tsx`)**: `screen: 'chat' | 'settings'`. Chat remains mounted
  (`hidden inert`) while settings is open; returning restores focus. Flutter
  startup also owns opening the embedded core (loading `Opening Sky…`, failure
  `Sky could not start.` + error + Retry; closes DB/engine on exit/dispose).
- **ChatScreen Props**: `isLoading`, `loadError`, `onRetry`, `messages`,
  `totalMessages`, `contract`, `isSending`, `sendError`, `busyActionId`,
  `onConfirmAction`, `onCancelAction`, `onSend`, `onNew`, `onOpenSettings`.
  States:
  - loading: header `Connecting…` with muted dot, count badge `Loading`, body
    skeleton (user bubble + bot avatar/2 lines repeated twice, pulse); composer
    disabled.
  - load error/offline: header `Offline` with hollow ink dot, badge `Offline`,
    body circle WifiOff + `Sky is offline.` + `loadError` copy + primary Retry;
    composer disabled.
  - empty: brand badge 56/logo 32 elevation 2, `No messages yet.`, `Ask Sky
    anything to get started.`, primary `Say hello` (sends literal
    `hello`; label `Sending…` while sending, disabled).
  - loaded: header brand badge 36/logo 20 + `Sky` + `Online` dot ok, count badge
    `<n> message(s)` (tabular), settings icon button; MessageList log
    (auto-scroll bottom on count/last text/sending, smooth unless reduced
    motion); user bubble right (primary/on-primary, radius 20/br 6, max-w
    88% sm 72%, shadow elevation-1, time below), bot row (surface-3 avatar 32
    with Sparkles, author `Sky` + time, Markdown body max-w 68ch leading 1.7
    size .93rem, waiting dots when text empty & sending; actions).
  - actions: pending -> Confirm (primary sm) + Cancel (ghost sm), both disabled
    while any busy; busy action Confirm reads `Working…`; settled status text
    Confirmed/Cancelled/Expired/Failed.
  - Composer: shell surface-2 rounded 8 padding 8 shadow elevation-3; textarea
    placeholder `Message Sky…`, maxLength from contract, grows to 160px,
    Enter sends / Shift+Enter newline / IME composing ignored; `/new` command
    runs onNew and clears draft on success; primary send icon button soft 36;
    error row CircleAlert + message (invalid text refocuses textarea); failed
    send restores draft; field refocuses when available again.
- **SettingsScreen Props**: `theme`, `onThemeChange`, `apiKey`, `onApiKeyChange`,
  `defaultModel`, `defaultModelName`, `onBack`.
  States/sections:
  - header back ghost iconSm + `Settings` heading (focused on mount, previous
    focus restored on unmount); Escape returns to chat.
  - Appearance card: title, dynamic description (system -> `Follows your device
    theme.`, light -> `Always uses the light theme.`, dark -> `Always uses the
    dark theme.`), 3-option radio pill (System/Light/Dark with Monitor/Sun/Moon),
    sliding thumb 200ms translateX(selectedIndex*100%), labels selected ink
    else muted hover ink.
  - Model card: text `Sky uses the default DeepSeek model. Model switching is
    coming later.`, locked pill with `defaultModelName || defaultModel` +
    Lock icon; default comes from facade contract.
  - API key card: description, password/text input with eye toggle
    (placeholder `Paste your OpenCode API key`), Save secondary disabled until
    trimmed draft differs, `API key saved on this device.` when saved and
    clean; trimmed value saved.
  - Shortcuts card: Enter / Shift + Enter / `/new` rows with kbd pills.
  - footer text `Messages stay on this machine.`.

### Shared widgets / foundation primitives

- `SkyButton` (`sky_button.dart`): 3 variants × 4 sizes × 2 shapes, all variants
  golden-tested in both themes; keyboard activation + focus ring; disabled 40%.
- `SkyLogo` (asset SVG), `SkyBrandBadge`, `SkyIcon` (embedded lucide SVGs,
  strokeWidth override), `SkyCard` (rounded-16 line border surface-2,
  padding 16/20 at sm), `SkyTextField` (44px rounded-full surface-2 input,
  line->lineStrong focus border, trailing slot, multiline), `SkyMarkdown`,
  `SkyMaterialSurface`.
- Web-only Button `primary/secondary/ghost` -> `SkyButtonVariant`;
  `md/sm/icon/iconSm` -> `SkyButtonSize`; `pill/soft` -> `SkyButtonShape`.

### Icons (lucide-react -> SkyIcon SVG name)

`RotateCw` -> `rotate-cw`, `Settings` -> `settings` (stroke 1.9 in chat
header, 2.2 web maybe), `WifiOff` -> `wifi-off`, `Sparkles` -> `sparkles`,
`CircleAlert` -> `circle-alert`, `Send` -> `send`, `ArrowLeft` ->
`arrow-left`, `Eye` -> `eye`, `EyeOff` -> `eye-off`, `Lock` -> `lock`,
`Monitor` -> `monitor`, `Moon` -> `moon`, `Sun` -> `sun`. SVGs are
embedded from lucide-react 0.468.0 (the web's exact version) in
`lib/shared/ui/lucide_icons.dart`; sizes/strokeWidth passed where web differs.

### Risky surfaces

1. **Markdown GFM**: `flutter_markdown_plus` (pubspec ^1.0.12, resolved 1.1.0;
   markdown ^7.4.0) supports GFM tables, task lists, fenced code, strikethrough.
   It imports `package:flutter/material.dart` and reads its `Theme.of`, so
   `SkyMarkdown` wraps `MarkdownBody` in a local legacy `Theme` and passes
   explicit `MarkdownStyleSheet` built from `SkyColors`. All visible styling
   comes from Sky tokens; no Material look leaks. Approximations: inline code
   uses TextStyle backgroundColor (no 6px radius per-span), pre code padding/
   radius approximated, tables use Flutter Table/FlexColumnWidth rather than
   CSS display:block horizontal overflow, task-list checkbox is default
   flutter_markdown_plus style, links are not auto-opened (no url_launcher
   dependency; screen agent may add). Goldens cover dark/light rich sample.
2. **SSE -> typed stream**: web `sendMessageStream` parses SSE text events;
   Flutter calls `SkyBackend.sendMessage` returning
   `Stream<SkyChatEvent>` (status/delta/reset/done/error). Same
   `ChatService.send` validation, idempotency, storage, ordering as HTTP/SSE.
   No retry/POST fallback in Flutter because the embedded core emits errors as
   stream events; controller listens directly and cancels subscription on
   dispose.
3. **Frame-batched deltas**: `ChatController` accumulates delta text and
   schedules one `SchedulerBinding.scheduleFrameCallback` per frame with
   `scheduleFrame`, canceling via token on reset/done/cleanup/dispose; done
   merges exact `SentExchange`; errors remove optimistic user/reply.
4. **Auto-scroll**: web scrolls to `scrollHeight` smooth unless reduced motion
   on message count/last text/isSending. Screen agent should use a
   `ScrollController` + post-frame scroll, respect
   `MediaQuery.disableAnimations`/platform reduced motion, and not scroll
   before layout.
5. **Shortcuts/focus**: Enter send (no Shift, not composing), Shift+Enter
   newline, `/new` command; disabled composer during loading/offline/sending;
   invalid text refocus; re-enable refocus; Settings Escape back, heading focus
   on mount + restore previous on pop; radio keyboard/semantics; focus ring 2px
   ink offset 2. These live in screen widgets; controller state is ready.
6. **Confirm/cancel action buttons**: `ChatController.confirmAction` /
   `cancelAction` guard single-flight (`busyActionId`), catch `ApiFailure`
   into `sendError`, replace pending action status in its bot message and
   append returned bot message; UI disables both buttons while any action busy
   and shows `Working…` on the busy Confirm. Screen agent must exercise
   confirm, cancel, expired/conflict errors.
7. **Theme pill animation**: 3-column rounded-full switcher with absolute
   thumb width `calc((100%-0.5rem)/3)` (p-1=4px each side) translating by
   `selectedIndex * 100%` over 200ms ease-out; radio inputs sr-only;
   light-specific surfaces. Screen agent must match geometry and keyboard/
   semantics (radio group).
8. **Responsive layout**: only `sm:` (640) breakpoints plus `md:` on a couple
   of button/label flex rows; use `MediaQuery.sizeOf(context).width` /
   `Breakpoints.sm`, not `LayoutBuilder` parent width. Chat max width
   `max-w-3xl` (768), settings `max-w-2xl` (672), header h-64, responsive
   padding px-4/sm:px-6, py-6/sm:py-8 etc. Mobile/sm paddings and max widths
   listed above; desktop Linux safe-area insets are 0 (preserve MediaQuery
   padding where sensible).
9. **Text metrics**: Flutter splits line box differently from CSS; bundled
   JetBrains Mono + explicit fontFamily/height/letterSpacing needed. Rune hit
   ambient DefaultTextStyle fallback; `app.dart` and `test_support.dart`
   install a builder-level DefaultTextStyle with JetBrainsMono/ink, and
   `test/flutter_test_config.dart` loads the real font for goldens.
10. **Theme pre-paint**: web inlines a localStorage pre-paint script to avoid a
    flash; Flutter awaits `SkyBootstrap.open` + `SettingsController.load()`
    asynchronously after `runApp`, so the startup screen renders in the system
    theme before the stored preference applies. Accepted deviation unless
    screen agents/add a sync pre-paint cache (shared_preferences only cache).
11. **Device timezone**: core stores UTC; `ContextSnapshotService` resolves
    `DateTime.now().toLocal()` day/week/month boundaries using the device's
    local zone. The server has `TZ`; embedded Flutter has no TZ override (device
    zone is the explicit rule).
12. **No unreachable HTTP copy**: web `BACKEND_UNREACHABLE` ("Start it with
    npm run server...") is not applicable to embedded core; startup failures
    show the real open error + Retry, and load/send errors surface
    `ApiFailure.message` (field preserved). Screen agent should keep the
    "Sky is offline." heading for loadError state if desired, with the core
    error message as body.

### Viewports to measure

Breakpoints in force: sm 640 (every screen), md 768 (Button/Settings label
flex), plus Tailwind defaults for any future utilities. Measure at least:

`390x844` (<640), `639x1000` and `640x1000` (sm edge), `800x1000`
(640-767), `768x1000` and `1024x1200` (md/lg edges), `1280x1400` (xl
desktop), `1600x1000` (wide desktop). Chat/settings content is capped at
768/672 so wide viewports verify centering/background.

## Step 2 foundation status

- [x] `apps/sky_flutter` scaffolded (`flutter create --platforms=linux`),
      `material_ui` imported app-wide, font TTF copied + bundled, logo SVG asset.
- [x] `SkyColors` ThemeExtension for light/dark with every color + shadow token;
      `test/theme_test.dart` parses `apps/sky_web/src/index.css` and checks
      all 15 colors and 5 shadow lists per scheme; ThemeData brightness/font set.
- [x] Breakpoints constants + viewport context extension.
- [x] Shared primitives + goldens per variant both themes:
      Button (3 variants × 4 sizes × 2 shapes × 2 themes = 48 goldens),
      TextField (4 states × 2 themes = 8), Logo, BrandBadge, Card, Icons grid,
      MaterialSurface, Markdown (2 each).
- [x] Embedded facade `SkyBackend` in `packages/sky_core/lib/src/application/`
      + `SkyBootstrap.open` in `infrastructure` (backup/open/migrate, repos,
      tools, engine, snapshot, run log, close); server routes refactored to the
      facade; core tests cover stream ordering/errors/validation/idempotency/
      actions/contract; server API tests unchanged and green.
- [x] Local adapter `SkyApi`/`SkyBackendApi`, controllers skeleton
      `ChatController` + `SettingsController`, persistence `DeviceSettingsStore`
      (shared_preferences theme, flutter_secure_storage API key), startup open
      flow, close on exit/dispose, contract-driven limits/default model.
- [x] Verification harness: `test/flutter_test_config.dart` loads bundled font,
      goldens under `test/goldens/`, `scripts/web-shot.mjs` copied for web
      oracle screenshots/rects. Embedded mode has no Flutter web build (native
      Linux desktop is the target; no HTTP server in app). `just flutter` runs
      `flutter analyze && flutter test` and is part of `just` gates.
      `marionette_flutter` 0.7.0 is initialized under `kDebugMode` for the live
      app tour.
- [x] Screen agents: `ChatScreen` (+ `composer.dart`, `message_list.dart`,
      `format.dart`) and `SettingsScreen` implemented against the existing
      Props/controllers; parity measured and logged below.
- [x] Final gates: Sky core 224 tests (also TZ), server 39 tests twice
      (including `TZ=America/New_York`), Flutter analyze clean + 167 tests
      (chat/settings/parity/goldens/foundation), web build/lint/contract clean;
      `just` runs all gates including `flutter`.

### Deviations / notes so far

- D1 Markdown package: `flutter_markdown_plus` requires a local legacy
  `material.dart` Theme scope (isolated in `sky_markdown.dart`); visual
  approximations listed under Risky surfaces #1.
- D2 Theme pre-paint flash (Risky #10) accepted for now.
- D3 Embedded startup failure copy is Flutter-specific (`Sky could not
  start.`); no HTTP unreachable string in app.
- D4 Timezone: device local zone for snapshot boundaries (no TZ env).
- D5 App's `sky_flutter` currently has no Flutter web platform folder/target;
  embedded `dart:io`/native SQLite requires native desktop/mobile.
- D6 Non-landmark rendering deviations remaining after 1px landmark parity:
  shared `SkyMarkdown` blockquote/list internal spacing (blockquote ~2px left /
  ~8px lower, bullets slightly more inset); CSS `::selection` inverse text not
  replicated; scrollbar hover alpha static 30%; CSS `text-balance` no Flutter
  equivalent; chat time fixed en-US 12h; composer outline transition immediate.
  Settings matches fractional CSS line boxes via `CssTextBox`; at 390px the
  API-key hint clips with an ellipsis vs web mid-glyph; reduced motion covers
  page/pill but SkyButton's own 120/150ms animations are foundation-controlled;
  Flutter scrollbar thumb/gutter appears only on overflow; h2 glyph raster rows
  sit ~1px lower than web. Landmark boxes (chat header/body/composer, user-time
  padding box, bot 68ch body, settings cards/rows) are all within 1px via
  measurement-driven fixes and `test/parity/web_rects.json`.

- D7 API key copy is native, not the web's: desktop mentions the keyring and
  the OpenCode login fallback; Android says a key is required (no `opencode`
  CLI there). Footer reads `Chats are stored on this device.`
- D8 `/new` asks before deleting (web uses `window.confirm`, Flutter
  `confirmClearChat`). Flutter also handles system Back from Settings and
  scrolls wide Markdown tables sideways.

## Measurement log

Web rects were measured from the live web oracle served through `portless`
against a clean temp DB (system theme, empty API key, 0 messages), then checked
into `apps/sky_flutter/test/parity/web_rects.json`. Both sides use the same
fixture data and compare `data-k` ↔ `ValueKey` landmarks at 1px tolerance.
Required viewports cover both sides of every breakpoint in force
(sm 640, md 768) plus wide desktop: `390x844`, `639x1000`, `640x1000`,
`768x1000`, `800x1000`, `1024x1200`, `1280x1400`, `1600x1000`.

| Screen / state | Viewports | Landmarks | Pass (each viewport) | Misses |
|---|---|---|---|---|
| Chat empty | all 8 above | 16 | 16/16 (100%) | none within 1px |
| Chat loaded (user + bot reply) | all 8 above | 20 | 20/20 (100%) | none within 1px |
| Settings loaded (system, empty key) | all 8 above | 34 | 34/34 (100%) | non-landmark: narrow hint ellipsis at 390, h2 glyph ink ~1px; loading/error states covered by goldens/tests |

Measurements drove real fixes: chat header title/tag block boxes, user-time
right padding box, bot-body 68ch block width (and font-aware ch measurement),
and the Settings loading placeholder/error copy box. All landmark x/y/width/
height deltas are now within 1px at every listed viewport; remaining
differences are non-landmark rendering notes in D6.

### Live app tour

Ran the debug Linux desktop app directly (native embedded core, isolated
`XDG_DATA_HOME=/tmp/opencode/sky-tour-data`) and drove it with
`marionette_flutter` 0.7.0 via the Marionette MCP tools (no browser
automation).
- Baseline: 0 messages, effective theme `system` (contract default), empty API key.
- Opened Settings via `header-settings`, toggled `theme-option-dark` then back
  to `theme-option-system`, returned with `settings-back`.
- Sent a throwaway message through the composer; it and the bot reply appeared in
  the conversation (DB + UI), then sent `/new` through the composer and saw the
  empty state (`0 messages`, `No messages yet.`).
- Re-read the isolated core DB after cleanup: 0 messages, `settings.theme=system`.
  Closed the app and deleted the temporary data directory; no trace left.

## Files ownership for parallel screen agents

- **Chat agent**: `lib/features/chat/chat_screen.dart` (replace placeholder
  body, keep Props), add `composer.dart`/`message_list.dart`/`format.dart` or
  similar under `lib/features/chat/`; may consume `ChatController`,
  `SkyMarkdown`, shared primitives. Do not change core/controllers unless a
  real bug (coordinate with integrator).
- **Settings agent**: `lib/features/settings/settings_screen.dart` (replace
  placeholder body, keep Props), use `SettingsController`-provided
  `theme/apiKey/defaultModel/defaultModelName`, `SkyCard`, `SkyTextField`,
  `SkyButton`, `SkyIcon`. Do not change core/controllers unless needed.
- **Integrator-owned**: `lib/app.dart`, `lib/main.dart`, `lib/theme/*`,
  `lib/shared/*`, `lib/data/*`, `pubspec.yaml`, tests/goldens harness.
