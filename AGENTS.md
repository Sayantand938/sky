# Sky — Project AGENTS.md

Generated with flutter_scaffolder: app shell + pure-Dart core +
lib/ui component kit. The visual theme is chosen per project; the
structure and rules below are not.

## Decision policy

Do not ask clarifying questions. When a decision is needed, choose the
recommended option, proceed, and briefly note any assumptions.

## Quick reference — where does X go?

| What you're adding | Where it lives | Never put it in |
|---|---|---|
| Domain type (Deck, Note, Card…) | `packages/sky_core/lib/src/domain/` | `lib/` (Flutter app) |
| Backend contract method | `packages/sky_core/lib/src/application/contract.dart` | UI layer |
| Backend implementation (Drift, HTTP) | `packages/sky_core/lib/src/infrastructure/` | `domain/` or `application/` |
| Tool JSON schema | `infrastructure/tools/<domain>_tool_schemas.dart` | the executor file |
| Tool executor | `infrastructure/tools/<domain>_tools.dart` (exports its schemas) | `domain/` |
| Prompt prose (fixed instruction text) | `infrastructure/prompt_texts.dart` | logic files |
| Backend test | `packages/sky_core/test/backend/` (fakes in `test/helpers/`) | one giant test file |
| Reusable UI component (Button, Card, Input…) | `lib/ui/components/` | `lib/features/` |
| Shared interaction physics (lift, press) | `lib/ui/primitives/` | `lib/features/` |
| Style constants (radii, shadows, spacing) | `lib/ui/tokens.dart` | Feature screens |
| Theme colors (ColorScheme) | `lib/theme/` | `lib/ui/` (kit stays theme-agnostic) |
| Feature screen | `lib/features/<name>/` | `lib/shared/` |
| Feature-specific widget | `lib/features/<name>/widgets/` | `lib/ui/` (unless reusable) |
| Cross-feature widget (no domain) | `lib/shared/widgets/` | `lib/ui/` (kit is domain-free) |
| Domain wrapper (enum → component) | `lib/shared/widgets/` | `lib/ui/` (kit can't import core) |
| Widget test | `test/` (fakes in `test/helpers/`) | `packages/sky_core/test/` |
| Core unit test | `packages/sky_core/test/` | `test/` (no Flutter there) |
| Headless CLI command / input loop | `lib/cli/` (contract only) + `bin/` (composition root) | `lib/features/` |
| Send-flow orchestration (compaction, reply, split) | `packages/sky_core/lib/src/application/chat_driver.dart` | CLI or UI layers |

## Before writing any code

1. **New UI component?** → Check `lib/ui/components/` first. If it
   belongs there, build it there. If it already exists, use it.
2. **Need a capability a kit component lacks?** → Add the parameter
   to the kit component (rule 6). Never drop the behavior or fall
   back to a raw Material widget.
3. **New backend operation?** → Add it to the contract first
   (`application/contract.dart`), then implement in
   `infrastructure/`. UI never touches infrastructure directly.
4. **New domain type?** → `domain/`, immutable, with `copyWith`.
5. **Run `flutter analyze` before committing.** It must be clean.

## Architecture

```
sky/                        # Flutter app shell
├── lib/
│   ├── main.dart               # Entry point — THE composition root:
│   │                           #   the only app file importing infrastructure
│   ├── app.dart                # Root widget — UI state only (theme preset);
│   │                           #   no session/settings mirrors — the ChatDriver
│   │                           #   and the engine are the sources of truth
│   ├── theme/                  # ColorScheme + component theme defaults
│   ├── ui/                     # THE component kit: tokens, primitives,
│   │                           #   components — self-contained, SDK candidate
│   │   ├── tokens.dart         #   AppTokens: radii, shadows, spacing
│   │   ├── primitives/         #   Shared interaction physics (BrutalLift…)
│   │   ├── components/         #   AppButton, AppCard, AppInput, …
│   │   └── README.md           #   The method — read before extending
│   ├── shared/widgets/         # Cross-feature widgets + domain wrappers
│   ├── cli/                    # Headless CLI frontend (contract only)
│   └── features/               # Self-contained features, own widgets/ subdir
├── bin/                        # CLI composition root (sky.dart)
├── test/                       # Widget + CLI tests; fakes in test/helpers/
└── packages/
    └── sky_core/          # Pure-Dart core — no Flutter imports
        ├── lib/
        │   ├── sky_core.dart        # Barrel: domain + application only —
        │   │                         #   the ONLY import UI layers may use
        │   ├── sky_core_infra.dart  # Barrel: adds infrastructure —
        │   │                         #   composition root only
        │   └── src/
        │       ├── domain/            # Immutable domain types (one file per
        │       │                      #   concept; stores re-export them)
        │       ├── application/       # Contracts: contract.dart (chat),
        │       │                      #   engine.dart (SkyEngine — the full
        │       │                      #   frontend surface), chat_driver.dart
        │       │                      #   (canonical send-flow), sky_persona.dart
        │       └── infrastructure/    # Drift/HTTP/file — dart:io allowed here;
        │                              #   mistral_sky_engine.dart owns all stores
        │                              #   backend split: chat_transport.dart,
        │                              #   system_prompt.dart, prompt_texts.dart,
        │                              #   confirmation_gate.dart, tools/ (per-domain
        │                              #   schemas + executors), journal_migration.dart
        └── test/
            ├── backend/        # Backend tool tests, one file per domain
            ├── helpers/        # Shared fakes (backend_harness.dart, …)
            └── *_test.dart     # Pure-Dart unit tests (plain dart test)
```

## Hard rules

1. **The core stays pure Dart.** No `flutter` imports, no `dart:ui`,
   no `dart:io` in `domain/` or `application/`. Only
   `infrastructure/` may import SDKs. The `sky_core.dart` barrel
   exports domain + application only.

2. **All backend access goes through the engine contract**
   (`application/engine.dart` — `SkyEngine`, which extends the chat
   contract `application/contract.dart`). UI layers import ONLY the
   pure `sky_core.dart` barrel — never `sky_core_infra.dart`, never
   infrastructure. The one exception is the composition roots
   (`lib/main.dart` for the GUI, `bin/sky.dart` for the headless
   CLI), which build `MistralSkyEngine` and hand it to the frontend. The engine owns all stores, the backend, persistence
   and seeding, so any frontend (Flutter, CLI, tests) gets identical
   behavior through the contract. Tests inject fakes from
   `test/helpers/`.

3. **Errors surface as failure types** across the backend boundary,
   never as raw exceptions.

4. **Domain types are immutable.** Use `copyWith` for updates.

5. **UI kit first (`lib/ui/`).** Whatever visual theme this project
   chooses, it is implemented as kit code, not per-screen styling:
   - Feature screens compose `lib/ui` components for styled
     interactive surfaces; never raw
     `FilledButton`/`ElevatedButton`/`OutlinedButton`/`Card`/`Chip`/
     `TextField` for new ones. Structural Material (`Scaffold`,
     `AppBar`, `ListView`, `SnackBar`, `AlertDialog`, `Navigator`)
     stays allowed.
   - Style constants come from `lib/ui/tokens.dart` (`AppTokens`) —
     no hardcoded `BorderRadius`, `BoxShadow`, `EdgeInsets` magic
     numbers or `Color(0x…)` in feature screens. Colors come from the
     ambient `ColorScheme`.
   - `lib/ui/` stays self-contained: no imports from `lib/features/`,
     `lib/theme/` or the core package. It is the SDK extraction
     candidate for reuse in future apps.
   - Domain wrappers (enum → component mappings) live outside the
     kit, in `lib/shared/widgets/`, and compose it.
   - The chosen visual language binds by default, but an explicit
     user request to break it (e.g. color accents in a monochrome
     app) overrides it — implement what the user asks and record
     the exception in this file.
   - New patterns are extracted into `lib/ui/components/` (or
     `lib/ui/primitives/` for shared physics) just-in-time, before
     being used on a screen.

6. **Extend the SDK, never work around it.** When a kit component
   lacks a capability a feature needs (`autofocus`, `onSubmitted`,
   `prefixIcon`, `iconSize`, etc.), add the parameter to the kit
   component in `lib/ui/components/` — never drop the behavior,
   never fall back to a raw Material widget, never build a one-off
   custom wrapper in a feature directory. The kit is the SDK
   extraction candidate; every capability a feature needs belongs
   in the kit so the extracted SDK stays complete. If a pattern
   repeats across two or more features, extract it into the kit
   before using it a third time.

7. **No ink splash by default.** If the chosen theme has no ripple
   language (e.g. strict monochrome, neo-brutalist), enforce it at
   three levels — all required:
   - **Root:** `ThemeData(splashFactory: NoSplash.splashFactory)` —
     catches `PopupMenuItem`, `ListTile`, `DropdownMenuItem`, FABs,
     and any Material widget with an internal `InkWell` that reads
     the root theme rather than component themes.
   - **Widget-level:** every `styleFrom()` call must pass
     `splashFactory: NoSplash.splashFactory` explicitly — widget-level
     styles merge with (and can silently override) theme styles.
   - **Separate themes:** any additional `ThemeData` creation (e.g.
     an adapter scope for third-party packages built against a
     different material library) must also set `splashFactory` —
     a separate theme does NOT inherit from the root.
   If the theme DOES want ripples, this rule still applies in
   reverse: set the splash factory deliberately at all three levels
   rather than letting defaults leak through.

## Choosing a theme

Pick the visual theme case by case, then encode it in three layers:

| Layer | File | What goes there |
|---|---|---|
| Colors | `lib/theme/` | `ColorScheme` roles, component theme defaults |
| Geometry | `lib/ui/tokens.dart` | `AppTokens`: radii, shadow offsets, lift distances, border widths |
| Pixels | `lib/ui/components/` | Component build methods composing Material primitives + tokens |

Material owns behavior (`TextField`, `InkWell`, `FilledButton`,
`Semantics`); the kit owns pixels. Never rebuild editing or gesture
machinery from low-level primitives. See `lib/ui/README.md` for the
full method and a reference example.

## Commands

```sh
# Run the app
flutter run

# Analyze — must be clean before committing
flutter analyze

# Test — app widget tests
flutter test

# Test — core package unit tests
cd packages/sky_core && dart test

# Regenerate code after editing generated-code sources (e.g. Drift)
cd packages/sky_core && dart run build_runner build
```

## Conventions

- **Always leave code properly refactored.** No leftover TODOs, dead
  code, or temporary hacks. If you touch a file, leave it cleaner
  than you found it.
- **Keep files small — aim for under ~400 lines.** When a file grows
  past that, split it along its natural seams (one concern per file:
  schemas vs executors, prose vs logic, per-domain tests) rather
  than letting it grow. Cohesive orchestration files slightly over
  300 lines are acceptable; 500+ is not. Small files are what make
  AI edits surgical.
- Features are self-contained under `lib/features/<name>/` with their
  own `widgets/` subdir. Shared widgets go in `lib/shared/widgets/`;
  kit components in `lib/ui/components/`.
- `flutter analyze` must be clean before committing.
- Tests: widget tests in `test/` inject fakes from `test/helpers/`;
  core logic tests live in `packages/sky_core/test/` and run
  with plain `dart test` (no Flutter).
