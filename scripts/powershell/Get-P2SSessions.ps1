<#
.SYNOPSIS
  List active point-to-site sessions on a VPN gateway (user, client IP, connected time, bytes).

.EXAMPLE
  .\Get-P2SSessions.ps1 -ResourceGroup rg-hub-network -GatewayName vpngw-hub
#>
param(
    [Parameter(Mandatory)] [string] $ResourceGroup,
    [Parameter(Mandatory)] [string] $GatewayName
)
Get-AzVirtualNetworkGatewayVpnClientConnectionHealth -ResourceGroupName $ResourceGroup -VirtualNetworkGatewayName $GatewayName |
    Select-Object VpnUserName, PublicIpAddress, PrivateIpAddress, VpnConnectionDuration,
        @{n='InMB';e={[math]::Round($_.IngressBytesTransferred/1MB,1)}},
        @{n='OutMB';e={[math]::Round($_.EgressBytesTransferred/1MB,1)}} |
    Sort-Object VpnUserName | Format-Table -AutoSize
