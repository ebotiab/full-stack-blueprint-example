import type { Page } from '@playwright/test'

import { text } from '../src/text.ts'
import { expect, mockApi, test, user } from './demo.ts'

// The test answers /api itself: it checks the form and what it shows. The sign-in rules
// (passwords, cookies, attempts) are pytest's job, in backend/tests/test_auth.py.
const signedOut = { 'GET /api/auth/me': { status: 401, json: { detail: 'Not signed in.' } } }

async function fillAndSubmit(page: Page) {
  await page.getByLabel(text.email).fill(user.email)
  await page.getByLabel(text.password).fill('correct horse battery staple')
  await page.getByRole('button', { name: text.signIn }).click()
}

test('signs in', async ({ page }) => {
  const api = await mockApi(page, { ...signedOut, 'POST /api/auth/login': { json: user } })
  await page.goto('/')
  await fillAndSubmit(page)
  await expect(page.getByText(text.signedInAs(user.email))).toBeVisible()
  expect(api.sent('POST /api/auth/login')).toEqual([
    { email: user.email, password: 'correct horse battery staple' },
  ])
})

test('says so when the password is wrong', async ({ page }) => {
  await mockApi(page, {
    ...signedOut,
    'POST /api/auth/login': { status: 401, json: { detail: 'Wrong email or password.' } },
  })
  await page.goto('/')
  await fillAndSubmit(page)
  await expect(page.getByRole('alert')).toHaveText(text.wrongPassword)
})

test('signs out', async ({ page }) => {
  await mockApi(page, { 'POST /api/auth/logout': { status: 204 } })
  await page.goto('/')
  await page.getByRole('button', { name: text.signOut }).click()
  await expect(page.getByRole('form', { name: text.signIn })).toBeVisible()
})
