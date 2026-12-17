# Every command an agent or a human needs. `just --list` shows them.
set shell := ["bash", "-euo", "pipefail", "-c"]

core := "packages/sky_core"
server := "packages/sky_server"
web := "apps/sky_web"
flutter := "apps/sky_flutter"

# Run every gate (the "done" check for any change).
default: gates

# Regenerate contract types and design tokens from their single sources.
gen:
    cd {{core}} && dart run tool/export_contract.dart
    node tool/gen-tokens.mjs
    cd {{web}} && node scripts/gen-contract.mjs

# Rebuild Drift code after a schema change.
drift:
    cd {{core}} && dart run build_runner build -d

gates: check-gen core server web flutter

# Fail when a generated file is older than its source.
check-gen:
    cd {{core}} && dart run tool/export_contract.dart --check
    node tool/gen-tokens.mjs --check
    cd {{web}} && node scripts/gen-contract.mjs --check

core:
    cd {{core}} && dart analyze --fatal-infos && dart test

server:
    cd {{server}} && dart analyze --fatal-infos && dart test
    cd {{server}} && TZ=America/New_York dart test

web:
    cd {{web}} && npm run build && npm run lint && npm run check:contract

flutter:
    cd {{flutter}} && flutter analyze && TZ=Asia/Kolkata flutter test

# Backend + frontend (portless when installed).
dev:
    ./start.sh
