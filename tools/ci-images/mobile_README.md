# Mobile dependency-image feasibility candidate

> **Historical evidence, not the current image contract.** The source-prewarm
> and standalone proof instructions below were superseded by issue #206's
> source-free environment-image design. Do not execute them for image creation.
> They remain here to preserve the earlier investigation and its limitations.
> The current image accepts only the allowlisted dependency context, runs Pub
> and Gradle dependency resolution without application build, analysis or tests,
> and keeps networking enabled. Normal CI checks out source and runs the
> existing gates. Native image validation remains outstanding.

This is an **unapproved manual-only candidate**, not evidence of an offline
build. The manual CI mode is network-open; push and PR workflows do not build
this image.

Build only on an authorized native Linux x86-64 runner, from an explicit
reviewed commit's `git archive` containing `apps/mobile`, `protocol-fixtures`,
`docs/stitch-wireframe`, `tools/ci`, `tools/mobile-quality` and the mobile image
files. Do not use a working tree containing local caches as Docker context.
No registry push is authorized. The multistage build runs fresh analysis, tests
and debug/release builds to warm dependencies, but copies no project tree, app
build, test results, or hook execution state into the final image.

The candidate specifies Flutter 3.47.1 (framework `6655482ec0`), Dart 3.13.1,
Temurin Java 21, Android platform 37, build tools 36.0.0 and 37.0.0, NDK 28.2.13676358,
and Gradle wrapper 9.6.1. The repository itself specifies compile/target 37,
AGP 9.3.1 and Kotlin 2.4.10; it inherits NDK from Flutter and does not pin build
tools explicitly. [AGP 9.3.0 release notes](https://developer.android.com/build/releases/gradle-plugin)
identify 36.0.0 as the default/minimum; the actual version used by this build
and Android command-line tool archive must be verified on a native runner.
The Docker Hub official image registry's `library/eclipse-temurin` 21-jdk
index returned `sha256:928e6025be4491872ec701d072bf7a0699a91555b7a346b02b54f3729d832bea`;
its linux/amd64 manifest annotation identifies `21.0.13.1_2-jdk-resolute`.
Registry source: https://registry-1.docker.io/v2/library/eclipse-temurin/manifests/21-jdk
(Bearer token from https://auth.docker.io/token).
Google's https://developer.android.com/studio lists Linux command-line tools
15859902 and SHA-256 `4e4c464f145a7512b57d088ac6c278c03c9eea610886b35a5e0804e74eedf583`;
the Dockerfile verifies it before extraction. OS package-manager and SDK
package revisions remain mutable, so this is not reproducible supply-chain approval.

The generated Pub lock is stored **inside the candidate as evidence**, not
tracked in Git. The candidate's actual resolved lock is not known until its
authorized image build; it copies that exact lock to `/opt/mobile-evidence/`.
An independent macOS host `flutter pub get --offline` in an isolated copy of
source `220677a010859c2a59cba3873c1c78caa82f8bae` resolved 127 packages;
the resulting lock SHA-256 is
`0c290c9d63534e66a0b13334992b9a7a3f851c4ebf9014b53f41e004be043398`.
The full lock and generated input manifest are in the ignored workspace
`.claude/mobile-inventory-JXCsof/`. At the time of manifest creation the
shared HEAD had advanced to `1775e7bf955d4002c891b462b0514f9007c058ea`;
`git diff --name-only` found no `apps/mobile` changes between those commits.
This local inventory does not establish what Linux image resolution will pick.
Run the common
`manifest.py` against that lock and the reviewed source in a Git checkout;
compare the dependency-input fingerprint before consuming an image; the
resolved lock remains evidence, not a mandatory resolution constraint.

SQLite release assets for Linux x64 and Android arm, arm64 and x64 are fetched
from the package's official release and checked against the hashes from the
resolved sqlite3 3.9.2 package. Only those verified dependency files are copied
into the image. The seed helper rechecks them before putting them in the fresh
checkout's hash-derived shared directory. It does **not** seed hook runner
metadata or suppress upstream verification. The exact shared-directory layout
and additional native assets must be validated by a real offline build.

For a future approved native proof, use an independent, clean, writable,
credential-free Git checkout with complete history at `/workspace` (not a
`git archive` or linked worktree). Set `SOURCE_SHA` to the reviewed full HEAD
commit and `BASE_SHA` to a real full ancestor commit present in that history.
Mount a separate writable artifacts directory as `RUNNER_TEMP`; preserve it
after the container exits. Prepare the checkout independently of the image
build context, without embedding credentials, checkout state or artifacts in
the image. Run `/bin/bash /opt/ci/mobile_offline_proof.sh` with normal Docker
networking. It runs normal Pub resolution, fatal-info analysis,
the real test suite and both APK modes. The container must not reuse build or
test outputs. Capture logs, lock, image size and runner metadata separately.
This diagnostic does not isolate network access and cannot prove zero egress.
The quality runner uses Ruby Psych safe loading with aliases disabled and duplicate
mapping keys rejected. It verifies ordered fingerprints over the complete four
selected step objects, including command, conditions and environment; unrelated
server workflow changes do not invalidate them. Changes to selected steps fail
closed until reviewed and repinned. Preflight checks HEAD, complete history,
ancestor, independent Git directory, clean checkout and known local credential
configuration; the operator must additionally ensure no credentials are mounted
in Git globals, environment, filesystem or elsewhere. It archives coverage evidence
there even on a later failure. SQLite seeding prints every verified asset hash.
These authored gates are not evidence they have passed on the native runner.

Open constraints: no image build, actual resolved inventory, native-asset
layout, network isolation, compatibility integration, image size, pull
time or hosted comparison has been established by these files. Android SDK
downloads, Flutter artifacts, Gradle plugin/transform caches and other Dart
native hooks may require more dependencies. iOS remains on macOS/Xcode.
