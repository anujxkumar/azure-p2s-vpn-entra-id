<#
.SYNOPSIS
  Add point-to-site VPN with Microsoft Entra ID authentication (OpenVPN) to an existing route-based VPN gateway,
  then generate the client profile package URL.

.NOTES
  Requires Az.Network. The gateway must be a route-based AZ SKU (VpnGw1AZ+), not Basic.
  Uses the Microsoft-registered Azure VPN Client audience by default.

.EXAMPLE
  .\Enable-P2SEntra.ps1 -ResourceGroup rg-hub-network -GatewayName vpngw-hub -TenantId <TENANT_ID>
  .\Enable-P2SEntra.ps1 -ResourceGroup rg-hub-network -GatewayName vpngw-hub -TenantId <TENANT_ID> -AudienceId <CUSTOM_APP_ID>
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $ResourceGroup,
    [Parameter(Mandatory)] [string] $GatewayName,
    [Parameter(Mandatory)] [string] $TenantId,
    [string] $ClientPool = '172.16.201.0/24',
    [string] $AudienceId = 'c632b3df-fb67-4d84-bdcf-b95ad541b5c8'   # Microsoft-registered Azure VPN Client (Azure Public)
)
$ErrorActionPreference = 'Stop'

$gw = Get-AzVirtualNetworkGateway -Name $GatewayName -ResourceGroupName $ResourceGroup
if ($gw.Sku.Name -eq 'Basic') { throw 'Basic SKU does not support OpenVPN / Entra ID authentication.' }

$params = @{
    VirtualNetworkGateway = $gw
    VpnClientAddressPool  = $ClientPool
    VpnClientProtocol     = 'OpenVPN'
    VpnAuthenticationType = 'AAD'
    AadTenantUri          = "https://login.microsoftonline.com/$TenantId"
    AadIssuerUri          = "https://sts.windows.net/$TenantId/"
    AadAudienceId         = $AudienceId
}
Write-Host 'Updating gateway P2S configuration (5-15 minutes)...' -ForegroundColor Cyan
Set-AzVirtualNetworkGateway @params | Out-Null

$pkg = New-AzVpnClientConfiguration -ResourceGroupName $ResourceGroup -Name $GatewayName -AuthenticationMethod 'EapTls'
Write-Host 'Client profile package (download, then use AzureVPN\azurevpnconfig.xml):' -ForegroundColor Green
$pkg.VpnProfileSASUrl
