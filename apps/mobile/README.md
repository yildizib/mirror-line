# Native account-action links

Android declares verified HTTPS App Links for
`mirrorline.ibrahimyildiz.dev` and the two account-action paths. Verification
requires serving `/.well-known/assetlinks.json` over HTTPS without redirects,
with the actual Android application ID and SHA-256 certificate fingerprints
for each signing key (including the Play App Signing key when applicable).
No fingerprint is assumed here. Verify on a signed device build with
`adb shell pm get-app-links <application-id>`. Until verification succeeds,
the browser/manual-entry flow remains available.

On iOS and macOS, Universal Links require an Apple Developer team, an App ID
enabled for Associated Domains, and a matching signed provisioning profile.
For a provisioned build, add `applinks:mirrorline.ibrahimyildiz.dev` to the
Runner target's Associated Domains capability. On macOS preserve the existing
sandbox/network entitlements in both DebugProfile and Release. Publish
`/.well-known/apple-app-site-association` over HTTPS, with the actual
`<team-id>.<bundle-id>` and only `/v1/auth/verify-email` and
`/v1/auth/reset-password` paths. Apple's domain association service must be
able to fetch it. Entitlements are intentionally not enabled by default:
ad-hoc and unprovisioned builds must keep working. macOS includes the
Universal Link forwarding hook; iOS uses the plugin's scene lifecycle support.

Windows web-to-app activation requires a signed, packaged MSIX and the real
package identity. Configure its manifest with HTTPS protocol activation and
the app URI handler host `mirrorline.ibrahimyildiz.dev`, then publish the
matching `/.well-known/microsoft-app-association.json` using the actual package
family name. The plugin forwards activation to the existing process. Unpackaged
builds do not receive verified HTTPS activation. Linux has no equivalent
verified HTTPS association in the plugin; use browser/manual entry instead.
Do not register custom schemes or make the application the general HTTPS
handler as a substitute.

The adapter forwards untrusted URIs as-is and neither logs nor persists them.
The caller must validate scheme, host, path and token before use, subscribe
early, and deduplicate the initial URI against the stream (which can emit it
again). Local HTTP development links are deliberately not registered.
