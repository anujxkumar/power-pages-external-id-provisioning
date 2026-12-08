<#
.SYNOPSIS
  Show, disable or enable self-service sign-up on the External ID user flow used by a Power Pages app.
.NOTES
  Connect to the EXTERNAL tenant:
    Connect-MgGraph -TenantId <external-tenant-id> -Scopes 'EventListener.ReadWrite.All'
  Uses the beta authenticationEventsFlows API.
.EXAMPLE
  .\Set-ExternalIdSignUp.ps1 -PortalAppId <client-id> -Show
  .\Set-ExternalIdSignUp.ps1 -PortalAppId <client-id> -Disable
  .\Set-ExternalIdSignUp.ps1 -PortalAppId <client-id> -Allow
#>
[CmdletBinding(SupportsShouldProcess, DefaultParameterSetName = 'Show')]
param(
    [Parameter(Mandatory)] [guid] $PortalAppId,
    [Parameter(ParameterSetName = 'Show')]    [switch] $Show,
    [Parameter(ParameterSetName = 'Disable')] [switch] $Disable,
    [Parameter(ParameterSetName = 'Allow')]   [switch] $Allow
)
$base   = 'https://graph.microsoft.com/beta/identity/authenticationEventsFlows'
$filter = "microsoft.graph.externalUsersSelfServiceSignUpEventsFlow/conditions/applications/includeApplications/any(appId:appId/appId eq '{0}')" -f $PortalAppId
$flows  = (Invoke-MgGraphRequest -Method GET -Uri ($base + '?$filter=' + [uri]::EscapeDataString($filter))).value
if (-not $flows) { throw "No External ID user flow includes app $PortalAppId." }

foreach ($f in $flows) {
    $allowed = $f.onInteractiveAuthFlowStart.isSignUpAllowed
    "User flow: $($f.displayName)  id: $($f.id)  sign-up allowed: $allowed"
    if ($Show) { continue }
    $target = [bool]$Allow
    if ($allowed -eq $target) { "  already $target"; continue }
    $body = @{
        '@odata.type' = '#microsoft.graph.externalUsersSelfServiceSignUpEventsFlow'
        onInteractiveAuthFlowStart = @{
            '@odata.type'   = '#microsoft.graph.onInteractiveAuthFlowStartExternalUsersSelfServiceSignUp'
            isSignUpAllowed = $target
        }
    }
    if ($PSCmdlet.ShouldProcess($f.displayName, "isSignUpAllowed = $target")) {
        Invoke-MgGraphRequest -Method PATCH -Uri "$base/$($f.id)" -Body ($body | ConvertTo-Json -Depth 5) -ContentType 'application/json'
        "  set isSignUpAllowed = $target. Check the portal sign-in page in an incognito window."
    }
}
