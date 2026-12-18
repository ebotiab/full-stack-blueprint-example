# Visor

- `frontend/`: the visor. Vite, React, TypeScript, Tailwind CSS 4 (Vite plugin, theme in `src/index.css`), oxlint (with type-aware rules), oxfmt, Vitest, Playwright.
  - `src/api/client.ts`: the typed API client (`openapi-fetch`). `src/api/schema.d.ts` is generated from `backend/openapi.json`: never edit it.
  - `src/text.ts`: what the visor says (the sign-in forms' strings, loading and error messages) and `LOCALE`, which formats dates (`interface_language`: `en`). A new user-facing string goes there, and the browser tests find elements by it (`text.signIn`), never by a copy of the words.
  - `src/RequireSignIn.tsx`: the sign-in form, shown until `/api/auth/me` answers with a user; then `App`. The session cookie is HttpOnly: the visor never sees a token and never stores one. Any component below it gets the user and a sign-out from `useSignedIn()` (`src/signedIn.ts`).
  - `src/**/*.test.ts`: unit tests (Vitest). `e2e/`: browser tests (Playwright). Every spec imports `test`, `expect` and `mockApi` from `./api.ts`, with the extension (`tsc -b` rejects `./api`). `mockApi(page, { 'GET /api/things': { json: [...] } })` answers `/api` itself, one line per route, and `api.sent('POST /api/things')` returns what the visor sent. Answering a request yourself with `page.route`, match on the URL's path (`(url) => url.pathname.startsWith('/api/')`): a `**/api/**` glob also catches Vite's `/src/api/…` modules, the page never loads, and that `test` fails saying so.
- **Growing the visor.** `App.tsx` composes the page; each screen or reusable piece goes in its own
  file under `src/` (e.g. `src/messages/MessageList.tsx`), plain logic in `src/lib/` with its
  Vitest test. Data comes only through the typed `api` client, fetched in the component that shows
  it (the `useEffect` pattern in `App.tsx`, cancelled on unmount) and typed from `schema.d.ts`,
  never redeclared. Add a library only when the visor needs it, in its own pull request: a router
  (React Router) once there are several pages with their own URLs, TanStack Query once several
  components share or refresh the same data, a form library once forms need more validation than
  the browser's. The template generates the first two, with one cache policy and their tests, as
  the answer `visor=app`: `copier update --defaults --data visor=app` brings them cleanly while the
  project still has the example screen; after that, add them by hand.
  Style components with Tailwind utility classes in `className`; `src/index.css` only holds
  the theme and the base look of plain elements. A native `<dialog>` needs the class `m-auto`:
  Tailwind's reset removes the margin that centres it. For ready components, shadcn/ui (its CLI) in its own pull request.
