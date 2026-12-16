#!/usr/bin/env node
// Screenshot a page at an exact viewport and print element rects.
//
//   node web-shot.mjs <url> <width> <height> <out.png> [options]
//     --wait <ms>        settle time after load and after --run (default 1000)
//     --run <js>         run in the page first, e.g. to click through to a screen
//     --rects <selector> print x, y, width, height and text of each match
//     --insecure         disable web security (legacy frontend-only Flutter web against a CORS-less API)
//
// Needs Node 22+ and Chromium or Chrome (set CHROME to its path if not found).
import { spawn } from 'node:child_process'
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { parseArgs } from 'node:util'

const { values: opt, positionals } = parseArgs({
  allowPositionals: true,
  options: {
    wait: { type: 'string', default: '1000' },
    run: { type: 'string' },
    rects: { type: 'string' },
    insecure: { type: 'boolean', default: false },
  },
})
const [url, width, height, out] = positionals
if (!out) {
  console.error('usage: web-shot.mjs <url> <width> <height> <out.png> [--wait ms] [--run js] [--rects selector] [--insecure]')
  process.exit(2)
}

const profile = mkdtempSync(join(tmpdir(), 'web-shot-'))
const browser = spawn(
  process.env.CHROME ?? 'chromium',
  [
    '--headless=new',
    '--remote-debugging-port=0',
    `--user-data-dir=${profile}`,
    ...(opt.insecure ? ['--disable-web-security'] : []),
    'about:blank',
  ],
  { stdio: ['ignore', 'ignore', 'pipe'] },
)
const exited = new Promise((resolve) => browser.once('exit', resolve))
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms))

try {
  const endpoint = await new Promise((resolve, reject) => {
    let log = ''
    browser.once('error', reject)
    browser.once('exit', () => reject(new Error(`browser exited early\n${log}`)))
    browser.stderr.on('data', (chunk) => {
      log += chunk
      const match = log.match(/ws:\/\/\S+/)
      if (match) resolve(match[0])
    })
  })
  const targets = await (await fetch(`http://127.0.0.1:${new URL(endpoint).port}/json`)).json()
  const socket = new WebSocket(targets.find((t) => t.type === 'page').webSocketDebuggerUrl)
  await new Promise((resolve) => (socket.onopen = resolve))

  let nextId = 0
  const pending = new Map()
  let onLoad
  const loaded = new Promise((resolve) => (onLoad = resolve))
  socket.onmessage = ({ data }) => {
    const message = JSON.parse(data)
    if (message.method === 'Page.loadEventFired') onLoad()
    const call = pending.get(message.id)
    if (!call) return
    pending.delete(message.id)
    if (message.error) call.reject(new Error(message.error.message))
    else call.resolve(message.result)
  }
  const send = (method, params = {}) =>
    new Promise((resolve, reject) => {
      pending.set(++nextId, { resolve, reject })
      socket.send(JSON.stringify({ id: nextId, method, params }))
    })
  const evaluate = async (expression) => {
    const { result, exceptionDetails } = await send('Runtime.evaluate', {
      expression,
      awaitPromise: true,
      returnByValue: true,
    })
    if (exceptionDetails) {
      throw new Error(exceptionDetails.exception?.description ?? exceptionDetails.text)
    }
    return result.value
  }

  await send('Page.enable')
  await send('Emulation.setDeviceMetricsOverride', {
    width: Number(width),
    height: Number(height),
    deviceScaleFactor: 1,
    mobile: false,
  })
  const { errorText } = await send('Page.navigate', { url })
  if (errorText) throw new Error(`${url}: ${errorText}`)
  await loaded
  await sleep(Number(opt.wait))
  if (opt.run) {
    await evaluate(opt.run)
    await sleep(Number(opt.wait))
  }
  if (opt.rects) {
    const rects = await evaluate(`[...document.querySelectorAll(${JSON.stringify(opt.rects)})].map((el) => {
      const r = el.getBoundingClientRect()
      return [r.x, r.y, r.width, r.height].map((n) => n.toFixed(1)).join('  ') +
        '  ' + el.tagName.toLowerCase() + '  ' + (el.textContent ?? '').trim().slice(0, 40)
    })`)
    console.log('x  y  width  height  tag  text')
    console.log(rects.join('\n'))
  }
  const { data } = await send('Page.captureScreenshot', { format: 'png' })
  writeFileSync(out, Buffer.from(data, 'base64'))
  socket.close()
} finally {
  browser.kill()
  await exited
  rmSync(profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 100 })
}
