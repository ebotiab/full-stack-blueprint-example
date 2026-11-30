# Accounts

Accounts live in the project's PostgreSQL. There is no sign-up page: create them with the CLI,
which reads the password from standard input so that it stays out of the shell's history:

```bash
cd backend
printf '%s\n' "$PASSWORD" | uv run my-project users create --email you@example.com --admin
uv run my-project api-keys create --email you@example.com --name my-script   # printed once
```

The visor shows a sign-in form until someone is signed in, and `/api/messages`, the example
route, answers only signed-in users. A browser signs in with `POST /api/auth/login` and then holds an
HttpOnly session cookie (7 days without use or 30 in total end it). Scripts send an API key as
`Authorization: Bearer <key>`.
`users set-password`, `users deactivate`, `api-keys list` and `api-keys revoke` do the rest; `--help`
explains each one. Ten wrong passwords in a row pause an account's sign-in for a minute per attempt.
