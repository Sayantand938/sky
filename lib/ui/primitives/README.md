# lib/ui/primitives/

Theme-specific **interaction physics** shared by several components
lives here — extracted just-in-time, when a second component needs
the same behavior.

Rules for primitives:

- **Controlled, not self-triggering**: parents own the trigger
  (hover, press, focus — they differ per widget); the primitive owns
  only the animation and the geometry. This keeps one interaction
  model from being forced onto every widget.
- **One job**: a primitive owns one piece of physics (e.g. "foreground
  translates while the shadow holds its absolute position"). Compose
  primitives instead of growing one do-everything widget.
- **No feature imports** — same purity rule as the rest of `lib/ui/`.

Example (from the glyph project's neo-brutalist theme): a
`BrutalLift` primitive that animates a foreground translation while
cancelling it against the shadow offset, so the hard shadow never
moves on screen. Before the primitive existed, that formula was
hand-rolled — and got wrong — in four places.
