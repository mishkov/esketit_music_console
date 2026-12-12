# Esketit Music Console

The web console for managing your Esketit Music server and catalog.

## Deploy on the same VPS

First, complete the [server’s Docker Compose setup](https://github.com/mishkov/esketit_music_server#install-with-docker-compose)
on Ubuntu 24.04 and wait for `Server ready at https://…`. Then run these
commands over SSH on that VPS.

```bash
git clone https://github.com/mishkov/esketit_music_console.git
cd esketit_music_console
./deploy/console.sh
```

The installer pulls a prebuilt console image from GitHub Container Registry and
serves its files at `/console/` through the existing Caddy container. The console
uses the same hostname or public IP and HTTPS certificate as the server. Docker
and the other tools installed during server setup are sufficient for this step.
The first install briefly restarts Caddy to load the console route. Console
updates replace the served files in place.

Open the console URL printed at the end (for example,
`https://music.example.com/console/`) and sign in with the admin account you
created during server setup.

If the HTTPS check fails, run `sudo ./deploy/compose.sh status` from the
**server** checkout. The installer reports connection and certificate errors
for both the local proxy and the public address.

### Update the console

From the console checkout, pull the latest instructions and install the latest
published image.

```bash
git pull --ff-only && ./deploy/console.sh
```

## Container releases

GitHub Actions publishes `ghcr.io/mishkov/esketit_music_console` for Linux x86-64
and ARM64 on pushes to `main`. It tags each image with `sha-<commit>` and updates
`latest` for the current `main` commit. After the first publish, set the package
visibility to **Public** in GitHub so a fresh VPS can pull it anonymously.

## Sentry

The VPS installer disables Sentry. For manual Flutter builds, the project DSN
is compiled in by default. Override it with `--dart-define=SENTRY_DSN=...` or
pass an empty value to disable it. Set the environment and trace sample rate
with `SENTRY_ENVIRONMENT` and `SENTRY_TRACES_SAMPLE_RATE`.

To expose an intentional test-error button in Settings, run:

```bash
flutter run -d chrome \
  --dart-define=SENTRY_VERIFY_SETUP=true \
  --dart-define=SENTRY_ENVIRONMENT=development
```

Press **Verify Sentry setup** and confirm that `Sentry setup verification`
appears in the `esketit-console` Sentry project.

## AI agent / MCP settings

Administrators with `access_control.manage` can open **Settings → AI Agent / MCP**
to select the user connected agents act as and edit workflow/upload guidance.
Selecting **Disabled — no acting user** stops agent operations. Saves use the
settings version to prevent overwriting another administrator's changes; on a
conflict, the editor preserves the draft until you reload and review it.

This screen requires the server's `GET/PATCH /api/mcp/settings` endpoints.
The dedicated MCP connection credential is configured on the server and is
never returned to the console. The screen reports whether it is configured.
Permissions, upload limits, and review lifecycle rules remain server-enforced.

## Published track update reviews

Track-update proposals appear in the catalog review queue with before and after
metadata, source provenance, lyrics, and separate audio players. Use the changed
fields filter to focus the comparison. Approval is unavailable when published
data changed after submission; request a refreshed proposal first.

Requires the server track-update API and schema migration 14. Real screenshots
from the running local console and server are in `docs/screenshots/track-update-*.jpg`.
