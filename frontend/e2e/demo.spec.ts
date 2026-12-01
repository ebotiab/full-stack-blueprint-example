import { expect, mockApi, test, user } from './demo.ts'

// What the public demo adds to the sign-in gate: the visitor account, the notes about the free
// API, and the way back when it failed to wake up. The form itself is e2e/sign-in.spec.ts.
const signedOut = { 'GET /api/auth/me': { status: 401, json: { detail: 'Not signed in.' } } }

test('visitor enters with the public account and sees the demo limitations', async ({ page }) => {
  const api = await mockApi(page, {
    ...signedOut,
    'POST /api/auth/login': { json: { ...user, email: 'visitor@example.com' } },
    'GET /api/messages': {
      json: [{ id: 1, text: 'Hello', created_at: '2026-11-18T10:05:00Z' }],
    },
  })
  await page.goto('/#observability')
  await expect(page.getByRole('heading', { name: 'How the chat works' })).toBeVisible()
  await expect(
    page.getByRole('link', { name: 'Explore the example trace in Logfire' }),
  ).toHaveAttribute(
    'href',
    /^https:\/\/logfire-us\.pydantic\.dev\/public-trace\/[a-f0-9-]+\?spanId=[a-f0-9]+$/,
  )
  await expect(page.getByRole('link', { name: 'timing summary' })).toHaveAttribute(
    'href',
    '/chat-trace.html',
  )
  await expect(page.getByText(/free API may take about a minute/)).toBeVisible()
  await page.getByRole('button', { name: 'Try the demo' }).click()
  await expect(page.getByRole('list', { name: 'Messages' })).toBeVisible()
  expect(api.sent('POST /api/auth/login')).toEqual([
    { email: 'visitor@example.com', password: 'Explore-the-blueprint!' },
  ])
  await expect(page.getByText(/Other visitor actions remain read-only/)).toBeVisible()
  await expect(page.getByRole('status')).toContainText('Chat is not activated.')
})

test('retries the connection after the API failed to wake up', async ({ page }) => {
  let unavailable = true
  await mockApi(page, {
    'GET /api/auth/me': () => ({
      status: unavailable ? 503 : 401,
      json: { detail: 'Try again.' },
    }),
  })
  await page.goto('/')
  await expect(page.getByRole('button', { name: 'Retry connection' })).toBeVisible()
  unavailable = false
  await page.getByRole('button', { name: 'Retry connection' }).click()
  await expect(page.getByRole('button', { name: 'Try the demo' })).toBeVisible()
})
