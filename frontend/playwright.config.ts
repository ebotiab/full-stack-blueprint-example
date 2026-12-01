import { once } from 'node:events'
import { createServer, type AddressInfo } from 'node:net'

import { defineConfig, devices } from '@playwright/test'

import { LOCALE } from './src/text.ts'

// End-to-end tests of the visor. They start Vite and answer /api themselves (mockApi in
// e2e/api.ts), so they need neither the API nor the database.

// A port nothing listens on: the system gives one to a server on port 0, closed right away.
async function freePort(): Promise<number> {
  const server = createServer().listen(0, '127.0.0.1')
  await once(server, 'listening')
  const { port } = server.address() as AddressInfo
  server.close()
  await once(server, 'close')
  return port
}

// Vite runs on a free port, so several projects or worktrees can run their checks at once.
// E2E_PORT chooses the port instead. Each worker loads this file again with the environment of
// the main process, so writing the port there keeps them all on the same server.
process.env.E2E_PORT ??= String(await freePort())
const port = Number(process.env.E2E_PORT)
const baseURL = `http://127.0.0.1:${port}`

export default defineConfig({
  testDir: './e2e',
  timeout: 30_000,
  fullyParallel: true,
  // Locally two workers: several projects or agents often test on the same machine at once.
  workers: process.env.CI ? undefined : Number(process.env.E2E_WORKERS ?? 2),
  retries: process.env.CI ? 1 : 0,
  reporter: process.env.CI ? [['github'], ['list']] : 'list',
  use: {
    baseURL,
    // The visor's language (src/text.ts) and one time zone on every machine, so that dates and
    // numbers render alike.
    locale: LOCALE,
    timezoneId: 'UTC',
    trace: 'retain-on-failure',
    screenshot: 'only-on-failure',
    // Where Playwright cannot download its own browser (a cloud coding session), E2E_CHROME_PATH
    // names a Chrome that is already installed (scripts/cloud-setup.sh sets it).
    launchOptions: process.env.E2E_CHROME_PATH
      ? { executablePath: process.env.E2E_CHROME_PATH }
      : {},
  },
  webServer: {
    env: { VITE_PUBLIC_DEMO: 'true' },
    command: `npm run dev -- --port ${port} --strictPort --host 127.0.0.1`,
    url: baseURL,
    reuseExistingServer: false,
    timeout: 60_000,
  },
  projects: [
    { name: 'desktop', use: { ...devices['Desktop Chrome'] } },
    { name: 'mobile', use: { ...devices['Pixel 7'] } },
  ],
})
