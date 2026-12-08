# Power Pages and Entra External ID: commands

## Turn off self-service sign-up on an External ID user flow (removes "No account? Create one")
Graph Explorer, signed in as an admin of the **external** tenant, consent **EventListener.ReadWrite.All**.
Applies to every app on that user flow, so invited users must then be created by the provisioning flow.

1. Find the flow id:
```http
GET https://graph.microsoft.com/beta/identity/authenticationEventsFlows
```
2. Turn sign-up off (answer: **204 No Content**):
```http
PATCH https://graph.microsoft.com/beta/identity/authenticationEventsFlows/<flow id>
Content-Type: application/json

{
  "@odata.type": "#microsoft.graph.externalUsersSelfServiceSignUpEventsFlow",
  "onInteractiveAuthFlowStart": {
    "@odata.type": "#microsoft.graph.onInteractiveAuthFlowStartExternalUsersSelfServiceSignUp",
    "isSignUpAllowed": false
  }
}
```
Set `"isSignUpAllowed": true` to turn it back on.

## Invitation-only site settings (Power Pages Management app > Site Settings)
| Site setting | Value |
|---|---|
| Authentication/Registration/OpenRegistrationEnabled | false |
| Authentication/Registration/InvitationEnabled | true |
| Authentication/Registration/LocalLoginEnabled | false |
| Authentication/Registration/AzureADLoginEnabled | false |
| Authentication/ApplicationCookie/ExpireTimeSpan (PHI sites) | 00:15:00 |

Keep exactly one active LoginClaimsMapping / RegistrationClaimsMapping per identity provider.
