# test/helpers/

Fakes live here. Every widget test injects a fake implementing the
core package's backend contract (`packages/sky_core/lib/src/
application/contract.dart`) — tests never touch real infrastructure
(Drift, HTTP, file system).

Conventions:

- One fake per contract, in this directory.
- Fakes are in-memory and synchronous where the contract allows;
  keep behavior identical to the real implementation (error cases
  included).
- Seed helpers (`seedBackend(...)` style) build common fixtures so
  each test states only what makes it unique.
