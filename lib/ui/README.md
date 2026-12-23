# The `lib/ui/` kit — how this project does custom themes

**No visual theme is forced by the scaffolder.** Each project chooses
its theme case by case. What is fixed is the *method* — whenever you
choose a theme (minimal flat, neo-brutalist, glassmorphic, retro,
anything), you implement it **this** way:

1. **Colors** → `lib/theme/app_theme.dart` (the `ColorScheme` roles).
2. **Geometry** → `lib/ui/tokens.dart` (`AppTokens`): radii, spacing,
   shadows, durations, border widths. One source of truth; screens
   never hardcode magic numbers.
3. **Pixels** → `lib/ui/components/`: kit components built on
   **Material behavior primitives** — `TextField` keeps editing/IME/
   selection, `InkWell`/`FilledButton` keep taps and semantics,
   `Semantics` keeps accessibility. The kit owns pixels, Material
   owns behavior. Never rebuild editing or gesture machinery from
   low-level primitives (`EditableText`, raw `GestureDetector`) —
   that is how projects lose IME support and screen-reader support.
4. **Shared physics** → `lib/ui/primitives/`: when several components
   need the same interaction physics (hover lifts, press states,
   focus rings), extract one controlled primitive (parents own the
   trigger, the primitive owns the animation/geometry) instead of
   hand-rolling it per widget.
5. **Enforcement** → `AGENTS.md` rule 5 locks every agent (and you)
   into the kit: feature screens never use raw Material leaf widgets
   or hardcoded style constants, and `lib/ui/` stays self-contained
   so it can be extracted as an SDK for the next app.

## Reference example

The author's **glyph** project — a monochrome flashcard app built with
this exact structure — proves the method on a heavily custom theme: neo-brutalism with hard offset
shadows and lift-on-hover physics — none of which Material offers —
implemented as `hardShadow` token helpers + a controlled `BrutalLift`
primitive + `AppButton`/`AppCard`/`AppInput` components, with Material
still owning every tap, text edit and semantics node. Steal its
patterns when your chosen theme needs custom physics.

## Rules of this folder

- Imports stay self-contained: `material_ui` + relative paths only.
  No `lib/features/`, no `lib/theme/`, no core-package imports —
  this folder is the SDK extraction candidate.
- Domain wrappers (enum → component mappings) live **outside** the
  kit, in `lib/shared/widgets/`, and compose kit components.
- Components are extracted **just-in-time**: when a screen needs a
  new pattern, build it here first, then use it on the screen.
