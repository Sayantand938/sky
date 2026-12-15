#!/usr/bin/env node
// Tripwire for backend rules copied into src/. A clean run is not a proof.
// Escape a legitimate hit with `// contract-ok: <reason>` on or above the line.
import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'

const RULES = [
  [/maxLength=\{\s*\d/, 'length caps are backend validation'],
  [/\b(min|max|step)=\{\s*\d/, 'bounds come from the API'],
  [/textMaxLength\s*[:=]\s*\d/, 'text limit lives in domain/validate_message.dart'],
  [/idMaxLength\s*[:=]\s*\d/, 'id limit lives in domain/validate_message.dart'],
  [/['"`]deepseek-v4\.1-flash['"`]/, 'the default model is exposed by GET /api/contract'],
]
const ESCAPE = /\/\/\s*contract-ok:\s*\S/
const root = join(import.meta.dirname, '..', 'src')
let hits = 0
for (const entry of readdirSync(root, { recursive: true, withFileTypes: true })) {
  if (!entry.isFile() || !/\.tsx?$/.test(entry.name)) continue
  const file = join(entry.parentPath, entry.name)
  const lines = readFileSync(file, 'utf8').split('\n')
  lines.forEach((line, i) => {
    for (const [pattern, reason] of RULES) {
      if (!pattern.test(line)) continue
      if (ESCAPE.test(line) || ESCAPE.test(lines[i - 1] ?? '')) continue
      console.log(`${file}:${i + 1}: ${reason}`)
      hits++
    }
  })
}
process.exit(hits ? 1 : 0)
