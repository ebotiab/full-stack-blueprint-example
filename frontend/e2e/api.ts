import { expect, test as base, type Page, type Request } from '@playwright/test'

// What every browser test imports: `test` and `expect`, and `mockApi`, which answers the visor's
// /api requests from a table, so a test sets up the API in one call and can check what was sent:
//
//   const api = await mockApi(page, { 'GET /api/things': { json: [{ id: 1 }] } })
//   …
//   expect(api.sent('POST /api/things')).toEqual([{ name: 'New' }])
//
// A key is the method and the URL's path, without the query. An answer is what route.fulfill
// takes ({ status, json }; status 200 by default), or a function of the request that returns one.
// A GET with no answer gets an empty list; any other method a 404 that names it.
//
// Two traps this file avoids, so keep them in mind when you answer a request with page.route:
// - It matches on the URL's path. A glob such as '**/api/**' also catches the visor's own modules,
//   which Vite serves from /src/api/…: the page never loads. This `test` then fails saying so,
//   instead of only timing out.
// - Specs import it with its extension, `./api.ts`: tsconfig.node.json compiles e2e/ as nodenext,
//   and `tsc -b` (make check) rejects './api' even though Playwright accepts it.

export { expect }

/** Playwright's `test`, which also fails when the visor's own modules did not load. */
export const test = base.extend<{ visorLoads: void }>({
  visorLoads: [
    async ({ page }, run) => {
      const failed: string[] = []
      page.on('console', (message) => {
        if (message.type() === 'error' && message.text().includes('module script')) {
          failed.push(message.text())
        }
      })
      await run()
      const cause = 'The visor did not load: a page.route answered its own modules (Vite serves'
      const fix = 'them from /src/…). Match on the URL path, as mockApi does, not on **/api/**.'
      expect(failed, `${cause} ${fix}`).toEqual([])
    },
    { auto: true },
  ],
})

export type Answer = { status?: number; json?: unknown }
export type Answers = Record<string, Answer | ((request: Request) => Answer)>
export type Sent = { key: string; body: unknown; headers: Record<string, string> }

/** The signed-in user that GET /api/auth/me returns unless a test answers it otherwise. */
export const user = { id: 1, email: 'ada@example.com', is_admin: false }

export async function mockApi(page: Page, answers: Answers = {}) {
  const table: Answers = { 'GET /api/auth/me': { json: user }, ...answers }
  const requests: Sent[] = []
  await page.route(
    (url) => url.pathname.startsWith('/api/'),
    (route) => {
      const request = route.request()
      const key = `${request.method()} ${new URL(request.url()).pathname}`
      requests.push({ key, body: bodyOf(request), headers: request.headers() })
      const given = table[key]
      const answer = typeof given === 'function' ? given(request) : (given ?? missing(key))
      const { status = 200, json } = answer
      return route.fulfill(json === undefined ? { status } : { status, json })
    },
  )
  return {
    /** Every request the visor made to /api, in order. */
    requests,
    /** The JSON bodies sent to one key, in order. */
    sent: (key: string) => requests.filter((r) => r.key === key).map((r) => r.body),
  }
}

function missing(key: string): Answer {
  return key.startsWith('GET ')
    ? { json: [] }
    : { status: 404, json: { detail: `No answer for ${key} in this test.` } }
}

function bodyOf(request: Request): unknown {
  try {
    return request.postDataJSON()
  } catch {
    return request.postData()
  }
}
