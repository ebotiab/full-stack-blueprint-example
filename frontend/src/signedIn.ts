// Who is signed in, for any component below RequireSignIn (src/RequireSignIn.tsx), which sets it:
//
//   const { user, signOut } = useSignedIn()
import { createContext, useContext } from 'react'

import type { components } from './api/schema'

/** The account, as GET /api/auth/me returns it. */
export type User = components['schemas']['User']

export type SignedIn = { user: User; signOut: () => void }

export const SignedInContext = createContext<SignedIn | null>(null)

export function useSignedIn(): SignedIn {
  const signedIn = useContext(SignedInContext)
  if (!signedIn) throw new Error('useSignedIn() needs <RequireSignIn> above the component.')
  return signedIn
}
