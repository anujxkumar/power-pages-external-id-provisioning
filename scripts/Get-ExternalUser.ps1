<#
.SYNOPSIS
  Find an External ID user by sign-in email (identities) and show state, identities and last sign-in.
.NOTES
  Connect-MgGraph -TenantId <external-tenant-id> -Scopes 'User.Read.All','AuditLog.Read.All'
.EXAMPLE
  .\Get-ExternalUser.ps1 -Email person@example.com -TenantDomain contosoexternal.onmicrosoft.com
#>
param(
    [Parameter(Mandatory)] [string] $Email,
    [Parameter(Mandatory)] [string] $TenantDomain
)
$e = $Email.Trim().ToLower().Replace("'", "''")
$filter = "identities/any(c:c/issuerAssignedId eq '$e' and c/issuer eq '$TenantDomain')"
$uri = 'https://graph.microsoft.com/v1.0/users?$select=id,displayName,mail,accountEnabled,createdDateTime,identities,signInActivity&$filter=' + [uri]::EscapeDataString($filter)
$r = Invoke-MgGraphRequest -Method GET -Uri $uri
if (-not $r.value) { "No external user with sign-in email $Email."; return }
foreach ($u in $r.value) {
    [pscustomobject]@{
        DisplayName    = $u.displayName
        Id             = $u.id
        Enabled        = $u.accountEnabled
        Created        = $u.createdDateTime
        LastSignIn     = $u.signInActivity.lastSignInDateTime
        Identities     = ($u.identities | ForEach-Object { "$($_.signInType):$($_.issuerAssignedId)" }) -join '; '
    }
}
if ($r.value.Count -gt 1) { Write-Warning 'More than one user matches. Clean up the duplicate before the person signs in again.' }
