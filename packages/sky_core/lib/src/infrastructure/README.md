# infrastructure/

Implementations of the application contract: Drift/SQLite, HTTP, file
system — the ONLY place allowed to import dart:io or third-party SDKs
(AGENTS.md rule 1).

- Export openers/implementations through the `sky_core_infra.dart`
  barrel, never through the pure `sky_core.dart` barrel.
- Row mappers and database definitions live here as well.
- After editing any generated-code source (e.g. a Drift database
  file), regenerate with `dart run build_runner build`.
