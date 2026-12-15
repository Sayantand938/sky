import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

// Vite proxies /api to the loopback backend. start.sh exports SKY_PROXY_PORT
// from its PORT so both halves agree even when 8080 is taken by another app.
const backendPort = process.env.SKY_PROXY_PORT ?? '8080'

export default defineConfig({
  plugins: [react(), tailwindcss()],
  server: { proxy: { '/api': `http://127.0.0.1:${backendPort}` } },
})
