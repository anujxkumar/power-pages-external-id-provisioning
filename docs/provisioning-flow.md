# Provisioning flow: "Provision portal user"

Instant cloud flow in the site's environment. **Premium** (HTTP action).

| # | Action | Settings |
|---|---|---|
| 1 | **Trigger:** Dataverse → *When a row is selected* | Table: Access Requests |
| 2 | Dataverse → *Get a row by ID* → rename `Get_Record` | Row ID: trigger's row ID |
| 3 | *Initialize variable* ×5 | see table below |
| 4 | Azure Key Vault → *Get secret* → `Get_Secret` | `externalid-provisioning-secret` · Settings → **Secure outputs On** |
| 5 | HTTP → `Check_User` (GET) | URI + auth below |
| 6 | Condition: `length(body('Check_User')?['value'])` = 0 | True → `Create_User` |
| 7 | Dataverse → *List rows* → `Find_Contact` | Contacts, filter below, row count 1 |
| 8 | Condition: `length(outputs('Find_Contact')?['body/value'])` > 0 | True: set ContactId from the result · False: *Add a new row* (Contact) → set ContactId |
| 9 | Dataverse → *Update a row* | Access Requests, row = trigger row, Portal Contact = `contacts(@{variables('ContactId')})` |
| 10 | Dataverse → *Relate rows* | Contacts / ContactId / relationship *Web Roles* / `<dataverse-url>/api/data/v9.2/mspp_webroles(<WEB-ROLE-ID>)` (`adx_webroles` on older sites) · Run after: also **has failed** (already related = error) |
| 11 | Office 365 Outlook → *Send an email from a shared mailbox (V2)* | Body below |

## Variables
| Name | Type | Value |
|---|---|---|
| Email | String | `toLower(trim(outputs('Get_Record')?['body/cr123_requesteremail']))` |
| TenantDomain | String | external tenant primary domain |
| ExternalTenantId | String | external tenant ID |
| ClientId | String | `flow-externalid-provisioning` client ID |
| ContactId | String | (empty) |

## Check_User
URI (expression):
~~~text
concat('https://graph.microsoft.com/v1.0/users?$select=id&$filter=', encodeUriComponent(concat('identities/any(c:c/issuerAssignedId eq ''', variables('Email'), ''' and c/issuer eq ''', variables('TenantDomain'), ''')')))
~~~
Authentication: **Active Directory OAuth** · Authority `https://login.microsoftonline.com` · Tenant = ExternalTenantId · Audience `https://graph.microsoft.com` · Client ID = ClientId · Credential type Secret · Secret = `Get_Secret` value.

## Create_User (POST `https://graph.microsoft.com/v1.0/users`, same auth, **Secure inputs On**)
~~~json
{
  "accountEnabled": true,
  "displayName": "@{outputs('Get_Record')?['body/cr123_requesterfirstname']} @{outputs('Get_Record')?['body/cr123_requesterlastname']}",
  "givenName": "@{outputs('Get_Record')?['body/cr123_requesterfirstname']}",
  "surname": "@{outputs('Get_Record')?['body/cr123_requesterlastname']}",
  "mail": "@{variables('Email')}",
  "identities": [
    { "signInType": "emailAddress", "issuer": "@{variables('TenantDomain')}", "issuerAssignedId": "@{variables('Email')}" }
  ],
  "passwordProfile": { "password": "@{concat(guid(), 'Aa1!')}", "forceChangePasswordNextSignIn": false },
  "passwordPolicies": "DisablePasswordExpiration"
}
~~~
The random password is never sent to anyone; the person sets their own with **Forgot password?**.

## Find_Contact filter
~~~text
emailaddress1 eq '@{variables('Email')}' and statecode eq 0
~~~

## Email body (HTML)
~~~html
<p>Hello,</p>
<p>You now have access to your record on the portal:</p>
<p><a href="https://<your-site>/request/?id=@{triggerOutputs()?['body/cr123_accessrequestid']}">Open your record</a></p>
<p><b>First time signing in?</b></p>
<ol>
  <li>Select <b>Sign in</b> and enter <b>@{variables('Email')}</b>.</li>
  <li>Select <b>Forgot password?</b> and enter the code sent to this email.</li>
  <li>Choose a password and set up your verification method.</li>
</ol>
~~~
