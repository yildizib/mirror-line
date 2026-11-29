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

For a separate physical device on a trusted development network, set
`MIRRORLINE_LOCAL_BIND` to the host's LAN IP when starting local Compose and
pass that same IP as `--dart-define=SERVER_HOST=...` to `flutter run`.

The existing `MIRRORLINE_API_BASE_URL` build define, when nonempty, takes
precedence over the three settings for compatibility. Release HTTPS validation
still applies. These public configuration files must not contain credentials.
