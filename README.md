# Azure Point-to-Site (client) VPN with Microsoft Entra ID authentication

> **Use this when:** remote users need secure access to Azure VNets (and to on-prem through the same gateway) with their work account, MFA and Conditional Access, and without managing certificates.
> **Platforms:** Azure VPN Gateway (AZ SKUs), OpenVPN protocol, Azure VPN Client (Windows 11 / macOS), Microsoft Entra ID, Intune  ·  **Effort:** 3–6 h + pilot  ·  **Risk:** Low–Medium

> [!NOTE]
> **In plain words:** This lets staff working from home connect securely to company systems in Azure (and to the office through the same link) by signing in with their normal work account and MFA. There are no certificates to hand out and renew: the VPN checks the person, not a file on their laptop.
>
> **Who it helps:** Small and mid-size teams that need simple, secure remote access.  
> **What you end up with:** A working remote-access VPN, limited to the right people, with sign-in rules you control.  
> **Real-world size:** 3–6 hours plus a pilot. Low to medium risk.

**At a glance**

```mermaid
flowchart LR
  U["Remote user<br/>Azure VPN Client"] -- "Entra ID sign-in<br/>+ MFA" --> GW["VPN gateway<br/>point-to-site"]
  E["Entra ID<br/>Conditional Access"] -.-> U
  GW --> HUB["Azure VNet"]
  HUB --> SP["Peered spokes"]
  HUB -. "S2S" .-> OP["On-prem"]
```

| Method | Path |
|---|---|
| Azure PowerShell | [`scripts/powershell/Enable-P2SEntra.ps1`](scripts/powershell/Enable-P2SEntra.ps1) |
| Azure CLI | [`scripts/cli/enable-p2s-entra.sh`](scripts/cli/enable-p2s-entra.sh) |
| Terraform | [`terraform/`](terraform/) |
| Client rollout (Intune / manual) | [`client/`](client/) |

---

## Contents
- [1. Overview & scope](#1-overview--scope)
- [2. Review / discovery](#2-review--discovery)
- [3. Planning](#3-planning)
- [4. Deployment / configuration](#4-deployment--configuration)
- [5. Validation & testing](#5-validation--testing)
- [6. Rollback](#6-rollback)
- [7. Common pitfalls (from Microsoft documentation)](#7-common-pitfalls-from-microsoft-documentation)
- [8. Lessons learned (apply on every build)](#8-lessons-learned-apply-on-every-build)
- [References](#references)

## 1. Overview & scope

~~~mermaid
flowchart LR
  U["Remote user<br/>Azure VPN Client"] -->|"OpenVPN (TLS 443)<br/>Entra ID sign-in + MFA"| GW["VPN Gateway<br/>client pool 172.16.201.0/24"]
  GW --> VNET["Hub VNet 10.100.0.0/16"]
  VNET --> SPOKE["Spoke VNets (peered)"]
  GW -.->|"S2S (optional)"| OP["On-prem 10.10.0.0/16"]
  ENTRA["Microsoft Entra ID<br/>Conditional Access"] -.-> U
~~~

**In scope:** P2S configuration on an existing or new VPN gateway, Entra ID authentication with the Microsoft-registered Azure VPN Client app, optional user/group restriction (custom audience), Conditional Access/MFA, client profile distribution, routing to spokes and on-prem, validation.
**Out of scope:** certificate or RADIUS authentication (mentioned only as alternatives), Virtual WAN User VPN.

---

## 2. Review / discovery

| Question | Why it matters |
|---|---|
| How many concurrent users? | SKU connection limits (P2S connections per SKU) |
| Client OS mix (Windows, macOS, Linux)? | Entra auth needs the **Azure VPN Client**. The Linux client (preview) retired on 31 August 2026, so Linux users need certificate auth with an OpenVPN client |
| Who should be allowed? Everyone, or specific groups? | All users = Microsoft-registered audience. Specific groups = custom audience app with assignment required |
| MFA / Conditional Access licensing (Entra ID P1)? | Needed to enforce MFA and device compliance |
| What should users reach: Azure only, or also on-prem? | Routes advertised to clients; S2S + P2S on the same gateway |
| Is there an existing gateway? | P2S is added to the existing gateway (no rebuild); Basic SKU doesn't support OpenVPN/Entra |
| Client address pool | Must not overlap VNets, on-prem, or users' home networks (avoid 192.168.0.0/16) |

---

## 3. Planning

### Design decisions
| Decision | Choice | Reason |
|---|---|---|
| Authentication | **Microsoft Entra ID** | MFA + Conditional Access, no certificates to issue or revoke |
| Audience | **Microsoft-registered app** `c632b3df-fb67-4d84-bdcf-b95ad541b5c8` (Azure Public) | No manual app registration or consent. The manually registered Azure VPN app retires on 31 March 2028 |
| Tunnel type | **OpenVPN** only | Entra auth is supported only with OpenVPN |
| Client pool | `172.16.201.0/24` | Unique, room for 250 clients |
| Split tunnel | Default (routes for VNet, peered VNets and on-prem only) | Internet traffic stays local |
| DNS for clients | Add custom DNS servers to the profile if users need private DNS names | Azure VPN Client uses the profile's DNS settings |
| Gateway SKU | VpnGw1AZ or higher | Basic doesn't support OpenVPN |

### Gateway values you'll need
| Field | Value |
|---|---|
| Tenant | `https://login.microsoftonline.com/<TENANT_ID>` |
| Issuer | `https://sts.windows.net/<TENANT_ID>/` (trailing slash required) |
| Audience | `c632b3df-fb67-4d84-bdcf-b95ad541b5c8` (or your custom audience app ID) |

---

## 4. Deployment / configuration

### Phase 1: Gateway prerequisites
1. A route-based VPN gateway on an AZ SKU must exist. To build one, see [azure-s2s-vpn-gateway](https://github.com/anujxkumar/azure-s2s-vpn-gateway) (Phases 1–2).
2. Note the tenant ID: Entra admin center → Overview → Tenant ID.

### Phase 2: Configure point-to-site (portal path)
3. Virtual network gateway → **Point-to-site configuration** → **Configure now**.
4. **Address pool:** `172.16.201.0/24`.
5. **Tunnel type:** OpenVPN (SSL). **Authentication type:** Azure Active Directory / Microsoft Entra ID.
6. Enter the **Tenant**, **Audience** and **Issuer** values from the table above. **Save** (takes 5–15 minutes).
7. Select **Download VPN client** and keep the zip. It contains `AzureVPN/azurevpnconfig.xml`.

Scripted equivalents (run one):

```powershell
# Azure PowerShell: scripts/powershell/Enable-P2SEntra.ps1
Connect-AzAccount
.\scripts\powershell\Enable-P2SEntra.ps1 -ResourceGroup rg-hub-network -GatewayName vgw-hub `
    -TenantId '<tenant-id>' -ClientPool '172.16.201.0/24' -AudienceId 'c632b3df-fb67-4d84-bdcf-b95ad541b5c8'
```
```bash
# Azure CLI: scripts/cli/enable-p2s-entra.sh (edit RG, gateway name, POOL and AUDIENCE at the top)
bash scripts/cli/enable-p2s-entra.sh
```
```bash
# Terraform: terraform/main.tf (variables: subscription_id, tenant_id, resource_group, location,
# gateway_subnet_id, public_ip_id, client_pool, audience)
cd terraform && terraform init && terraform plan -out p2s.tfplan && terraform apply p2s.tfplan
```
Links: [`Enable-P2SEntra.ps1`](scripts/powershell/Enable-P2SEntra.ps1) · [`enable-p2s-entra.sh`](scripts/cli/enable-p2s-entra.sh) · [`terraform/main.tf`](terraform/main.tf)

### Phase 3 (optional): Restrict to specific users/groups
8. Create a **custom audience** app registration, expose an API scope and add the Microsoft-registered client `c632b3df-...` as an authorized client application.
9. On the custom app's enterprise application, set **Assignment required = Yes**, then assign the VPN security group.
10. Change the gateway **Audience** to the custom app's Application (client) ID, and update `<audience>` in the client profile.

### Phase 4: Conditional Access and MFA
11. Entra → Conditional Access → New policy: users = VPN group; target resources = the Azure VPN enterprise application in your tenant (or your custom audience app); grant = require MFA (optionally a compliant device). Start in **Report-only**, then switch it **On**.

### Phase 5: Routing and DNS for clients
12. **Peered spokes:** hub peering with *Allow gateway transit*, spoke peering with *Use remote gateways*. After changing peering, **download the client profile again** so clients get the new routes.
13. **On-prem:** with S2S on the same gateway, P2S clients reach on-prem automatically. Add the P2S pool (`172.16.201.0/24`) to the on-prem firewall's routes and security policies, and to the S2S selectors if they are policy-based.
14. **DNS:** edit `azurevpnconfig.xml` → `<clientconfig><dnsservers><dnsserver>10.100.0.4</dnsserver></dnsservers></clientconfig>` (and `<dnssuffixes>` if needed).

### Phase 6: Client rollout
15. Pilot: 3–5 users import the profile by hand (see [`client/manual-setup.md`](client/manual-setup.md)).
16. Production: deploy the Azure VPN Client and profile with Intune (see [`client/intune-deployment.md`](client/intune-deployment.md)).

---

## 5. Validation & testing
| # | Test | Expected |
|---|---|---|
| 1 | Pilot user connects | Entra sign-in prompt → MFA → Connected |
| 2 | User **not** in the assigned group (custom audience) | Sign-in blocked |
| 3 | `ipconfig /all` | Adapter with an IP from 172.16.201.0/24 |
| 4 | `route print` | Routes for VNet, peered VNets and on-prem only (split tunnel) |
| 5 | RDP or SMB to a VM private IP and to an on-prem server | Works |
| 6 | Name resolution of private names | Works if DNS servers were added to the profile |
| 7 | Gateway → **Point-to-site sessions** (or [`Get-P2SSessions.ps1`](scripts/powershell/Get-P2SSessions.ps1)) | Session listed with username and IP |
| 8 | Entra sign-in logs | Sign-ins to the VPN app show the CA policy applied |

---

## 6. Rollback
- Remove the P2S configuration from the gateway (or switch the authentication type). S2S tunnels are not affected.
- Conditional Access: set the policy to Off if it blocks users unexpectedly.
- Clients: remove the profile with `azurevpn -r <profile name>` or the Intune uninstall assignment.

---

## 7. Common pitfalls (from Microsoft documentation)
| # | Pitfall | Effect | Prevention |
|---|---|---|---|
| P1 | Issuer value without the trailing `/` | Authentication fails | Copy the exact format |
| P2 | Old audience (manually registered app) mixed with the new client | Sign-in errors | Use the Microsoft-registered audience everywhere, or update gateway and profile together |
| P3 | Client pool overlaps home routers (192.168.x.x) | Users can't reach resources | Use a 172.16 or 10.x range |
| P4 | Peered VNets added after users imported their profile | New VNets unreachable | Re-download and redeploy the profile after topology changes |
| P5 | Basic gateway SKU | OpenVPN / Entra not supported | VpnGw1AZ or higher |
| P6 | Linux users on the Azure VPN Client for Linux | Client retired August 2026 | Certificate auth with an OpenVPN client for Linux |
| P7 | Only one audience per gateway | Can't mix default and custom audiences | Pick one model per gateway |

## 8. Lessons learned (apply on every build)
1. Decide **all users vs specific groups** first. It decides which audience you configure.
2. Treat the client profile as code. Keep the edited XML (DNS, suffixes) in source control.
3. Pilot with users on different home networks to catch address overlaps early.

## Symptoms and error messages this guide helps with

If you searched for one of these, you're in the right place:

- **Azure VPN Client: `AADSTS65001` consent error**: Admin consent for the Azure VPN application hasn't been granted.
- **Azure VPN Client: `AADSTS50105` user not assigned**: The app requires assignment and the user or group isn't assigned.
- **Point-to-site VPN with Microsoft Entra ID authentication and MFA**: Gateway settings, tenant, audience and issuer values.
- **P2S VPN connects but can't reach peered VNets or on-prem**: Client profile is out of date; re-download after topology changes.
- **Deploy the Azure VPN Client profile to all users with Intune**: Client rollout section.

## References
**Microsoft Learn**
- [Configure P2S VPN Gateway for Microsoft Entra ID authentication (Microsoft-registered app)](https://learn.microsoft.com/azure/vpn-gateway/point-to-site-entra-gateway)
- [Create a custom audience app ID for P2S VPN](https://learn.microsoft.com/azure/vpn-gateway/point-to-site-entra-register-custom-app)
- [Configure P2S access based on users and groups](https://learn.microsoft.com/azure/vpn-gateway/point-to-site-entra-users-access)
- [Enable MFA for P2S VPN users (Conditional Access)](https://learn.microsoft.com/azure/vpn-gateway/openvpn-azure-ad-mfa)
- [Azure VPN Client for Microsoft Entra ID authentication](https://learn.microsoft.com/azure/vpn-gateway/point-to-site-entra-vpn-client)
- [Azure VPN Client optional settings (DNS, custom routes)](https://learn.microsoft.com/azure/vpn-gateway/azure-vpn-client-optional-configurations)
- [Deploy Azure VPN Client profiles with Intune](https://learn.microsoft.com/azure/vpn-gateway/vpn-profile-intune)
- [About point-to-site VPN](https://learn.microsoft.com/azure/vpn-gateway/point-to-site-about)
- [About VPN Gateway SKUs](https://learn.microsoft.com/azure/vpn-gateway/about-gateway-skus)
- [Virtual network peering and gateway transit](https://learn.microsoft.com/azure/virtual-network/virtual-network-peering-overview)

**Terraform (azurerm)**
- [azurerm_virtual_network_gateway (vpn_client_configuration)](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/virtual_network_gateway)
