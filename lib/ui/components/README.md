# lib/ui/components/

Kit components. Feature screens compose these instead of raw
Material leaf widgets (`FilledButton`, `Card`, `Chip`, `TextField`…).

- **Just-in-time**: `app_button.dart` is the one generated example —
  it exists to show the pattern, restyle or delete it freely. Extract
  the next component here when a screen first needs the pattern.
- **Material owns behavior**: taps, text editing, semantics,
  accessibility stay on Material widgets. The component owns pixels
  and physics only.
- **Tokens own geometry**: no hardcoded radii, paddings, colors or
  durations inside components — read them from `AppTokens` (and
  colors from the ambient `ColorScheme`).
- **No feature imports**: the kit stays self-contained (SDK
  extraction candidate).
