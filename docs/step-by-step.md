# Build step by step

| Phase | Where | Time |
|---|---|---|
| 1 | External tenant: forgot password, sign-up off, Graph app | 25 min |
| 2 | Power Pages: site settings and identity provider | 10 min |
| 3 | Access model: web role, lookup, table permission, page permission | 15 min |
| 4 | Provisioning flow ([provisioning-flow.md](provisioning-flow.md)) | 45 min |
| 5 | Clean up earlier tests | 10 min |
| 6 | Test ([test-plan.md](test-plan.md)) | 20 min |

Replace every `cr123_...` with your real logical names (Tables → table → Columns → Logical name).

## Phase 1: External tenant
**Switch to it:** entra.microsoft.com → gear → *Directories + subscriptions* → switch to the external tenant. Check the name top-right.

**1.1 Forgot password**
1. **Entra ID → Authentication methods → Policies → Email OTP** → Enable = On, Target = All users → Save.
2. **Company branding → Default sign-in → Edit → Sign-in form** → *Show self-service password reset* = On → Review + save.

**1.2 Note four values**
| Value | Where |
|---|---|
| Tenant ID | Entra ID → Overview |
| Primary domain (e.g. `contosoexternal.onmicrosoft.com`) | Entra ID → Overview |
| Power Pages app client ID | App registrations → the portal app → Overview |
| User flow name | External Identities → User flows |

**1.3 Turn off sign-up**
Run [`scripts/Set-ExternalIdSignUp.ps1`](../scripts/Set-ExternalIdSignUp.ps1), or in Graph Explorer (signed in to the external tenant, consented to `EventListener.ReadWrite.All`):
~~~http
GET https://graph.microsoft.com/beta/identity/authenticationEventsFlows?$filter=microsoft.graph.externalUsersSelfServiceSignUpEventsFlow/conditions/applications/includeApplications/any(appId:appId/appId eq '<PORTAL-APP-CLIENT-ID>')

PATCH https://graph.microsoft.com/beta/identity/authenticationEventsFlows/<USER-FLOW-ID>
{
  "@odata.type": "#microsoft.graph.externalUsersSelfServiceSignUpEventsFlow",
  "onInteractiveAuthFlowStart": {
    "@odata.type": "#microsoft.graph.onInteractiveAuthFlowStartExternalUsersSelfServiceSignUp",
    "isSignUpAllowed": false
  }
}
~~~
`204 No Content` = done. Check: portal in incognito → Sign in → no "No account? Create one".

**1.4 Graph app for the flow**
Run [`scripts/New-ProvisioningAppRegistration.ps1`](../scripts/New-ProvisioningAppRegistration.ps1) or by hand:
1. App registrations → New registration → `flow-externalid-provisioning`, single tenant → Register. Copy the client ID.
2. API permissions → Microsoft Graph → **Application** → `User.ReadWrite.All` → **Grant admin consent** (green ticks).
3. Certificates & secrets → New client secret (12 months) → copy the **Value**.
4. Key Vault secret `externalid-provisioning-secret`; calendar reminder before expiry.

## Phase 2: Power Pages (main tenant)
**2.1 Site settings** (Power Pages Management app → Site Settings):
| Name | Value |
|---|---|
| `Authentication/Registration/OpenRegistrationEnabled` | true |
| `Authentication/Registration/InvitationEnabled` | false |
| `Authentication/Registration/ExternalLoginEnabled` | true |
| `Authentication/Registration/LocalLoginEnabled` | false |
| `Authentication/Registration/LoginButtonAuthenticationType` | your External ID authority value |

*OpenRegistrationEnabled = true* lets the first External ID sign-in create the portal-side link to the Contact; External ID itself refuses unknown people because sign-up is off.

**2.2 Identity provider** (Design studio → Security → Identity providers → Microsoft Entra External ID → Edit configuration → Additional settings):
- Registration claims mapping: `emailaddress1=email,firstname=given_name,lastname=family_name`
- Login claims mapping: `firstname=given_name,lastname=family_name` (no email)
- Contact mapping with email: **On** · Use token lifetime: **Off** → Save
- Exactly **one** External ID provider listed.

**2.3** Security → Site visibility → Public. Admin center → Power Pages sites → site → **Restart**.

## Phase 3: Access model
1. **Web role:** Security → Web roles → New: `Portal External User` (Authenticated/Anonymous users role off).
2. **Lookup:** Tables → *Access Requests* → New column **Portal Contact** (Lookup → Contact). Copy the logical name.
3. **Table permission:** Name `Access Requests - Own records` · Table *Access Requests* · Access type **Contact access** · Relationship *Portal Contact* · Read (+Write if needed) · Role `Portal External User`.
4. **Page permission:** record page → Page settings → Permissions → untick *available to everyone* → tick `Portal External User`.
5. **IDs:** Power Pages Management → Web Roles → the role → from the URL copy the **web role ID** (after `id=`) and the **Dataverse URL**.

## Phase 4: Flow
See [provisioning-flow.md](provisioning-flow.md).

## Phase 5: Clean up earlier tests
1. Power Pages Management → Invitations: deactivate open test invitations.
2. Contacts: fix wrong emails, delete wrong *External Identities* rows, remove web roles from test contacts.
3. External tenant → Users: delete test accounts.
4. `/_services/about` → **Clear cache**.

## Phase 6: Test
[test-plan.md](test-plan.md).
