# Deploy the Azure VPN Client and profile with Intune (Windows)

## 1. Deploy the app
Intune → Apps → Windows → **Add** → *Microsoft Store app (new)* → search **Azure VPN Client** → assign to the VPN user group (Required).

## 2. Deploy the profile
Package a small script as a Win32 app (or Intune remediation) that imports the profile for the signed-in user:

~~~powershell
# Import-AzureVpnProfile.ps1 (runs in user context)
$xml = Join-Path $PSScriptRoot 'azurevpnconfig.xml'
$dest = Join-Path $env:USERPROFILE 'AppData\Local\Packages\Microsoft.AzureVpn_8wekyb3d8bbwe\LocalState'
New-Item -ItemType Directory -Force -Path $dest | Out-Null
Copy-Item $xml $dest -Force
Start-Process -FilePath 'azurevpn' -ArgumentList '-i', (Join-Path $dest 'azurevpnconfig.xml'), '-f' -Wait
~~~

- **Install behavior:** User. **Detection:** the profile name appears in `azurevpn -l` output, or a marker file you write after import.
- **Dependency:** the Azure VPN Client app from step 1.

## 3. Update the profile later
Change the XML (new routes, DNS), bump the Win32 app version, and redeploy. The `-f` switch overwrites the existing profile.

## Notes
- Verify the import switches against the current Azure VPN Client documentation for your client version.
- Keep the XML in source control. It holds no secrets, only gateway FQDN, tenant, issuer and audience.
