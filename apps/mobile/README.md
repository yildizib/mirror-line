# Mobile platform support

MirrorLine is Android-first and targets Android and iOS only. The existing web
scaffold is not a supported product target. Native macOS, Windows, and Linux
targets have been retired. Retirement does not uninstall existing applications
or promise migration of desktop data or keys.

## Native account-action links

Android declares verified HTTPS App Links for
`mirrorline.ibrahimyildiz.dev` and the two account-action paths. Verification
requires serving `/.well-known/assetlinks.json` over HTTPS without redirects,
with the actual Android application ID and SHA-256 certificate fingerprints
for each signing key (including the Play App Signing key when applicable).
No fingerprint is assumed here. Verify on a signed device build with
`adb shell pm get-app-links <application-id>`. Until verification succeeds,
the browser/manual-entry flow remains available.

On iOS, Universal Links require an Apple Developer team, an App ID
enabled for Associated Domains, and a matching signed provisioning profile.
For a provisioned build, add `applinks:mirrorline.ibrahimyildiz.dev` to the
Runner target's Associated Domains capability. Publish
`/.well-known/apple-app-site-association` over HTTPS, with the actual
`<team-id>.<bundle-id>` and only `/v1/auth/verify-email` and
`/v1/auth/reset-password` paths. Apple's domain association service must be
able to fetch it. Entitlements are intentionally not enabled by default:
ad-hoc and unprovisioned builds must keep working. iOS uses the plugin's
scene lifecycle support. Until Universal Links are configured and verified,
the browser/manual-entry flow remains available. Do not register custom
schemes or make the application the general HTTPS handler as a substitute.

The adapter forwards untrusted URIs as-is and neither logs nor persists them.
The caller must validate scheme, host, path and token before use, subscribe
early, and deduplicate the initial URI against the stream (which can emit it
again). Local HTTP development links are deliberately not registered.
