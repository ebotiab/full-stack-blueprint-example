// Everything the visor says, in one place. To change its language, translate these strings and set
// `interface_language` (copier update --data interface_language=…), which sets LOCALE below and
// `<html lang>` in index.html. The browser tests read this file too, so they follow a translation.

/** How dates and numbers are formatted (src/lib/format.ts); also the browser tests' locale. */
export const LOCALE = 'en-GB'

export const text = {
  loading: 'Loading…',
  unavailable: 'The API is not responding. Try again later.',
  signIn: 'Sign in',
  signOut: 'Sign out',
  signedInAs: (who: string) => `Signed in as ${who}`,
  email: 'Email',
  password: 'Password',
  wrongPassword: 'Wrong email or password.',
  tooManyAttempts: 'Too many attempts. Try again in a minute.',
}
