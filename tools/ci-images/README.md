# CI environment publication and activation

The server and mobile images contain tools and dependency caches, not the
application. Their Docker contexts are built by `prepare_context.py` from an
explicit file allowlist. Application checkout, tests and builds happen only in
ordinary CI, with network access enabled.

## Bootstrap

Do not merge null or untested pins. After review and explicit publication
authorization, commit and push the reviewed feature branch, then dispatch the
already-registered `ci.yml` on that branch. Select `mode=server`, `mobile`, or
`both` and supply the new `vMAJOR.MINOR.PATCH` in the legacy `source_sha` input;
leave `base_sha` blank. This legacy input name is required for the registered
workflow's initial dispatch. The workflow runs the branch version of the
publisher; it does not use the legacy source-archive feasibility jobs.

Collect the exact version-and-digest references from the run summary and
`ci-image-references` artifact, independently verify them in GHCR, and update
`.github/ci-images.json` on the branch. Push that change and require the full
ordinary CI jobs to pass on the exact head before requesting acceptance. Until
real pins are recorded the reference job deliberately fails; there is no SDK
setup or image-build fallback. Subsequent publications may use `ci-images.yml`
once GitHub has registered it on the default branch.

The two manual workflows share a GitHub concurrency group and recheck each tag
immediately before pushing. This serializes this repository's publishers, not
unrelated registry clients. A partial `both` publication can leave the first tag
published; use a new version for a retry. The guard sends the opaque GHCR bearer
token with the manifest request and accepts only a 404 with explicit registry
`MANIFEST_UNKNOWN` or `NAME_UNKNOWN` error codes; authentication errors and
ambiguous responses fail closed. Never substitute a guessed digest or override
that failure.

Consumers authenticate with the repository `GITHUB_TOKEN` and `packages: read`.
Private GHCR packages must grant this repository access; check the package's
repository access settings if GitHub denies a pull. No visibility change or
personal access token is required by the workflows.
