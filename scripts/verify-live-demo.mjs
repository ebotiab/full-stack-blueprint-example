// A fresh browser against the real deployment. No mocked requests or Vercel bypass token.
// Run from the repository root after the providers report the intended deployments live:
//   node scripts/verify-live-demo.mjs
//   node scripts/verify-live-demo.mjs --public-trace  (signed-out observability only)
//   EXPECTED_API_COMMIT=<sha> node scripts/verify-live-demo.mjs --deployment  (one chat turn)
import assert from 'node:assert/strict'
import { randomBytes } from 'node:crypto'
import { readFile } from 'node:fs/promises'
import { createRequire } from 'node:module'

const require = createRequire(new URL('../frontend/package.json', import.meta.url))
const { chromium } = require('@playwright/test')
const deployment = process.argv.includes('--deployment')
if (deployment) assert.match(process.env.EXPECTED_API_COMMIT ?? '', /^[a-f0-9]{40}$/)
let stage = 'opening the demo'
const readme = await readFile(new URL('../README.md', import.meta.url), 'utf8')
const demoUrl = readme.match(/\[Open the live demo\]\((https:\/\/[^)]+)\)/)?.[1]
const docsUrl = readme.match(/\[Public API documentation\]\((https:\/\/[^)]+)\)/)?.[1]
assert.ok(demoUrl && docsUrl, 'README must provide the public demo and API documentation links')

const traceUrl = readme.match(/\[Explore the example trace in Logfire\]\((https:\/\/logfire-us\.pydantic\.dev\/public-trace\/[^)]+)\)/)?.[1]
assert.ok(traceUrl, 'README must link to the official public trace')

const browser = await chromium.launch({
  proxy: process.env.HTTPS_PROXY ? { server: process.env.HTTPS_PROXY } : undefined,
})
const context = await browser.newContext()
const page = await context.newPage()
const pageErrors = []
const serverErrors = []
page.on('pageerror', (error) => pageErrors.push(error.message))
page.on('response', (response) => {
  if (response.status() >= 500) serverErrors.push(`${response.status()} ${response.url()}`)
})

async function sendChat(chatPage, message) {
  await chatPage.getByLabel('Your message').fill(message)
  const [response] = await Promise.all([
    chatPage.waitForResponse(
      (response) => response.url().endsWith('/api/demo-chat') && response.request().method() === 'POST',
      { timeout: 60_000 },
    ),
    chatPage.getByRole('button', { name: 'Send', exact: true }).click(),
  ])
  assert.equal(response.status(), 200)
  const turn = await response.json()
  assert.ok(turn.answer.length > 0)
  assert.match(turn.execution.trace_id, /^[a-f0-9]{32}$/)
  assert.ok(turn.execution.input_tokens > 0 && turn.execution.output_tokens > 0)
  return turn
}

async function verifyPublicTrace() {
  const guide = await context.newPage()
  await guide.goto(new URL('/#observability', demoUrl).href)
  const link = guide.getByRole('link', { name: 'Explore the example trace in Logfire', exact: true })
  assert.equal(await link.getAttribute('href'), traceUrl)

  const summary = await context.newPage()
  const summaryUrl = await guide.getByRole('link', { name: 'timing summary' }).getAttribute('href')
  await summary.goto(new URL(summaryUrl, demoUrl).href)
  await summary.getByRole('heading', { name: 'Inside a real chat turn' }).waitFor()
  assert.equal(await summary.getByRole('link', { name: 'Explore the example trace in Logfire' }).getAttribute('href'), traceUrl)
  assert.equal(await summary.locator('tbody tr').count(), 8)
  assert.equal(await summary.locator('script').count(), 0)
  await summary.close()

  await link.click()
  await guide.waitForURL(traceUrl)
  await guide.getByRole('heading', { name: /public trace \(read-only\)/i }).waitFor()
  await guide.getByText('Pydantic AI agent', { exact: true }).waitFor()
  await guide.getByText('read_demo_messages', { exact: true }).waitFor()
  assert.equal(await guide.getByRole('button', { name: 'chat openai/gpt-oss-20b', exact: true }).count(), 2)
  assert.equal(await guide.getByText('POST Gateway US', { exact: true }).count(), 2)
  // The public URL preselects the API span. Wait for its details before selecting another row.
  await guide.getByText('demo.source_trace_id', { exact: false }).first().waitFor()
  await guide.getByRole('button', { name: 'Close details panel' }).click()
  await guide.getByText('SELECT demo messages', { exact: true }).click()
  await guide.getByRole('button', { name: 'span_name SELECT demo messages' }).waitFor()
  await guide.close()
}

async function verifyVisitorJourney() {
  if (deployment) {
    // Test the production URL from the checked-out README independently of GitHub's UI.
    await page.goto(demoUrl, { timeout: 120_000 })
  } else {
    await page.goto('https://github.com/ebotiab/full-stack-blueprint-example', { timeout: 120_000 })
    const link = page.getByRole('link', { name: 'Open the live demo', exact: true })
    assert.equal(await link.getAttribute('href'), demoUrl)
    await link.click()
  }
  await page.waitForURL(`${demoUrl}/`, { timeout: 120_000 })
  const button = page.getByRole('button', { name: 'Try the demo', exact: true })
  await button.waitFor({ timeout: 120_000 })
  assert.equal((await context.cookies()).some((cookie) => cookie.name === '__Host-session'), false)

  await page.getByRole('heading', { name: 'How the chat works' }).waitFor()

  stage = 'visitor sign-in and message list'
  const [login] = await Promise.all([
    page.waitForResponse((response) => response.url().endsWith('/api/auth/login')),
    button.click(),
  ])
  assert.equal(login.status(), 200)
  assert.equal((await login.json()).is_admin, false)
  const list = page.getByRole('list', { name: 'Messages' })
  await list.waitFor()
  const originalMessages = await list.innerText()
  assert.ok(originalMessages.includes('Hello from PostgreSQL'))
  const session = (await context.cookies()).find((cookie) => cookie.name === '__Host-session')
  assert.ok(session?.httpOnly && session.secure && session.sameSite === 'Lax')

  stage = 'API health and commit'
  const health = await context.request.get(`${demoUrl}/api/healthz`)
  assert.equal(health.status(), 200)
  const serving = await health.json()
  assert.match(serving.commit, /^[a-f0-9]{40}$/)
  if (process.env.EXPECTED_API_COMMIT) assert.equal(serving.commit, process.env.EXPECTED_API_COMMIT)
  stage = 'session persistence and stored messages'
  const messages = await context.request.get(`${demoUrl}/api/messages`)
  assert.equal(messages.status(), 200)
  assert.equal(messages.headers()['cache-control'], 'no-store')
  const data = await messages.json()
  assert.ok(data.length >= 4)
  await page.reload()
  await list.waitFor()
  assert.equal(await list.innerText(), originalMessages, 'Data and the session survive a reload')
  assert.deepEqual(await (await context.request.get(`${demoUrl}/api/messages`)).json(), data)

  let chatExecution = null
  let sessionLimitChecked = false
  if (deployment) {
    stage = 'chat availability and quota'
    const status = await context.request.get(`${demoUrl}/api/demo-chat`)
    assert.equal(status.status(), 200)
    assert.equal((await status.json()).available, true, 'Chat unavailable or out of quota')
    stage = 'one chat turn and PostgreSQL tool use'
    const turn = await sendChat(page, 'Read the stored messages and summarize them.')
    assert.equal(turn.execution.commit, serving.commit)
    assert.equal(turn.execution.tool_used, true)
    assert.ok(turn.execution.rows_read > 0 && turn.execution.rows_read <= 4)
    stage = 'chat response details'
    const conversation = page.getByRole('list', { name: 'Conversation' })
    await conversation.getByText('Inside this response').click()
    await conversation.getByText(/PostgreSQL tool/).waitFor()
    chatExecution = { rowsRead: turn.execution.rows_read, modelRequests: turn.execution.model_requests }
  } else if (process.env.VERIFY_CHAT === '1') {
    // Three admitted requests: a tool turn, a follow-up, and the same follow-up in a fresh session.
    const marker = `DEMO-${randomBytes(4).toString('hex')}`
    const recall = 'What was the fictional label in my previous message? If there was none, say NONE.'
    const answer = await sendChat(page, `My fictional label is ${marker}. Read the stored messages and summarize them. End the reply with my exact fictional label.`)
    assert.equal(answer.execution.tool_used, true)
    assert.ok(answer.execution.rows_read > 0 && answer.execution.rows_read <= 4)
    assert.equal(answer.execution.model_requests, 2)
    assert.equal(answer.execution.commit, serving.commit)
    const follow = await sendChat(page, recall)
    assert.ok(follow.answer.toUpperCase().includes(marker.toUpperCase()), 'Follow-up recalled the synthetic label')
    assert.notEqual(follow.execution.trace_id, answer.execution.trace_id)
    assert.equal(follow.remaining, 3)
    await page.getByText('Inside this response').first().click()
    await page.getByText(/PostgreSQL tool/).first().waitFor()
    // Control errors before model admission; these tests use no additional inference.
    assert.equal((await context.request.post(`${demoUrl}/api/demo-chat`, { data: { message: 'csrf' } })).status(), 403)
    assert.equal((await context.request.post(`${demoUrl}/api/demo-chat`, { headers: { 'Sec-Fetch-Site': 'same-origin' }, data: { message: 'x'.repeat(601) } })).status(), 422)
    assert.equal((await context.request.post(`${demoUrl}/api/demo-chat`, { headers: { 'Sec-Fetch-Site': 'same-origin' }, data: { message: 'id probe', session_id: 'other-session' } })).status(), 422)

    const other = await browser.newContext()
    const otherPage = await other.newPage()
    await otherPage.goto(demoUrl)
    await otherPage.getByRole('button', { name: 'Try the demo', exact: true }).click()
    await otherPage.getByRole('heading', { name: 'A small Pydantic AI chat' }).waitFor()
    assert.equal(await otherPage.getByRole('list', { name: 'Conversation' }).getByRole('listitem').count(), 0)
    assert.equal((await (await other.request.get(`${demoUrl}/api/demo-chat`)).json()).remaining, 5)
    const isolated = await sendChat(otherPage, recall)
    assert.ok(!isolated.answer.toUpperCase().includes(marker.toUpperCase()), 'Other session cannot recall the label')
    assert.equal(isolated.remaining, 4)
    assert.equal((await (await context.request.get(`${demoUrl}/api/demo-chat`)).json()).remaining, 3)
    chatExecution = { toolTurn: answer.execution, followUp: follow.execution, otherSession: isolated.execution }
    await otherPage.getByRole('button', { name: 'Sign out', exact: true }).click()
    await other.close()
    if (process.env.VERIFY_SESSION_CAP === '1') {
      // Three extra reservations in the first session. The sixth attempt must never reach the model.
      for (const remaining of [2, 1, 0]) {
        const turn = await sendChat(page, 'Reply briefly with the word blue.')
        assert.equal(turn.remaining, remaining)
      }
      assert.equal(await page.getByRole('button', { name: 'Send', exact: true }).isDisabled(), true)
      const refused = await context.request.post(`${demoUrl}/api/demo-chat`, {
        headers: { 'Sec-Fetch-Site': 'same-origin' },
        data: { message: 'Check the session limit.' },
      })
      assert.equal(refused.status(), 429)
      assert.match((await refused.json()).detail, /five chat attempts/)
      sessionLimitChecked = true
    }
  } else {
    const chatStatus = await context.request.get(`${demoUrl}/api/demo-chat`)
    assert.equal(chatStatus.status(), 200)
    assert.equal((await chatStatus.json()).available, false, 'Omit VERIFY_CHAT only for an explicitly inactive chat')
  }

  stage = 'visitor restrictions and sign-out'
  const anonymous = await browser.newContext()
  assert.equal((await anonymous.request.get(`${demoUrl}/api/messages`)).status(), 401)
  await anonymous.close()
  // Refusing an invalid password change proves the read-only guard without risking a password change.
  assert.equal((await context.request.post(`${demoUrl}/api/auth/password`, {
    headers: { 'Sec-Fetch-Site': 'same-origin' },
    data: { current_password: 'deliberately-invalid', new_password: 'never-applied-password' },
  })).status(), 403)

  if (process.env.DEMO_SCREENSHOT) await page.screenshot({ path: process.env.DEMO_SCREENSHOT, fullPage: true })
  const [logout] = await Promise.all([
    page.waitForResponse((response) => response.url().endsWith('/api/auth/logout')),
    page.getByRole('button', { name: 'Sign out', exact: true }).click(),
  ])
  assert.equal(logout.status(), 204)
  await button.waitFor()
  assert.equal((await context.request.get(`${demoUrl}/api/auth/me`)).status(), 401)
  assert.equal((await context.cookies()).some((cookie) => cookie.name === '__Host-session'), false)

  stage = 'API documentation and browser errors'
  await page.goto(docsUrl)
  await page.getByRole('heading', { name: /My Project API/ }).waitFor()
  const schema = await context.request.get(`${demoUrl}/openapi.json`)
  assert.equal(schema.status(), 200)
  assert.ok((await schema.json()).paths['/api/messages'])
  assert.deepEqual(pageErrors, [], 'No browser runtime errors')
  assert.deepEqual(serverErrors, [], 'No server errors during the visitor journey')
  console.log(JSON.stringify({ demoUrl, docsUrl, apiCommit: serving.commit, messages: data.length, chatExecution, sessionLimitChecked, result: 'passed' }))
}

try {
  if (process.argv.includes('--public-trace')) {
    assert.ok(!deployment, 'Select one verification mode')
    await verifyPublicTrace()
    console.log('Verified signed-out access from the demo to the official Logfire trace and its SQL span.')
  } else {
    if (!deployment) await verifyPublicTrace()
    await verifyVisitorJourney()
  }
} catch (error) {
  if (!deployment) throw error
  // Playwright and assertion errors can include request headers or complete responses.
  console.error(`Live demo verification failed during ${stage}.`)
  process.exitCode = 1
} finally {
  await context.close()
  await browser.close()
}
