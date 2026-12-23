# lib/shared/widgets/

Cross-feature widgets that are NOT part of the kit:

- **Domain wrappers** — mappings from core-package domain types to kit
  components (example: a `FlagBadge` that maps a `CardFlag` enum to
  the kit's `AppBadge`). Wrappers live here so `lib/ui/` stays
  domain-free and SDK-portable.
- **Composite widgets** shared by several features (rich content
  renderers, state placeholders, backgrounds…).

Single-feature widgets belong in `lib/features/<name>/widgets/`
instead.
