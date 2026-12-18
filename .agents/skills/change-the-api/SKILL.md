---
name: change-the-api
description: >-
  Add or change an API route in My Project end to end — migration, route, pytest test, regenerated OpenAPI schema, typed client in the visor and a Playwright test. Use it for any task that changes what the API returns or accepts, including replacing the example route `/api/messages`.
---

# Change the API

The contract between the API and its clients is `backend/openapi.json`, generated from the code.
Read `.agents/guides/backend.md` and `.agents/guides/frontend.md`. Test the intended
behavior first. Register each new feature’s router in `api/main.py`. Share reusable application
logic between HTTP and CLI entry points through typed functions.

1. **Schema.** If the data changes, add `backend/src/my_project/db/migrations/NNNN_short_name.sql`
   (next number; plain SQL; one concern per file) and run `make migrate`. Never edit an applied migration.
2. **Route.** In `backend/src/my_project/api/routes.py` (or a new module included in `api/main.py`
   under the `/api` prefix): a Pydantic response model, a typed handler, SQL with
   `$1` parameters through the `ConnectionDep` connection (never string formatting). Responses
   are `Cache-Control: no-store` by default; set the header in the route only if its data is public.
   A query that always returns a row (`INSERT … RETURNING`, an aggregate) goes through `fetch_one`
   or `fetch_value` from `db/pool.py`: typed, never None. `conn.fetchrow` is for a row that may
   not exist, where None is an answer (a 404):

   ```python
   @router.post("/notes", status_code=201, tags=["notes"])
   async def create_note(new: NewNote, conn: ConnectionDep) -> Note:
       row = await fetch_one(
           conn, "INSERT INTO notes (text) VALUES ($1) RETURNING id, text, created_at", new.text
       )
       return Note(**dict(row))


   @router.get("/notes/{note_id}", tags=["notes"])
   async def get_note(note_id: int, conn: ConnectionDep) -> Note:
       row = await conn.fetchrow("SELECT id, text, created_at FROM notes WHERE id = $1", note_id)
       if row is None:
           raise HTTPException(404, "No such note.")
       return Note(**dict(row))
   ```

   For one value, `await fetch_value(conn, int, "INSERT … RETURNING id", …)` returns an `int`.
   A route for signed-in callers takes `user: CurrentUser` (or `AdminUser`) from `auth/deps.py`;
   a route that changes state is never a GET.
3. **Test.** A pytest test in `backend/tests/` for the new behaviour, including its error cases. Tests that need
   PostgreSQL use the `db_url`/`db_conn`/`app_settings` fixtures from `tests/conftest.py`.
4. **Contract.** `make types`. Review the diff of `backend/openapi.json`: it is what clients see.
5. **Visor.** Call it with `api.GET('/api/…')` / `api.POST(…)` from `frontend/src/api/client.ts`; the types
   come from `schema.d.ts`, so a wrong path or field fails `make check`. Add or update a Playwright
   test in `frontend/e2e/` that answers the route with `mockApi` from `e2e/api.ts` (imported as
   `./api.ts`), one line: `'GET /api/things': { json: [...] }`.
6. **Check and ship.** `make check`, then follow the `ship-a-change` skill.

## Replace the example

The project starts with an example, `GET /api/messages`, backed by a `messages` table, and
the screen that lists it. Replace it with the first real feature in one pull request, in this
order:

1. **Route.** In `backend/src/my_project/api/routes.py`, delete `Message` and `list_messages`; keep
   `/api/healthz`, which the platform calls. Delete `backend/tests/test_messages.py`, the example's
   only tests.
2. **Table.** Only after confirming the data can be removed and obtaining approval, add `NNNN_drop_messages.sql` with `DROP TABLE messages;`. Never edit
   `0001_initial.sql`: it is applied wherever the project runs.
3. **Your route**, with the steps above, then `make types`.
4. **Visor.** `frontend/src/App.tsx` (the list and its `useEffect`), the `Message` type in
   `src/api/client.ts`, `src/lib/format.ts` and its test if nothing else formats dates, and
   `e2e/home.spec.ts`, which answers `GET /api/messages`.
5. **Docs.** The sentence of the README or `docs/` that names `/api/messages`, if any.
6. **Check.** `make check`. The template's tests of sign-in and of the migration runner define
   their own routes and never call the example: if one fails, the change broke what it tests.
