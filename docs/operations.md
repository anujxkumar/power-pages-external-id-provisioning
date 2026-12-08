# Operations

| Task | Steps |
|---|---|
| Give a new person access | Open the record → **Flow → Provision portal user** |
| Block a person | External tenant → Users → user → **Account enabled = No**; remove the web role (or deactivate the contact) |
| Unblock | Re-add the role / reactivate the contact; Account enabled = Yes; clear the portal cache |
| Forgotten password | They use **Forgot password?** on the sign-in page |
| Renew the flow secret | Before expiry: new secret → update Key Vault → test the flow → delete the old secret |
| Person changed email | Update the Contact email, then update the user's identity (Graph PATCH on `identities`) or create a new user and remove the old |

## Troubleshooting
| Symptom | Check |
|---|---|
| "Create one" link is back | `Set-ExternalIdSignUp.ps1 -Show`; the user flow may have been recreated / app added to another flow |
| Person signs in but sees "Access denied" | Contact has the web role? Record's Portal Contact = that contact? Table permission relationship correct? Clear cache |
| Duplicate contacts | Login claims mapping includes email, or *Contact mapping with email* is off |
| Flow fails at Check_User with 401/403 | Secret expired; admin consent missing; wrong tenant ID (must be the **external** tenant) |
| Flow fails at Relate rows | Already related (expected on re-runs: run-after "has failed" handles it) or wrong entity set name for web roles |
| Diagnostics | External tenant → **Sign-in logs** (filter by user); Power Pages → enable diagnostic logging to Blob for portal errors |
