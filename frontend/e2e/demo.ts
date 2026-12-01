import type { Page } from '@playwright/test'

import { mockApi as templateMockApi, type Answers } from './api.ts'

// The demo's own layer over e2e/api.ts (the template's helper, which `copier update` rewrites).
// Specs import `mockApi` from here: it also answers what the demo adds to every signed-in page.
export { expect, test, user } from './api.ts'

/** The chat asks for its state when the page loads; by default it is not activated. */
export const chatOff = {
  'GET /api/demo-chat': {
    json: { available: false, remaining: 5, detail: 'Chat is not activated.' },
  },
}

export function mockApi(page: Page, answers: Answers = {}) {
  return templateMockApi(page, { ...chatOff, ...answers })
}
