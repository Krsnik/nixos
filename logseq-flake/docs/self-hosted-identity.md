# Self-hosted identity: what was done, and what is left

Status as of 2026-09-26: **done for the web app, and proven by `checks.login`.**
This file was the plan; it is now the record. File references are to the
upstream source (`logseq-src`; line numbers are from 2.0.1 and drift with
nightly). `../README.md` ("Identity
providers") is the user-facing summary.

| Piece | State | Evidence |
| - | - | - |
| Sync + publish accept any OIDC provider | done | `checks.sync`, `checks.publish` |
| Token contract the clients need | done | `checks.sync` (claims, refresh through the `/oauth2/token` rewrite) |
| `user_info` | done: one nginx `return` | `checks.login`, both directions |
| Sign-in against a non-Cognito IdP | done for the web app | `checks.login` drives the real form |
| Desktop, Android sign-in | compiled, **not driven** | — |

## Phase 1 — `user_info`: answered

`:user/fetch-info-and-graphs` (`src/main/frontend/handler/events/ui.cljs:446`)
fetches no graphs and starts no sync unless `POST https://<apiDomain>/file-sync/user_info`
returns a map. Executed, not inferred:

- Returning 500, a signed-in browser calls it and **never** contacts sync — the
  stub is load-bearing. (500 is not retried; only a 401 `"Unauthorized"` is, in
  `<request*`.)
- Returning `{"UserGroups":["rtc_2025_07_10"]}` is **sufficient**: the next thing
  the browser does is a token refresh through `/oauth2/token` and `GET /graphs`,
  which the sync server answers with 200.

Not measured: whether `{"UserGroups":[]}` also suffices when the user has set a
custom `sync-server-url` (that makes `rtc-group?` true independently). The stub
names the group, so it does not matter.

## Phase 2 — sign-in: done, by swapping one module

The plan was a drop-in `window.LSAuth` doing Authorization Code + PKCE. What
shipped is smaller: the login form reaches Cognito only through the
`aws-amplify/auth` namespace, so `clientConfig.oidc` has shadow-cljs resolve that
name to `modules/_oidc-auth.js` (a `:resolve` entry in each frontend build's
`:js-options`), which implements the four calls the form makes to sign in —
`signIn`, `fetchAuthSession`, `getCurrentUser`, `signOut` — with the OAuth2
password grant at `https://<oauthDomain>/oauth2/token`. Upstream's form, its
error display and i18n are untouched, and so is every line of cljs:

- The form hands `login-callback` no refresh token (`refreshToken: null`);
  the cljs side picks one up from amplify's own localStorage key via
  `auto-fill-refresh-token-from-cognito!` (`src/main/frontend/handler/user.cljs:130`).
  The adapter writes that key, so the existing path works, and
  `clear-cognito-tokens!` clears it on logout. `checks.login` proves the
  refresh token arrives: its positive half is a *reload*, which only restores a
  session when `refresh-token` is set.
- `invalid_grant` is renamed `NotAuthorizedException` so the form shows its
  bad-credentials message rather than the generic one.
- Sign-up/reset/confirm throw; the form shows its generic error.

Default builds (`oidc = false`) are byte-identical: the substitution is appended
only when enabled, and the web app's and APK's `drvPath`s were compared.

## What is left

1. **Authorization Code + PKCE**, for SSO/MFA/social login at the provider.
   Start from amplify itself rather than writing PKCE: its `signInWithRedirect`
   (configured via `loginWith.oauth.domain`) is plain Authorization Code + PKCE
   against `https://<domain>/oauth2/authorize` and `/oauth2/token` — Cognito's
   hosted-UI paths, so one more rewrite beside the existing `/oauth2/token`
   points it at Keycloak. What it still needs is a button in the form and the
   redirect back into the app, which differs per platform (web origin,
   Electron `file://`, Capacitor); that is the real work. Amplify's *password*
   sign-in, by contrast, is Cognito's own JSON-RPC API (`InitiateAuth` over
   SRP), which no OIDC provider speaks — why the module swap exists at all.
1. **Drive desktop and Android sign-in.** Same form, same `clientConfig`, never
   executed. The token POST is cross-origin from both, so the provider must
   allow their origins.
1. Literals `clientConfig` still misses: `REGION`/`IDENTITY-POOL-ID` (read only
   by amplify, so moot with `oidc`) and the `api.logseq.com/logseq/version`
   update check.

## Traps

- **The seam has moved once already.** In 2.0.1 the form was TypeScript in
  `packages/ui/src/amplify/` and the swap was a substituted import; nightly
  (2026-09) deleted `packages/ui` and rewrote the form in cljs, requiring
  `aws-amplify/auth` directly. What survived is the contract: the same Amplify
  calls, the same `login-callback`, the same localStorage handover. If the swap
  breaks again, look for where `aws-amplify/auth` is required now, not for the
  old file.

- **Do not cite `AWSCognitoIdentityProviderService.InitiateAuth`** as evidence of
  the coupling. That call is in `login-with-username-password-e2e`
  (`src/main/frontend/handler/user.cljs:285`), an `^:export`ed test helper, not the login path. The
  amplify component is the real coupling. An earlier version of the docs got this
  wrong.
- **Do not add a runtime config path for sync/publish endpoints.** Upstream
  already reads them from localStorage and exposes them in Settings; a second
  mechanism is two things to keep in sync. `clientConfig` supplies defaults only.
- **Do not assume a build success means anything here.** Everything in this
  project that claims to work was runtime-probed, and the two findings that
  mattered most this round (the runtime overrides, the `user_info` dependency)
  came from reading the flow, not from a green build.
- **Routes are hash routes** (`{:use-fragment true}`, `src/main/frontend/core.cljs:44`).
  `/login` is `/#/login`; a plain `/login` serves the app and shows the
  journals. An earlier version of the docs said the opposite and justified an
  SPA fallback with it.
- **A headless first boot navigates home once** (it creates a demo graph), so
  anything driving the UI has to be ready to navigate back.
- **`oauthDomain` sets only a host.** The refresh path is a hardcoded
  `/oauth2/token`; Keycloak needs the rewrite in `examples/keycloak.nix`. With
  `oidc`, sign-in uses the same path, so without it nothing works at all.
