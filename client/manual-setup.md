# Manual client setup (pilot users)

1. Install **Azure VPN Client** from the Microsoft Store (Windows 11) or the App Store (macOS).
2. Get `azurevpnconfig.xml` from IT. It comes from the `AzureVPN` folder of the gateway's client package.
3. Azure VPN Client → **+** → **Import** → select the XML → **Save**.
4. **Connect** → sign in with your work account → complete MFA.
5. Check: `ipconfig` shows an address in 172.16.201.0/24; internal resources open.

**Troubleshooting:** the client's **Diagnose** tab runs connectivity tests. Send IT the client log (*Show logs*) if it fails.
