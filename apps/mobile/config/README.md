# API environment

The shared HTTP transport reads the build-time settings in these files.
Release builds default to `https://mirrorline.ibrahimyildiz.dev:443` and reject
HTTP endpoints. The Android release workflow explicitly loads `production.json`.

From `apps/mobile`, use:

```sh
flutter run --dart-define-from-file=config/local.json
flutter run -d macos --dart-define-from-file=config/local.json
flutter run --dart-define-from-file=config/local.json --dart-define=SERVER_HOST=10.0.2.2
flutter build apk --release --dart-define-from-file=config/production.json
```

The second command targets an Android emulator. For a USB-connected Android
device, `adb reverse tcp:80 tcp:80` allows the first command to use the host's
loopback endpoint. Local HTTP is for development with synthetic accounts only.
From the repository root, start the isolated local server and database with
`docker compose -f infra/local/compose.yml up --build -d`. The server listens
on host loopback port 80; production uses Caddy on 443.

Local account verification and reset emails are collected by Mailpit at
`http://localhost:8025`; they are not sent to a real mailbox. Use synthetic
email addresses. On systems with standalone Compose, use `docker-compose`
instead of `docker compose`.

Verification emails contain a browser link to the configured public server.
Open it and confirm the email address, then return to the app to sign in.
Older messages containing only a token can be used by pasting the token into
`http://localhost/v1/auth/verify-email`. For a LAN development server, set
`MIRRORLINE_LOCAL_PUBLIC_URL=http://<host-ip>` along with `MIRRORLINE_LOCAL_BIND`.
Production links use HTTPS and the configured `MIRRORLINE_DOMAIN`.

Native clients use the same API configuration on Android, iOS, macOS,
Windows and Linux. iOS simulators use the host loopback; physical devices
need an accessible host address. Linux needs a running desktop keyring
and notification service. Existing provisioned macOS builds that used
the data-protection Keychain must retain their signing and select
`--dart-define=MACOS_DATA_PROTECTION_KEYCHAIN=true` to access existing keys.
Unprovisioned macOS development builds use the standard Keychain.

For a separate physical device on a trusted development network, set
`MIRRORLINE_LOCAL_BIND` to the host's LAN IP when starting local Compose and
pass that same IP as `--dart-define=SERVER_HOST=...` to `flutter run`.

The existing `MIRRORLINE_API_BASE_URL` build define, when nonempty, takes
precedence over the three settings for compatibility. Release HTTPS validation
still applies. These public configuration files must not contain credentials.
