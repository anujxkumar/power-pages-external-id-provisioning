<#
.SYNOPSIS
  Create the app registration the provisioning flow uses (Graph User.ReadWrite.All, application) in the external
  tenant, grant admin consent, create a secret and store it in Key Vault (never printed).
.NOTES
  Connect-MgGraph -TenantId <external-tenant-id> -Scopes 'Application.ReadWrite.All','AppRoleAssignment.ReadWrite.All'
  Connect-AzAccount (to the subscription that holds the Key Vault; you need Key Vault Secrets Officer)
.EXAMPLE
  .\New-ProvisioningAppRegistration.ps1 -VaultName kv-portal -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string] $DisplayName = 'flow-externalid-provisioning',
    [Parameter(Mandatory)] [string] $VaultName,
    [string] $SecretName = 'externalid-provisioning-secret',
    [int] $Months = 12
)
$graphAppId = '00000003-0000-0000-c000-000000000000'
$graphSp = Get-MgServicePrincipal -Filter "appId eq '$graphAppId'"
$role = $graphSp.AppRoles | Where-Object { $_.Value -eq 'User.ReadWrite.All' -and $_.AllowedMemberTypes -contains 'Application' }

if (Get-MgApplication -Filter "displayName eq '$DisplayName'") { throw "An app named $DisplayName already exists." }
if (-not $PSCmdlet.ShouldProcess($DisplayName, 'Create app + consent + secret')) { return }

$app = New-MgApplication -DisplayName $DisplayName -SignInAudience AzureADMyOrg -RequiredResourceAccess @(
    @{ ResourceAppId = $graphAppId; ResourceAccess = @(@{ Id = $role.Id; Type = 'Role' }) }
)
$sp = New-MgServicePrincipal -AppId $app.AppId
New-MgServicePrincipalAppRoleAssignment -ServicePrincipalId $sp.Id -PrincipalId $sp.Id -ResourceId $graphSp.Id -AppRoleId $role.Id | Out-Null

$end = (Get-Date).AddMonths($Months)
$newCred = Add-MgApplicationPassword -ApplicationId $app.Id -PasswordCredential @{ DisplayName = 'power-automate'; EndDateTime = $end }
$sec = ConvertTo-SecureString $newCred.SecretText -AsPlainText -Force
Set-AzKeyVaultSecret -VaultName $VaultName -Name $SecretName -SecretValue $sec -Expires $end -ContentType "client secret for $($app.AppId)" | Out-Null
$newCred = $null; $sec = $null

[pscustomobject]@{ App = $DisplayName; ClientId = $app.AppId; SecretInVault = "$VaultName/$SecretName"; Expires = $end }
'Put the ClientId in the flow variable; set a reminder to rotate before the expiry date.'
