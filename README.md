# Invite-only Power Pages portal with Microsoft Entra External ID

> **Use this when:** a Power Pages site must be used only by **specific external people** (applicants, suppliers, reviewers). Each person should see **only their own record**, and nobody may create an account on their own.
> **Platforms:** Power Pages, Microsoft Entra External ID (external tenant), Dataverse, Power Automate (premium HTTP), Microsoft Graph, Azure Key Vault · **Effort:** ~2 h build + test · **Risk:** Medium (identity + data exposure)

> [!NOTE]
> **In plain words:** A website built with Power Pages should only let in specific outside people, such as applicants or suppliers, and each of them should see only their own record. This guide creates their accounts for them (nobody can sign up on their own), links each account to the right record and sends the invitation.
>
> **Who it helps:** Teams running invitation-only portals.  
> **What you end up with:** Locked-down access where each person sees only their own data.  
> **Real-world size:** About 2 hours to build and test.

**At a glance**

```mermaid
flowchart LR
  A["Approved person<br/>list"] --> B["Invite or create<br/>External ID account"]
  B --> C["Contact record<br/>in Dataverse"]
  C --> D["Web role<br/>assigned"]
  D --> E["Power Pages<br/>access granted"]
  F["Others"] -. "blocked" .-> E
```

> **Two approaches are documented.** **Approach 1** (this README): staff run a flow on a request record; the person signs in with *Forgot password?*. **Approach 2** ([`docs/invitation-flow.md`](docs/invitation-flow.md)): creating a contact with a Portal site sends a single-use Power Pages invitation. Approach 2 needs *Enhanced authorization (preview)* **off** on the site, otherwise redemption fails with a missing `prvCreateActivity` error.

## Contents
- [Repository files](#repository-files)
- [1. How it works](#1-how-it-works)
- [2. Review / discovery](#2-review--discovery)
- [3. Planning](#3-planning)
- [4. Deployment, step by step](#4-deployment-step-by-step)
- [5. Validation & testing](#5-validation--testing)
- [6. Operations](#6-operations)
- [7. Rollback](#7-rollback)
- [8. Findings & exceptions](#8-findings--exceptions)
- [9. Lessons learned](#9-lessons-learned)
- [References](#references)

## Repository files
| Path | What it is | Used in |
|---|---|---|
| [`scripts/Set-ExternalIdSignUp.ps1`](scripts/Set-ExternalIdSignUp.ps1) | Finds the External ID user flow for the portal app and shows, disables or re-allows self-service sign-up (Graph beta) | [Step 3](#step-3--turn-off-self-service-sign-up) |
| [`scripts/New-ProvisioningAppRegistration.ps1`](scripts/New-ProvisioningAppRegistration.ps1) | Creates the Graph app the flow uses (`User.ReadWrite.All`), grants consent, stores its secret in Key Vault (never printed) | [Step 4](#step-4--graph-app-for-the-flow) |
| [`scripts/Get-ExternalUser.ps1`](scripts/Get-ExternalUser.ps1) | Looks up an external user by sign-in email; shows state, identities, last sign-in; warns on duplicates | [Section 6](#6-operations) |
| [`docs/step-by-step.md`](docs/step-by-step.md) | The original 6-phase build notes | — |
| [`docs/provisioning-flow.md`](docs/provisioning-flow.md) | Every flow action, expression and JSON body | [Step 8](#step-8--build-the-provisioning-flow) |
| [`docs/graph-and-site-settings.md`](docs/graph-and-site-settings.md) | Graph calls to turn sign-up off/on and the invitation-only site settings | Steps 3, 5 |
| [`docs/invitation-flow.md`](docs/invitation-flow.md) | Approach 2: invitation-based provisioning | — |
| [`flows/ExternalID-CreateAccountForContact.json`](flows/ExternalID-CreateAccountForContact.json) | Approach 2 flow definition (environment variables for tenant, client ID/secret, sender, expiry) | — |
| [`docs/test-plan.md`](docs/test-plan.md) | 10 tests (incognito) with expected results | [Section 5](#5-validation--testing) |
| [`docs/operations.md`](docs/operations.md) | Give access, block, unblock, password reset, secret renewal, troubleshooting | [Section 6](#6-operations) |

---

## 1. How it works
~~~text
Staff create/approve a request record in Dataverse
│ (run flow "Provision portal user" on the record)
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
| Is there an **external tenant** already, or only a workforce tenant? | External ID for customers uses a separate external tenant |
| Which table holds the request, and which columns have the requester's email / first / last name? | Flow inputs and the Contact lookup |
| Should people **edit** their record, or only read it? | Table permission Read vs Read+Write |
| Who runs the flow (staff role) and from where (model-driven app)? | Trigger *When a row is selected* |
| Power Automate **Premium** for the flow owner? | The HTTP action is premium |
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

---

## 4. Deployment, step by step
Replace every `cr123_...` with your real logical names (Tables → table → Columns → Logical name).

### Step 1 – Switch to the external tenant and note four values
[entra.microsoft.com](https://entra.microsoft.com) → gear → *Directories + subscriptions* → switch to the external tenant (check the name top-right).

| Value | Where |
|---|---|
| Tenant ID | Entra ID → Overview |
| Primary domain (for example `contosoexternal.onmicrosoft.com`) | Entra ID → Overview |
| Power Pages app client ID | App registrations → the portal app → Overview |
| User flow name | External Identities → User flows |

### Step 2 – Enable Forgot password (email OTP)
1. **Entra ID → Authentication methods → Policies → Email OTP** → Enable = On, Target = All users → Save.
2. **Company branding → Default sign-in → Edit → Sign-in form** → *Show self-service password reset* = On → Review + save.

### Step 3 – Turn off self-service sign-up
With [`Set-ExternalIdSignUp.ps1`](scripts/Set-ExternalIdSignUp.ps1):
```powershell
Connect-MgGraph -TenantId <external-tenant-id> -Scopes 'EventListener.ReadWrite.All'
.\scripts\Set-ExternalIdSignUp.ps1 -PortalAppId <portal-app-client-id> -Show
.\scripts\Set-ExternalIdSignUp.ps1 -PortalAppId <portal-app-client-id> -Disable
```
Or in Graph Explorer (signed in to the external tenant, consented to `EventListener.ReadWrite.All`):
```http
GET https://graph.microsoft.com/beta/identity/authenticationEventsFlows?$filter=microsoft.graph.externalUsersSelfServiceSignUpEventsFlow/conditions/applications/includeApplications/any(appId:appId/appId eq '<PORTAL-APP-CLIENT-ID>')

PATCH https://graph.microsoft.com/beta/identity/authenticationEventsFlows/<USER-FLOW-ID>
{
  "@odata.type": "#microsoft.graph.externalUsersSelfServiceSignUpEventsFlow",
  "onInteractiveAuthFlowStart": {
    "@odata.type": "#microsoft.graph.onInteractiveAuthFlowStartExternalUsersSelfServiceSignUp",
    "isSignUpAllowed": false
  }
}
```
`204 No Content` = done. Check: portal in incognito → Sign in → no "No account? Create one".

### Step 4 – Graph app for the flow
With [`New-ProvisioningAppRegistration.ps1`](scripts/New-ProvisioningAppRegistration.ps1) (needs *Key Vault Secrets Officer* on the vault):
```powershell
Connect-MgGraph -TenantId <external-tenant-id> -Scopes 'Application.ReadWrite.All','AppRoleAssignment.ReadWrite.All'
Connect-AzAccount
.\scripts\New-ProvisioningAppRegistration.ps1 -VaultName kv-portal -WhatIf
.\scripts\New-ProvisioningAppRegistration.ps1 -VaultName kv-portal -SecretName externalid-provisioning-secret -Months 12
```
It prints the **ClientId** and where the secret is stored. By hand instead:
1. App registrations → New registration → `flow-externalid-provisioning`, single tenant → Register.
2. API permissions → Microsoft Graph → **Application** → `User.ReadWrite.All` → **Grant admin consent**.
3. Certificates & secrets → New client secret (12 months) → store it in Key Vault as `externalid-provisioning-secret`. Set a renewal reminder.

### Step 5 – Power Pages site settings (main tenant)
Power Pages Management app → **Site Settings**:

| Name | Value |
|---|---|
| `Authentication/Registration/OpenRegistrationEnabled` | true |
| `Authentication/Registration/InvitationEnabled` | false |
| `Authentication/Registration/ExternalLoginEnabled` | true |
| `Authentication/Registration/LocalLoginEnabled` | false |
| `Authentication/Registration/LoginButtonAuthenticationType` | your External ID authority value |

*OpenRegistrationEnabled = true* lets the first External ID sign-in create the portal-side link to the Contact; External ID itself refuses unknown people because sign-up is off. Record the old values first (for rollback).

### Step 6 – Identity provider and claims
Design studio → **Security → Identity providers → Microsoft Entra External ID → Edit configuration → Additional settings**:
- Registration claims mapping: `emailaddress1=email,firstname=given_name,lastname=family_name`
- Login claims mapping: `firstname=given_name,lastname=family_name` (no email)
- Contact mapping with email: **On** · Use token lifetime: **Off** → Save
- Exactly **one** External ID provider listed.

Then **Security → Site visibility → Public**, and admin center → Power Pages sites → site → **Restart**.

### Step 7 – Access model
1. **Web role:** Security → Web roles → New: `Portal External User` (Authenticated/Anonymous users role off).
2. **Lookup:** Tables → *Access Requests* → new column **Portal Contact** (Lookup → Contact).
3. **Table permission:** `Access Requests - Own records` · table *Access Requests* · access type **Contact access** · relationship *Portal Contact* · Read (+Write if needed) · role `Portal External User`.
4. **Page permission:** record page → Page settings → Permissions → untick *available to everyone* → tick `Portal External User`.
5. **IDs for the flow:** Power Pages Management → Web Roles → the role → copy the **web role ID** from the URL (after `id=`) and the **Dataverse URL**.

### Step 8 – Build the provisioning flow
Instant cloud flow *Provision portal user* in the site's environment (**Premium**). Full detail in [`docs/provisioning-flow.md`](docs/provisioning-flow.md):

| # | Action | Settings |
|---|---|---|
| 1 | **Trigger:** Dataverse → *When a row is selected* | Table: Access Requests |
| 2 | Dataverse → *Get a row by ID* → `Get_Record` | Row ID: trigger's row ID |
| 3 | *Initialize variable* ×5 | `Email` = `toLower(trim(outputs('Get_Record')?['body/cr123_requesteremail']))`, `TenantDomain`, `ExternalTenantId`, `ClientId`, `ContactId` (empty) |
| 4 | Azure Key Vault → *Get secret* → `Get_Secret` | `externalid-provisioning-secret` · **Secure outputs On** |
| 5 | HTTP GET → `Check_User` | URI below; auth: Active Directory OAuth, authority `https://login.microsoftonline.com`, tenant = ExternalTenantId, audience `https://graph.microsoft.com`, client ID + secret |
| 6 | Condition `length(body('Check_User')?['value'])` = 0 | True → HTTP POST `Create_User` (body below, **Secure inputs On**) |
| 7 | Dataverse → *List rows* → `Find_Contact` | Contacts, filter `emailaddress1 eq '@{variables('Email')}' and statecode eq 0`, row count 1 |
| 8 | Condition: contact found? | True: set ContactId from the result · False: *Add a new row* (Contact) → set ContactId |
| 9 | Dataverse → *Update a row* | Access Requests, Portal Contact = `contacts(@{variables('ContactId')})` |
| 10 | Dataverse → *Relate rows* | Contact → *Web Roles* → `<dataverse-url>/api/data/v9.2/mspp_webroles(<WEB-ROLE-ID>)` (`adx_webroles` on standard data model) · Run after: also **has failed** (already related = error) |
| 11 | Outlook → *Send an email from a shared mailbox (V2)* | Link to the record + first-sign-in steps |

`Check_User` URI (expression):
```text
concat('https://graph.microsoft.com/v1.0/users?$select=id&$filter=', encodeUriComponent(concat('identities/any(c:c/issuerAssignedId eq ''', variables('Email'), ''' and c/issuer eq ''', variables('TenantDomain'), ''')')))
```
`Create_User` body (POST `https://graph.microsoft.com/v1.0/users`):
```json
{
  "accountEnabled": true,
  "displayName": "@{outputs('Get_Record')?['body/cr123_requesterfirstname']} @{outputs('Get_Record')?['body/cr123_requesterlastname']}",
  "givenName": "@{outputs('Get_Record')?['body/cr123_requesterfirstname']}",
  "surname": "@{outputs('Get_Record')?['body/cr123_requesterlastname']}",
  "mail": "@{variables('Email')}",
  "identities": [ { "signInType": "emailAddress", "issuer": "@{variables('TenantDomain')}", "issuerAssignedId": "@{variables('Email')}" } ],
  "passwordProfile": { "password": "@{concat(guid(), 'Aa1!')}", "forceChangePasswordNextSignIn": false },
  "passwordPolicies": "DisablePasswordExpiration"
}
```
The random password is never sent to anyone; the person sets their own with **Forgot password?**.

### Step 9 – Clean up earlier tests
1. Power Pages Management → **Invitations**: deactivate open test invitations.
2. Contacts: fix wrong emails, delete wrong *External Identities* rows, remove web roles from test contacts.
3. External tenant → Users: delete test accounts.
4. Browse to `/_services/about` on the site → **Clear cache**.

---

## 5. Validation & testing
Incognito, **new window per test** ([`docs/test-plan.md`](docs/test-plan.md)):

| # | Do | Expected |
|---|---|---|
| 1 | Open the portal → Sign in | External ID page, **no** "Create one" link |
| 2 | Run *Provision portal user* on a record with a new personal email | All flow steps green |
| 3 | External tenant → Users | New user; Identities shows the email |
| 4 | Power Pages Management → Contacts | One contact; record's Portal Contact set; web role assigned |
| 5 | Email link → Sign in → email → Forgot password? → code → password → MFA | Lands on the record |
| 6 | Contact → Related → External Identities | One link; no duplicate contact |
| 7 | Open another record's URL (change the id) | Access denied |
| 8 | Try an email that was never provisioned | Can't sign in, can't create an account |
| 9 | Run the flow again for the same email on a second record | No new user, no new contact; both records visible |
| 10 | Sign out, sign in again | Password → MFA → portal |

Also check from an **anonymous** browser that the record page and the table's Web API/list pages return nothing.

## 6. Operations
Full procedures in [`docs/operations.md`](docs/operations.md).

| Task | How |
|---|---|
| Give access | Run *Provision portal user* on the record |
| Look up a person | `.\scripts\Get-ExternalUser.ps1 -Email person@example.com -TenantDomain contosoexternal.onmicrosoft.com` (Graph scopes `User.Read.All`, `AuditLog.Read.All`) |
| Block | External tenant → user → *Account enabled* = No; remove the web role from the contact |
| Password problems | The person uses **Forgot password?**; no admin reset needed |
| Secret renewal | Re-run `New-ProvisioningAppRegistration.ps1` logic or add a new secret, update Key Vault under the same name |

## 7. Rollback
- Turn sign-up back on (only if you return to open registration): `.\scripts\Set-ExternalIdSignUp.ps1 -PortalAppId <id> -Allow`.
- Remove the web role from contacts / disable users in the external tenant.
- Put the site settings back to the values you recorded in [Step 5](#step-5--power-pages-site-settings-main-tenant).

## 8. Findings & exceptions
| # | Item | Handling |
|---|---|---|
| F1 | Earlier tests left open **invitations** and contacts with wrong emails | Clean-up step: deactivate invitations, fix contacts, delete their External Identity links, delete test users, clear the portal cache |
| F2 | Two External ID identity providers configured during testing | Keep exactly one; delete leftovers |
| F3 | Login claims mapping overwrote the contact email | Remove `emailaddress1=email` from **login** mapping (keep it for registration) |
| F4 | Web role relationship name differs between site data models | Enhanced data model: `mspp_webroles`; standard: `adx_webroles` |
| F5 | HTTP action is premium | Flow owner needs Power Automate Premium |

## 9. Lessons learned
1. Disable sign-up **at the identity provider**, not just by hiding the link. The page can be reached directly.
2. Make provisioning **idempotent**: check the user, check the contact, then create. Re-running must be harmless.
3. Test every case in a **new incognito window**; portal and Entra sessions hide mistakes.
4. Keep the Graph secret in Key Vault and set a renewal reminder the day you create it.

---

## Symptoms and error messages this guide helps with

If you searched for one of these, you're in the right place:

- **Invite-only Power Pages site with Microsoft Entra External ID**: Sign-up disabled, users pre-provisioned.
- **Disable self-service sign-up in Power Pages with External ID**: Configuration.
- **Create External ID users from Dataverse with Power Automate and Microsoft Graph**: Provisioning flow.
- **Power Pages user signs in but isn't linked to a contact**: Contact matching and claims.

## References
**Entra External ID**
- [Microsoft Entra External ID overview](https://learn.microsoft.com/entra/external-id/external-identities-overview)
- [Create a sign-up and sign-in user flow for customers](https://learn.microsoft.com/entra/external-id/customers/how-to-user-flow-sign-up-sign-in-customers)
- [Enable self-service password reset for customers](https://learn.microsoft.com/entra/external-id/customers/how-to-enable-password-reset-customers)
- [externalUsersSelfServiceSignUpEventsFlow (Graph)](https://learn.microsoft.com/graph/api/resources/externalusersselfservicesignupeventsflow)
- [Create user (Graph)](https://learn.microsoft.com/graph/api/user-post-users)
- [objectIdentity resource (identities on users)](https://learn.microsoft.com/graph/api/resources/objectidentity)

**Power Pages**
- [Set up Microsoft Entra External ID with Power Pages](https://learn.microsoft.com/power-pages/security/authentication/entra-external-id)
- [Authentication site settings](https://learn.microsoft.com/power-pages/security/authentication/configure-site)
- [Web roles](https://learn.microsoft.com/power-pages/security/create-web-roles)
- [Table permissions](https://learn.microsoft.com/power-pages/security/table-permissions)
- [Page permissions](https://learn.microsoft.com/power-pages/security/page-security)

**Power Automate and Key Vault**
- [HTTP action with Microsoft Entra OAuth authentication](https://learn.microsoft.com/azure/connectors/connectors-native-http)
- [Manage sensitive input like passwords (secure inputs/outputs)](https://learn.microsoft.com/power-automate/how-tos-use-sensitive-input)
- [Azure Key Vault connector](https://learn.microsoft.com/connectors/keyvault/)
