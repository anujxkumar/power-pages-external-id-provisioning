# Invite-only Power Pages portal with Microsoft Entra External ID

> **Use this when:** a Power Pages site must be used only by **specific external people** (applicants, suppliers, reviewers). Each person should see **only their own record**, and nobody may create an account on their own.
> **Platforms:** Power Pages, Microsoft Entra External ID (external tenant), Dataverse, Power Automate (premium HTTP), Microsoft Graph, Azure Key Vault  ·  **Effort:** ~2 h build + test  ·  **Risk:** Medium (identity + data exposure)

## Repository contents
| Path | What it is |
|---|---|
| [`docs/invitation-flow.md`](docs/invitation-flow.md) | **Approach 2 (later build): invitation-based.** Staff create a contact and pick a Portal site; a flow creates the External ID account and a single-use Power Pages invitation, open registration stays off |
| [`flows/ExternalID-CreateAccountForContact.json`](flows/ExternalID-CreateAccountForContact.json) | The invitation flow definition (environment variables for tenant, client ID/secret, sender, expiry; Dataverse + Outlook connection references) |
| [`docs/graph-and-site-settings.md`](docs/graph-and-site-settings.md) | Graph calls to turn sign-up off/on and the invitation-only site settings |
| [`docs/step-by-step.md`](docs/step-by-step.md) | The full build in 6 phases, screen by screen |
| [`docs/provisioning-flow.md`](docs/provisioning-flow.md) | Every flow action, expression and JSON body |
| [`docs/test-plan.md`](docs/test-plan.md) | 10 tests (incognito), expected results |
| [`docs/operations.md`](docs/operations.md) | Give access, block, unblock, password reset, secret renewal, troubleshooting |
| [`scripts/Set-ExternalIdSignUp.ps1`](scripts/Set-ExternalIdSignUp.ps1) | Find the External ID user flow for the portal app and turn self-service sign-up off (or back on) via Graph |
| [`scripts/Get-ExternalUser.ps1`](scripts/Get-ExternalUser.ps1) | Look up an external user by email (identities), show sign-in identities and state |
| [`scripts/New-ProvisioningAppRegistration.ps1`](scripts/New-ProvisioningAppRegistration.ps1) | Create the Graph app the flow uses (User.ReadWrite.All) and store its secret in Key Vault |

---

> **Two approaches are documented.** Approach 1 (this README): staff run a flow on a request record, the person signs in with *Forgot password?*. Approach 2 ([invitation-flow.md](docs/invitation-flow.md)): creating a contact with a Portal site sends a Power Pages invitation; needs Enhanced authorization (preview) **off** on the site, otherwise redemption fails with a missing `prvCreateActivity` error.

## 1. Overview & scope
~~~text
Staff create/approve a request record in Dataverse
        │  (run flow "Provision portal user" on the record)
        ▼
Power Automate ── Graph (external tenant) ──► create user if missing (email identity)
        │
        ├─ find or create Contact (Dataverse)
        ├─ set the record's Portal Contact lookup
        ├─ give the Contact the portal web role
        └─ email the person: link + "Forgot password?" first-sign-in steps
        ▼
Person signs in with External ID (email + password + MFA) → sees only records where Portal Contact = them
~~~
**In scope:** external tenant settings, sign-up off, Graph app, Power Pages auth settings and claims, web role + table + page permissions, provisioning flow, tests, operating procedures.
**Out of scope:** the request table's own business process; custom branding.

## 2. Review / discovery
| Question | Why |
|---|---|
| Is there an **external tenant** (External ID) already, or only a workforce tenant? | External ID for customers uses a separate external tenant |
| Which table holds the request, and which column has the requester's email / first / last name? | Flow inputs and the Contact lookup |
| Should people **edit** their record, or only read it? | Table permission Read vs Read+Write |
| Who runs the flow (staff role) and from where (model-driven app)? | Trigger "When a row is selected" |
| Power Automate **Premium** licence for the flow owner? | The HTTP action is premium |
| Shared mailbox to send from? | Access email |

## 3. Planning
| Decision | Choice |
|---|---|
| Sign-up | **Off** in the External ID user flow (Graph); the portal never offers "Create one" |
| First sign-in | No invitation codes. The account exists; the person uses **Forgot password?** (email OTP) to set a password |
| Identity matching | External user identity = email (issuer = external tenant primary domain). Contact matched on email |
| Claims | Registration maps email/first/last; **login doesn't map email**, so a sign-in never overwrites the Contact's email |
| Access | Web role `Portal External User` → table permission **Contact access** via the Portal Contact lookup → page permission on the record page |
| Secret | Graph app secret in **Key Vault**, read with *Secure outputs* on |

## 4. Deployment / configuration
Follow [`docs/step-by-step.md`](docs/step-by-step.md), then build the flow from [`docs/provisioning-flow.md`](docs/provisioning-flow.md).

## 5. Validation & testing
[`docs/test-plan.md`](docs/test-plan.md). The ones that matter most: no "Create one" link; another record's URL is denied; an unprovisioned email can't get in; re-running the flow creates no duplicates.

## 6. Rollback
- Turn sign-up back on: `Set-ExternalIdSignUp.ps1 -Allow` (only if you return to open registration).
- Remove the web role from contacts / disable users in the external tenant.
- Site settings back to the previous values (record them before changing).

## 7. Findings & exceptions
| # | Item | Handling |
|---|---|---|
| F1 | Earlier tests left open **invitations** and contacts with wrong emails | Clean-up phase: deactivate invitations, fix contacts, delete their External Identity links, delete test users, clear the portal cache |
| F2 | Two External ID identity providers configured during testing | Keep exactly one; delete leftovers |
| F3 | Login claims mapping overwrote the contact email | Remove `emailaddress1=email` from **login** mapping (keep it for registration) |
| F4 | Web role relationship name differs between site data models | Enhanced data model: `mspp_webroles`; standard: `adx_webroles` |
| F5 | HTTP action is premium | Flow owner needs Power Automate Premium |

## 8. Lessons learned
1. Disable sign-up **at the identity provider**, not just by hiding the link. The page can be reached directly.
2. Make provisioning **idempotent**: check the user, check the contact, then create. Re-running must be harmless.
3. Test every case in a **new incognito window**; portal and Entra sessions hide mistakes.
4. Keep the Graph secret in Key Vault and set a renewal reminder the day you create it.

## 9. Handover
Tenant IDs and app IDs (vault), site settings table, identity provider settings, web role / table / page permissions, flow export, test results, [operations guide](docs/operations.md).
