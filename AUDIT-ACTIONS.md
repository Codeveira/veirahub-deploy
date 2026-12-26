# Audit log actions

Every entry in VeiraHub's audit log has a time, an actor (a login; `hub`,
`sync` or `cli` for the hub itself), an action from the list below, a target
(a person, a tool, ...), whether it went through, a detail (why it failed,
what changed; never a password or a secret) and the client's address.
Entries marked **serious** are what an auditor should look at first.

Admins see the log under Audit, filtered by actor, action, days, failed only
and serious only, and download it as CSV or JSON. It's kept for a year unless
`veirahub server serve -audit-retention` (env
`VEIRAHUB_AUDIT_RETENTION`) says otherwise; 0
keeps it for ever. A test keeps this list in step with the code.

## Signing in and out

| Action | When |
|---|---|
| `login` | A sign-in to the hub, with the reason when it failed (wrong password, second factor, locked). **Serious** when the account got locked, or when a security key's signature counter went back (a possible copy of the key). |
| `login.stepup` | Someone confirmed it's them again (authenticator code or security key) before a sensitive app. **Serious** when the key's signature counter went back (a possible copy of the key). |
| `login.code` | A code (step-up, or changing someone's own two-factor login) refused because too many wrong ones locked the account. **Serious.** |
| `login.new_browser` | A login from a browser the person hadn't logged in from before (the browser is in the detail); their account page shows it |
| `sso.login` | A sign-in to an app or tool through the hub; failed when the person has no role there |
| `logout` | A sign-out |
| `logout.session` | One of someone's sessions ended from their account page |
| `logout.everywhere` | Someone signed out of all their sessions |
| `logout.backchannel` | Telling a tool about a sign-out failed (actor `hub`, with the error) |
| `person.logout` | An admin signed someone out of the hub and every tool. **Serious.** |
| `person.disabled_inactive` | The daily check disabled a directory account with no login for the configured number of days, and signed it out of the hub and every tool (actor `hub`). **Serious.** |
| `person.reactivate` | An admin turned back on an account disabled for not logging in. **Serious.** |

## Second factor

| Action | When |
|---|---|
| `2fa.setup` | An authenticator app set up |
| `2fa.remove` | An authenticator app removed. **Serious.** |
| `2fa.key.add` | A security key or passkey added |
| `2fa.key.remove` | A security key or passkey removed. **Serious.** |
| `2fa.recovery_codes` | New recovery codes made |
| `2fa.reset` | An admin reset someone's second factor (lost authenticator). **Serious.** |
| `policy.2fa` | Who has to use a second factor changed. **Serious.** |
| `policy.sessions` | How long sessions last changed. **Serious.** |
| `tool.token_rotated` | A tool replaced its own Tool API token (`POST /api/v1/tools/token`); the old one works for another hour |
| `tool.signing_key_adopted` | A tool took the hub's new configuration signing key from a handover and checks its configuration with it from now on |
| `tool.posture` | A tool reported a change to its own sign-in settings (2FA required or not, idle logout, disabling unused accounts); the change is in the detail |
| `attention.snooze` | An admin put a Needs attention item on the start page off for 7 days; its text is in the detail. |
| `attention.unsnooze` | An admin showed a put-off Needs attention item again. |
| `policy.tool_baseline` | What each tool's own sign-in settings should be changed (Security); only used to flag tools that differ. |
| `oidc.key_rotated` | An admin rotated the token signing key (Security); the target is the new key's id, the one before stays in the JWKS for 7 days. **Serious.** |
| `hub.signing_key_rotated` | An admin replaced the configuration signing key (Security); the target is the new key's fingerprint (first 16 hex), the detail the old one's. The tools move to it on their next fetch. **Serious.** |
| `policy.inactive` | After how many days without a login accounts are disabled changed (or turned off). **Serious.** |
| `alerts.configure` | Where serious entries are sent as alerts changed (Audit → Alerts; the address is the target). **Serious.** |
| `alerts.test` | An admin sent a test alert; the webhook's answer is the detail |
| `siem.configure` | Where every audit entry is forwarded changed (Audit → SIEM forwarding; the address is the target, "on, <kind>" or "off" the detail). **Serious.** |
| `siem.test` | An admin sent a test entry to a SIEM; the outcome is the detail |

## People and roles

| Action | When |
|---|---|
| `admin.create` | An admin account created from the command line (actor `cli`). **Serious.** |
| `admin.reset` | The emergency admin given a new password and authenticator from the command line (actor `cli`). **Serious.** |
| `admin.password` | The emergency admin changed its own password on its account page (current password and a code), logging it out everywhere; `ok` false for a wrong password or code. **Serious** when it went through. |
| `person.check` | An admin checked what one person gets in every tool |
| `access.reviewed` | An admin recorded that they reviewed who has access (People → Access review); the note is in the detail |
| `people.export` | The people list downloaded as CSV (the filter is in the detail) |
| `access.export` | Who-can-do-what across every tool downloaded as CSV |
| `posture.export` | Every tool's sign-in settings and their differences from the security baseline downloaded as CSV |
| `rule.add` | A role rule added (a group, or a person, gets a role in a tool) |
| `rule.delete` | A role rule removed |

## Directory

| Action | When |
|---|---|
| `directory.set` | The LDAP/Active Directory connection set or changed |
| `directory.kerberos` | Kerberos sign-in turned on, changed or off. **Serious.** |
| `directory.sync` | A directory sync that changed accounts, or failed (actor `sync`). **Serious** when it held back from disabling too many accounts |
| `directory.held` | An admin decided about accounts a sync held back from disabling. **Serious.** |

## Tools and apps

| Action | When |
|---|---|
| `tool.add` | A tool (Codeveira, VeiraForge, Veira Seal) added, with its enrollment token |
| `tool.token` | A new enrollment token made for a tool |
| `tool.enroll` | A tool enrolled with its token, or tried to (why it was refused is in the detail) |
| `tool.client` | A tool registered or updated its sign-in client (redirect addresses) |
| `tool.roles` | A tool published the roles it can give |
| `tool.license` | A tool's licence key set or removed. **Serious.** |
| `tool.delete` | A tool or app removed from the hub. **Serious.** |
| `app.add` | An OpenID Connect app added. **Serious.** |
| `app.addresses` | An app's redirect or logout addresses changed |
| `app.secret` | An app's client secret replaced (whether the old one keeps working for a while is in the detail). **Serious.** |
| `app.secret_prev_ended` | An app's previous client secret stopped working early. **Serious.** |

## Audit log

| Action | When |
|---|---|
| `audit.anchor` | The hub, after a daily check of the hash chain that passed: the chain's newest entry and its hash, in the detail; also sent to a JSON alerts webhook. |
| `audit.export` | The audit log downloaded (CSV or JSON) |
