# CI environment publication and activation

The server and mobile images contain tools and dependency caches, not the
application. Their Docker contexts are built by `prepare_context.py` from an
explicit file allowlist. Application checkout, tests and builds happen only in
ordinary CI, with network access enabled.

## Bootstrap

Do not merge null or untested pins. After review and explicit publication
authorization, use a local Docker daemon capable of building linux/amd64 images
(including working emulation on ARM64). Building needs no GHCR login.

From the repository root, build the selected environments:

```bash
python3 tools/ci-images/publish.py build both v1.0.1
```

To push, Docker must be logged in to GHCR with an existing credential authorized
for package read and write. If not already logged in, a user can supply the
token through a secure prompt, without placing it in command history:

```bash
read -rs 'GHCR_TOKEN?GHCR token: '
printf '%s' "$GHCR_TOKEN" | docker login ghcr.io --username "$GHCR_USER" --password-stdin
unset GHCR_TOKEN
```

This prompt syntax is for zsh; set `GHCR_USER` to the account name first.
Registry checks use Docker Desktop's `docker-credential-desktop` helper by
default; set `GHCR_CREDENTIAL_HELPER=osxkeychain` if that is the configured
helper instead. Alternatively supply `GHCR_USER` and `GHCR_TOKEN` via a secure
environment. Do not log credentials or change package visibility. If no
authorized credential is available, request user assistance before pushing.

```bash
python3 tools/ci-images/publish.py push both v1.0.1
```

Both commands accept `server`, `mobile`, or `both` and a version. A
local cross-process lock serializes invocations in this worktree. Successful
references are written immediately to
`.ci-image-workspace/published/v1.0.1/{server,mobile}.txt`; if the second push
fails, the first reference remains. If a push succeeds but digest inspection
fails, inspect GHCR manually; never assume the tag is free.

Independently verify the real references in GHCR, and update
`.github/ci-images.json` on the branch. Push that change and require the full
ordinary CI jobs to pass on the exact head before requesting acceptance. Until
real pins are recorded the reference job deliberately fails; there is no SDK
setup or image-build fallback. GitHub workflows do not build or publish the
environment images.

The local publisher rechecks each tag immediately before pushing and obtains its
digest from the authenticated GHCR manifest response; Buildx is not required. Its lock
serializes publishers in this worktree, not unrelated registry clients or
other worktrees. A partial `both` publication can leave the first tag
published; use a new version for a retry. The guard sends the opaque GHCR bearer
token with the manifest request and accepts only a 404 with explicit registry
`MANIFEST_UNKNOWN` or `NAME_UNKNOWN` error codes; authentication errors and
ambiguous responses fail closed. Never substitute a guessed digest or override
that failure.

Consumers authenticate with the repository `GITHUB_TOKEN` and `packages: read`.
Private GHCR packages must grant this repository access; check the package's
repository access settings if GitHub denies a pull. No visibility change or
personal access token is required by the workflows.
