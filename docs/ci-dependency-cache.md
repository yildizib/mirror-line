# CI dependency cache operations (#206)

## Scope and baseline

CI uses Ubuntu runners and Flutter 3.47.1. `pubspec.lock` is not tracked:
each job still runs `flutter pub get`, and no generated lockfile is committed.
The Android and server wrappers both request Gradle 9.6.1; the server uses
Temurin 21, while Android uses the runner's existing Java and Android SDK.
No Android component, Docker image/layer, project build output, test result, or
persisted Gradle task-output cache is restored across jobs. Existing Gradle
build settings are unchanged. Server container builds remain independent
and download their own dependencies. Release and tag workflows are unchanged;
their Flutter pin matches CI, but they do not use these CI cache entries.

Successful pre-cache PR #205 baseline supplied by architect: Analyze 56 s
(SDK 29 s, Pub 7 s); Test 330 s (SDK 31 s, Pub 9 s, full tests 235 s);
Build 416 s (SDK 30 s, Pub 6 s, debug 246 s, release 125 s); Server 316 s
(build 307 s). Server was attempt 2, other jobs attempt 1. Failed HTTP 429 runs
are not a performance baseline. See run metadata for runner, head, and step
details; times are not predictions of savings.

Independently inspected successful develop run
[`46566680180`](https://github.com/yildizib/mirror-line/actions/runs/46566680180),
head `a1e158124e19aeb421d4d7e30ea293d964a8991f`: Analyze 66 s, Test
386 s, Build 581 s and Server 286 s. These are different run conditions and
are not interchangeable with the architect's baseline. Its Pub steps were
10 s, 9 s and 10 s respectively; server's build step was 280 s. These are
job timestamps, not measured cache behavior.

## Cache ownership and trust

The local Flutter composite action is the only owner of SDK and Pub caches.
Both built-in flutter-action caches are explicitly disabled. Its SDK cache
path is `$RUNNER_TEMP/mirrorline-flutter`, the parent of
`$FLUTTER_ROOT` (`.../flutter`); Pub is explicitly
`$RUNNER_TEMP/mirrorline-pub-cache` via `PUB_CACHE`. Keys include version
`v1`, runner OS and architecture, and Flutter 3.47.1. Pub adds the SHA-256
`hashFiles('apps/mobile/pubspec.yaml')` computed before `pub get`, with an
OS/architecture/SDK-compatible prefix fallback for dependency changes.
Only downloaded package content is reused; `pub get` always resolves normally,
so a miss or stale fallback can require network access and can still fail.

Official `gradle/actions/setup-gradle@v4` alone owns Gradle caching, using the
same `GRADLE_USER_HOME` initialized via `$GITHUB_ENV` before restore, builds
and post-job save:
`$RUNNER_TEMP/mirrorline-android-gradle` or
`$RUNNER_TEMP/mirrorline-ci-gradle`. The action caches wrapper distributions,
dependency and Gradle-generated state, not project build directories.
`caches/build-cache-1` and `caches/keyrings` are excluded; no configuration
cache encryption key is configured. The server retains
`./gradlew clean build --no-build-cache`. Gradle's action selects and validates
its own cache keys; its compatible fallback is based on runner OS/job/workflow
and commit, rather than our Flutter key. Wrapper distributions are separately
identified by the action. Changes to toolchain and build definitions still go
through normal Gradle resolution and compatibility checks.
The tracked server `gradle.properties` enables `org.gradle.caching=true`,
but its CI command explicitly disables task-output caching with
`--no-build-cache`. The tracked Android `gradle.properties` does not enable
`org.gradle.caching`; this change does not enable it either.

Only push events on `develop` and `main` may save. PRs, including fork PRs,
restore read-only; no credentials should ever be placed in cache paths. GitHub
scopes caches by branch: PRs can generally access base-branch and default-branch
entries, while one non-default branch cannot assume access to another.
`main` is the default branch; the explicit policy also permits trusted
`develop` pushes to seed develop-targeted PRs. Parallel Flutter jobs may race to
save the same immutable key; one wins and other saves can report a reservation
conflict, without changing test correctness. Cache eviction, repository quota,
and cache service availability can cause misses.

## Invalidation, rollback and acceptance

For Flutter/Pub, bump `v1` in every corresponding restore key, fallback and
save key to invalidate, and update the 3.47.1 key and action pin together when
the approved SDK changes. Gradle cache entries can be deleted using GitHub's
cache management; the action also manages keys and cleanup. For rollback,
remove the composite action usage and restore the previous Flutter setup and
`flutter pub get` steps, and remove the two setup-gradle steps and their job
environment adjustments. Keep all existing validation commands intact.
Neither cache deletion nor rollback requires clearing application data.

After merge, seed from an ordinary trusted `develop` push, then run two
sequential reruns of that same push workflow. Record run IDs, head SHA, runner,
cache hit/miss and restore/save durations, dependency steps, tests/builds and
job totals; compare with the successful baseline and examine logs for reduced
downloads. Also check dependency-change fallback and a cold/evicted cache.
Do not claim measured speedup or close #206 until this evidence and all
acceptance gates are reviewed. Cache reuse cannot guarantee avoidance of 429s.
