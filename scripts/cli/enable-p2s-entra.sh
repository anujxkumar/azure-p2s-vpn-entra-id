#!/usr/bin/env bash
# Add P2S with Microsoft Entra ID auth (OpenVPN) to an existing route-based AZ-SKU VPN gateway.
# Usage: RG=rg-hub-network GW=vpngw-hub TENANT=<TENANT_ID> ./enable-p2s-entra.sh
set -eo pipefail
for v in RG GW TENANT; do
  if [ -z "$(printenv $v)" ]; then echo "Set $v first"; exit 1; fi
done
POOL=172.16.201.0/24
AUDIENCE=c632b3df-fb67-4d84-bdcf-b95ad541b5c8   # Microsoft-registered Azure VPN Client (Azure Public)

az network vnet-gateway update -g "$RG" -n "$GW" \
  --address-prefixes "$POOL" \
  --client-protocol OpenVPN \
  --vpn-auth-type AAD \
  --aad-tenant "https://login.microsoftonline.com/$TENANT" \
  --aad-issuer "https://sts.windows.net/$TENANT/" \
  --aad-audience "$AUDIENCE" -o none

echo "Client profile package URL:"
az network vnet-gateway vpn-client generate -g "$RG" -n "$GW" -o tsv
