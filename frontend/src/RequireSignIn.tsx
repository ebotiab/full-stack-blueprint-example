// The visor's sign-in gate. It asks /api/auth/me who is signed in and shows the form until someone
// is. The session is an HttpOnly cookie that the browser sends with every /api request by itself:
// no token ever reaches this code, so a script injected into the page cannot steal it. Below it,
// useSignedIn() (src/signedIn.ts) gives any component the user and signOut.
import { useEffect, useState, type FormEvent, type ReactNode } from 'react'

import { api } from './api/client'
import { demoCredentials, publicDemo } from './demo'
import { SignedInContext, useSignedIn, type User } from './signedIn'
import { text } from './text'

type State =
  | { status: 'loading' }
  | { status: 'error' }
  | { status: 'signed-out' }
  | { status: 'signed-in'; user: User }

export function RequireSignIn({ children }: { children: ReactNode }) {
  const [state, setState] = useState<State>({ status: 'loading' })

  useEffect(() => {
    let active = true
    api
      .GET('/api/auth/me')
      .then(({ data, response }) => {
        if (!active) return
        if (data) setState({ status: 'signed-in', user: data })
        else setState(response.status === 401 ? { status: 'signed-out' } : { status: 'error' })
      })
      .catch(() => {
        if (active) setState({ status: 'error' })
      })
    return () => {
      active = false
    }
  }, [])

  function signOut() {
    api
      .POST('/api/auth/logout')
      .then(() => setState({ status: 'signed-out' }))
      .catch(() => setState({ status: 'signed-out' }))
  }

  if (state.status === 'signed-in') {
    const signedIn = { user: state.user, signOut }
    return (
      <SignedInContext value={signedIn}>
        <Account />
        {children}
      </SignedInContext>
    )
  }
  return (
    <main>
      <h1>{document.title}</h1>
      {state.status === 'loading' && (
        <p>
          {publicDemo
            ? 'Connecting… The free API may take about a minute to wake up.'
            : text.loading}
        </p>
      )}
      {state.status === 'error' && (
        <>
          <p role="alert">{text.unavailable}</p>
          <button type="button" onClick={() => window.location.reload()}>
            Retry connection
          </button>
        </>
      )}
      {state.status === 'signed-out' && (
        <SignInForm onSignedIn={(user) => setState({ status: 'signed-in', user })} />
      )}
    </main>
  )
}

// Who is signed in and the way out, above every screen. It reads them as any component can.
function Account() {
  const { user, signOut } = useSignedIn()
  return (
    <header>
      {text.signedInAs(user.email)}
      <button type="button" onClick={signOut}>
        {text.signOut}
      </button>
    </header>
  )
}

// What the form says for each refusal of POST /api/auth/login.
const PROBLEMS: Record<number, string> = {
  401: text.wrongPassword,
  429: text.tooManyAttempts,
}

function SignInForm({ onSignedIn }: { onSignedIn: (user: User) => void }) {
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [problem, setProblem] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    signIn({ email, password })
  }

  function signIn(credentials: { email: string; password: string }) {
    setBusy(true)
    setProblem(null)
    api
      .POST('/api/auth/login', { body: credentials })
      .then(({ data, response }) => {
        setBusy(false)
        if (data) onSignedIn(data)
        else setProblem(PROBLEMS[response.status] ?? text.unavailable)
      })
      .catch(() => {
        setBusy(false)
        setProblem(text.unavailable)
      })
  }

  return (
    <form aria-label={text.signIn} onSubmit={submit}>
      {publicDemo && (
        <section className="grid gap-3 rounded-lg border border-zinc-300 p-4 dark:border-zinc-700">
          <h2 className="font-semibold">Explore the live example</h2>
          <p className="text-sm">
            Fictitious data, a shared read-only visitor, and real session authentication.
          </p>
          <p className="text-sm">
            The free API may take about a minute to wake up after inactivity.
          </p>
          <button type="button" disabled={busy} onClick={() => signIn(demoCredentials)}>
            Try the demo
          </button>
        </section>
      )}
      <label>
        {text.email}
        <input
          type="email"
          autoComplete="username"
          required
          value={email}
          onChange={(event) => setEmail(event.target.value)}
        />
      </label>
      <label>
        {text.password}
        <input
          type="password"
          autoComplete="current-password"
          required
          value={password}
          onChange={(event) => setPassword(event.target.value)}
        />
      </label>
      {problem && <p role="alert">{problem}</p>}
      <button type="submit" disabled={busy}>
        {text.signIn}
      </button>
    </form>
  )
}
