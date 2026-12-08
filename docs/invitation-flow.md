# External ID Provisioning – Power Pages account + invitation (Contoso guide)

When staff create a contact in the Power Pages Management app (or change its email or Portal site), the flow
**External ID - Create account for contact**:

1. creates the person's account in the **Entra External ID** tenant (if it does not exist yet), and
2. if a **Portal site** is selected on the contact and the contact is not yet linked or invited for that site, creates a
   single-use **Power Pages invitation** and emails the person an **Accept your invitation** link.

Open registration stays **off** – only invited contacts can join a site. Web roles are assigned by staff as today.

Solution file: `ExternalIdProvisioning_1_0_0_1_unmanaged.zip` (unmanaged, version 1.0.0.1). It contains **no environment
variable values and no secret** (removed before delivery). Validated with Dataverse *StageSolution*: Passed, no missing
dependencies.

## What is in the solution

| Component | Name | Notes |
| --- | --- | --- |
| Cloud flow | External ID - Create account for contact | Trigger: contact added or `emailaddress1` / Portal site changed (email not empty) |
| Column (Contact) | `new_PortalSiteId` – Portal site (lookup to Power Pages site) | Only this column + its relationship; the Contact table itself is not changed |
| Relationship | `new_powerpagesite_contact_portalsite` | |
| Environment variables | `new_ExtIdTenantId`, `new_ExtIdTenantDomain`, `new_ExtIdClientId`, `new_ExtIdClientSecret`, `new_ExtIdMailFrom`, `new_ExtIdInviteExpiryDays` (default 30) | Values entered at import |
| Connection references | `new_ExtIdProvDataverse` (Dataverse), `new_ExtIdProvOutlook` (Office 365 Outlook) | Mapped at import |

Publisher prefix: `new`. If the organisation's ALM requires its own publisher, import into Dev, add the components to a solution
under the Contoso publisher and export from there.

## Prerequisites (per environment)

| # | Item |
| --- | --- |
| 1 | **External ID tenant app registration** (one per External ID tenant): Microsoft Graph **application** permission `User.ReadWrite.All` with admin consent, and a client secret. (It can be the same app the inactive-account Logic Apps use.) |
| 2 | **Sending mailbox** for invitations (shared mailbox recommended) and an Outlook connection whose account has *Send As* on it. Leave `new_ExtIdMailFrom` empty to send as the connection's own account. |
| 3 | **Power Pages site settings** on every site that uses invitations (Portal Management → Site Settings):<br>• `Authentication/Registration/OpenRegistrationEnabled` = **false**<br>• `Authentication/Registration/InvitationEnabled` = **true**<br>• exactly **one** active `LoginClaimsMapping` / `RegistrationClaimsMapping` per provider (duplicates cause random results)<br>• External ID user flow: **sign-up disabled** |
| 4 | **Enhanced data model / Enhanced authorization (preview) = OFF** on every site (Power Pages admin center → site → Edit). With it on, invitation redemption fails with a missing `prvCreateActivity` error. |
| 5 | Staff who create contacts need read access to Power Pages sites (to pick the Portal site). |

## Import (per environment, 10 minutes)

1. make.powerapps.com → target environment → **Solutions → Import solution** → `ExternalIdProvisioning_1_0_0_1_unmanaged.zip` → Next.
2. **Connections**: pick (or create) a Dataverse connection and an Office 365 Outlook connection (service account).
3. **Environment variables**:

| Variable | Value |
| --- | --- |
| External ID - Tenant Id | External ID tenant ID (GUID) |
| External ID - Tenant Domain | e.g. `<tenant>.onmicrosoft.com` (the External ID tenant's initial domain) |
| External ID - Client Id | App (client) ID from prerequisite 1 |
| External ID - Client Secret | Client secret value (store and rotate per Contoso policy) |
| External ID - Invitation email sender | Shared mailbox address, or empty |
| External ID - Invitation expiry (days) | 30 (default) |

4. **Import**. Then Solutions → External ID Provisioning → Cloud flows → the flow → **Turn on** (if it is off).
   If values are changed later through the API rather than the UI, turn the flow **off and on** once so its trigger re-registers.
5. **Add the Portal site column to the contact form** (forms are not in the solution): Contact table → Forms → the form staff
   use (e.g. *Portal Contact*) → add **Portal site** below Email → Save and **Publish**.

For DevOps: import into Dev as above, commit the solution, let the pipeline build the managed solution; set the
environment variable values and connection references per environment in the deployment settings file.

## How staff use it

1. Create the contact (first name, last name, **email**) and select the **Portal site** the person should access → Save.
2. Within about a minute the person receives **"Your invitation to <site name>"** with an **Accept your invitation** button.
3. The person opens the link (code pre-filled), ticks **I have an existing account**, selects **Register**, signs in with
   the invited email; first time: **Forgot password?** → email code → choose a password.
4. Staff assign web roles as usual.

| Situation | What happens |
| --- | --- |
| Contact without Portal site | External ID account is created; no invitation. Select the site later → invitation is sent then. |
| Same person, second site | Change Portal site to the other site → a new invitation for that site (if not already linked/invited there). |
| Email changed before the invitation is used | A new External ID account is created for the new email and a new invitation is sent only if none is open for that site; revoke the old invitation in Portal Management if needed. |
| Contact already linked to the site | No invitation (nothing to do). |
| External ID account already exists | Not recreated; only the invitation step runs. |

## Test (5 minutes)

1. Create a test contact with a mailbox you can read and a Portal site → Save.
2. Flow run history: all steps green; External ID tenant → Users shows the new user; Portal Management → Invitations shows
   one invitation (type Single, max redemptions 1, expiry +30 days).
3. Open the email → redeem as described → the contact is linked (Contact → External Identities) and the invitation shows redeemed.
4. Negative: save the same contact again → no second invitation.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| No email | Portal site empty; flow off; Outlook connection lacks Send As on the sender; contact already linked or invited |
| Check_user / Create_user 401/403 | Client ID/secret/tenant ID values; `User.ReadWrite.All` admin consent |
| "Invitation code required" after sign-in | The person did not open the invitation link; resend by clearing and re-selecting Portal site, or create an invitation manually |
| Error after redeeming (`prvCreateActivity`) | Enhanced authorization (preview) is on for the site → turn it off |
| Random sign-in behaviour | Duplicate claims-mapping site settings → keep one active |
