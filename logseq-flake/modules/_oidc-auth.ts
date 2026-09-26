// Stands in for `aws-amplify/auth` in packages/ui/src/amplify (see
// applyClientConfig in _common.nix), so upstream's own login form signs in
// against any OIDC provider instead of a Cognito user pool. Only the calls
// LoginForm makes are real; the form's field is labelled "Email", and the
// provider accepts either an email or a username there.
//
// Sign-in is the password grant against https://<oauthDomain>/oauth2/token —
// the same endpoint, and the same rewrite in examples/keycloak.nix, the client
// already needs for token refresh.
// ponytail: password grant, so no SSO, MFA or social login at the provider;
// Authorization Code + PKCE (a redirect back into the app) when that matters.
import { init as coreInit } from './core'

let config: { oauthDomain: string, userPoolClientId: string }
let session: any = null

export function init(opts: any) {
  coreInit(opts)
  config = opts.authCognito
}

function claims(jwt: string) {
  const payload = jwt.split('.')[1].replace(/-/g, '+').replace(/_/g, '/')
  return JSON.parse(atob(payload))
}

export async function signIn({ username, password }: { username: string, password: string }) {
  const resp = await fetch(`https://${config.oauthDomain}/oauth2/token`, {
    method: 'POST',
    body: new URLSearchParams({
      grant_type: 'password',
      client_id: config.userPoolClientId,
      scope: 'openid email profile',
      username,
      password,
    }),
  })
  const body = await resp.json()
  if (!resp.ok) {
    // The name is what LoginForm maps to a message (errors.ts); invalid_grant is
    // the OAuth2 spelling of Cognito's bad-credentials error.
    const error = new Error(body.error_description || body.error)
    if (body.error === 'invalid_grant') error.name = 'NotAuthorizedException'
    throw error
  }
  // The client counts as logged in only while it holds a refresh token
  // (logged-in? in frontend/handler/user.cljs), so without one sign-in would
  // appear to work and then not stick. Some providers issue one only for an
  // extra scope (offline_access).
  if (!body.refresh_token) throw new Error('the identity provider issued no refresh token')
  session = body
  // LoginForm hands the cljs side no refresh token; it picks one up from
  // amplify's own localStorage key instead (auto-fill-refresh-token-from-
  // cognito! in frontend/handler/user.cljs), and clears it on logout.
  localStorage.setItem('CognitoIdentityServiceProvider.oidc.refreshToken', body.refresh_token)
  return { nextStep: { signInStep: 'DONE' } }
}

export async function fetchAuthSession() {
  if (!session) return {}
  const token = (jwt: string) => ({ toString: () => jwt })
  return {
    userSub: claims(session.id_token).sub,
    tokens: { idToken: token(session.id_token), accessToken: token(session.access_token) },
  }
}

export async function getCurrentUser() {
  const id = claims(session.id_token)
  return { username: id['cognito:username'] || id.preferred_username, userId: id.sub }
}

export async function signOut() {
  session = null
}

// Accounts are the identity provider's business, not the app's; LoginForm
// shows its generic error for these.
const unsupported = async () => {
  throw new Error('unsupported: manage accounts at the identity provider')
}
export const signUp = unsupported
export const autoSignIn = unsupported
export const confirmSignUp = unsupported
export const confirmSignIn = unsupported
export const resendSignUpCode = unsupported
export const resetPassword = unsupported
export const confirmResetPassword = unsupported
