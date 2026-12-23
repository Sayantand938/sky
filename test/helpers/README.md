# test/helpers/

Fakes live here. Every widget test injects a fake implementing the
core package's contracts — `FakeSkyEngine` (the full
`application/engine.dart` surface, wrapping `FakeSkyBackend` for
chat) — tests never touch real infrastructure (Drift, HTTP, file
system).

Conventions:

- One fake per contract, in this directory.
- Fakes are in-memory and synchronous where the contract allows;
  keep behavior identical to the real implementation (error cases
  included).
- Seed helpers (`seedBackend(...)` style) build common fixtures so
  each test states only what makes it unique.
- `test_app.dart` — `skyTestApp(engine, ...)`: the standard app
  wiring for widget tests (fake engine + a `ChatDriver` over it,
  the same composition `main.dart` uses).
