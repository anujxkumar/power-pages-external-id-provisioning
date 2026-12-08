# Test plan (incognito, new window per test)

| # | Do | Expected | Pass |
|---|---|---|---|
| 1 | Open the portal → Sign in | External ID page, **no** "Create one" link | ☐ |
| 2 | Run *Provision portal user* on a record with a new personal email | All flow steps green | ☐ |
| 3 | External tenant → Users | New user; Identities shows the email | ☐ |
| 4 | Power Pages Management → Contacts | One contact; record's Portal Contact set; web role assigned | ☐ |
| 5 | Email link → Sign in → email → Forgot password? → code → password → MFA | Lands on the record | ☐ |
| 6 | Contact → Related → External Identities | One link; no duplicate contact | ☐ |
| 7 | Open another record's URL (change the id) | Access denied | ☐ |
| 8 | Try an email that was never provisioned | Can't sign in, can't create an account | ☐ |
| 9 | Run the flow again for the same email on a second record | No new user, no new contact; both records visible | ☐ |
| 10 | Sign out, sign in again | Password → MFA → portal | ☐ |

Also test from an **anonymous** browser that the record page and the table's Web API/list pages return nothing.
