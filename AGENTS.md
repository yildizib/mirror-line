# Git Workflow for Issue-Based Development

This project uses GitHub Issues to track work and implements a systematic branching strategy based on Gitflow, customized for this team's workflow. Release automation is handled by GitHub Actions workflows that trigger on version tags.

## ⚠️ Core Rule: No Direct Commits to `develop` or `main`

**IMPORTANT:** All commits MUST go through feature/fix/chore branches and Pull Requests:
- ❌ **Never** commit directly to `develop` or `main`
- ✅ **Always** create a branch: `feature/*`, `fix/*`, `bugfix/*`, `chore/*`, `hotfix/*`, `release/*`
- ✅ **Always** create a Pull Request before merging
- ✅ **Always** reference the issue ID in commits: `#ID: description`

**Why?** 
- Maintains clean branch history
- Enables code review via PRs
- Keeps develop/main as stable integration points
- Prevents accidental commits to production branches

**If you accidentally commit to develop:**
```bash
# Reset develop to remote
git checkout develop
git reset --hard origin/develop

# Create proper branch with the commit
git checkout -b feature/your-feature-ID
git cherry-pick <commit-hash>  # Or redo the work on the branch
git push -u origin feature/your-feature-ID
```

## Branch Strategy Overview

```
main (production)
  ↑
  └─── hotfix/* (critical production fixes)
        ↓
    develop (integration)
      ↑
      ├─── feature/* (new features)
      ├─── bugfix/* (non-critical bug fixes)
      ├─── fix/* (alias for bugfix)
      └─── release/* (release preparation)
```

## Branch Types & Naming

| Type | Pattern | From | Merges to | Purpose |
|------|---------|------|-----------|---------|
| **Feature** | `feature/short-slug-#ID` | develop | develop | New features, enhancements |
| **Bugfix** | `bugfix/short-slug-#ID` | develop | develop | Non-critical bug fixes |
| **Fix** | `fix/short-slug-#ID` | develop | develop | Alias for bugfix (use either) |
| **Hotfix** | `hotfix/short-slug-#ID` | main | main + develop | Critical production bugs |
| **Release** | `release/v#.#.#-#ID` | develop | main (via develop) | Release prep, versioning |

### Naming Convention
- Use kebab-case (hyphens, lowercase)
- Keep slug short & descriptive
- Include issue ID: `feature/auth-system-11`
- Examples: `feature/user-authentication-8`, `fix/memory-leak-12`, `hotfix/critical-crash-25`

## Workflow: Standard Task (Feature/Bugfix)

### 1. Create GitHub Issue
```bash
gh issue create --title "Brief title" \
  --body "## Problem\n... ## Solution\n... ## Testing\n..."
```

### 2. Create Branch from `develop`
```bash
git checkout develop && git pull origin develop
git checkout -b fix/short-slug-#ID  # or feature/...
```

### 3. Commit with Issue Reference
```bash
git add -A
git commit -m "#ID: Brief description

Detailed explanation of why this change was made..."
```
- Start with `#ID:` (GitHub auto-links)
- Use imperative mood: "Add", "Fix", "Update" (not "Added")
- Keep subject under 50 characters

### 4. Push & Create PR (target: develop)
```bash
git push -u origin fix/short-slug-#ID
gh pr create --title "Fix: Brief description" \
  --base develop \
  --body "## Summary\n... ## Related Issue\nFixes #ID"
```

### 5. Testing & Merge
- **Developer:** Create PR, request testing
- **Developer:** Test on device
- **After verification:** Close issue, merge PR
```bash
gh issue close #ID
gh pr merge <PR#> --squash
```

### 6. Move to Next Task
```bash
git checkout develop && git pull origin develop
git checkout -b feature/next-slug-#ID
```

## Workflow: Release

For version releases, use semantic versioning (`v#.#.#`):

### Manual Release Process

```bash
# 1. Create release branch from develop
git checkout develop && git pull origin develop
git checkout -b release/v0.3.0-#ID

# 2. Update version (pubspec.yaml, CHANGELOG.md, etc.)
# version: 0.3.0+1
git add -A
git commit -m "chore(release): Bump version to v0.3.0

- Fixed watchdog interval (#10)
- Added exact alarm scheduling (#12)"

# 3. Push & create PR targeting main
git push -u origin release/v0.3.0-#ID
gh pr create --title "Release: v0.3.0" --base main \
  --body "## Release v0.3.0\n### Changes\n..."

# 4. After approval, merge to main
gh pr merge <PR#> --squash

# 5. Tag release (triggers GitHub Actions)
git checkout main && git pull origin main
git tag -a v0.3.0 -m "Release v0.3.0"
git push origin v0.3.0

# 6. Sync main back to develop
git checkout develop
git pull origin develop
git merge main
git push origin develop
```

**What GitHub Actions Does:**
- Detects tag (`v*`)
- Builds release APK
- Creates GitHub Release with notes
- Attaches APK to release

### Automated Release (Workflow Dispatch)

From GitHub UI:
- Actions → Android Release → Run workflow
- Enter version: `0.3.0` (without `v`)
- Actions handles versioning, tagging, and release

## Commit Message Format

```
#ID: One-line imperative statement

Detailed explanation of WHY (not WHAT).
Keep lines under 80 characters.

Related issues:
- Depends on #9
- Closes #8
```

**Rules:**
- ✅ Start with `#ID:` for auto-linking
- ✅ Imperative mood: "Add", "Fix", "Update"
- ✅ Explain WHY, not WHAT
- ✅ Reference related issues

## GitHub CLI Essentials

```bash
gh issue create --title "..." --body "..."  # Create issue
gh issue close #ID                          # Close issue
gh pr create --title "..." --base develop   # Create PR (target: develop)
gh pr merge #PR --squash                    # Merge PR
gh release view v0.3.0                      # View release
```

## Quick Example

```bash
# Create issue → gets #10
gh issue create --title "Fix watchdog" --body "..."

# Work on task
git checkout develop && git pull
git checkout -b fix/watchdog-interval-10
# ... make changes ...
git add -A && git commit -m "#10: Reduce watchdog interval to 5 min"

# Push & PR (target: develop)
git push -u origin fix/watchdog-interval-10
gh pr create --title "Fix: Watchdog interval" --base develop --body "..."

# After testing, close & merge
gh issue close #10
gh pr merge 11 --squash

# Next task
git checkout develop && git pull
git checkout -b feature/exact-alarms-12
```

## Branch Protection (Recommended)

For `main` and `develop` branches:
- ✅ Require pull request reviews
- ✅ Require branches up to date before merging
- ✅ Require status checks pass (CI/CD, tests)
- ✅ Dismiss stale PR approvals

## CI/CD Workflows

Located in `.github/workflows/`:
- **ci.yml:** Runs on every push/PR to main/develop (analyze, test)
- **android-release.yml:** Triggered by `v*` tag or manual dispatch

## Division of Labor

**Claude** handles implementation:
```
develop (pull) → new branch → implement → test → compile → commit → push
```

**User** handles reviews and merges:
```
PR review → approve → merge to develop
```

This keeps the mainline (`develop`/`main`) clean and ensures all changes are reviewed before landing. No direct commits to `develop`/`main` at any time.

---

# Release Workflow (Simple Explanation)

## Flow Summary

```
develop ──●──●──●──●──●──●──●──●── merge main (back-sync)
              \               /
               release/v0.3.0
                  │
                squash merge
                  ↓
main ──────────────S ← tag v0.3.0 → Actions → APK
```

In 3 sentences:
1. **Open a release branch from develop, bump the version, squash merge it into main**
2. **Tag main → GitHub Actions automatically builds the APK**
3. **Back-merge main into develop so develop stays up to date**

## Step by Step

### Starting state

```
develop:  A──B──C──D──E    (50 commits accumulated)
main:     A                  (old release)
```

Develop is ahead, main is behind. We need to release.

### Step 1 — Create release branch (from develop)

```
git checkout develop && git pull origin develop
git checkout -b release/v0.3.0-59
```

```
develop:  A──B──C──D──E
                 \
                  R      ← release/v0.3.0-59
```

### Step 2 — Version bump

```
# pubspec.yaml: 0.2.1+2 → 0.3.0+3
git add pubspec.yaml
git commit -m "chore(release): Bump version to v0.3.0"
```

Only `pubspec.yaml` changes. No other code changes.

### Step 3 — Create PR (target: main!)

```
git push -u origin release/v0.3.0-59
gh pr create --title "Release: v0.3.0" --base main --body "..."
```

**Important:** The PR target is **main** (not develop).

### Step 4 — Squash merge (into main)

```
gh pr merge <PR#> --squash --admin
```

```
develop:  A──B──C──D──E
main:     A──────────────S    ← S = squash (50 commits into one)
```

**Squash =** compresses 50 commits into a single commit, keeping main clean.

### Step 5 — Tag (on main)

```
git checkout main && git pull origin main
git tag -a v0.3.0 -m "Release v0.3.0"
git push origin v0.3.0
```

Pushing the tag triggers **GitHub Actions** (`android-release.yml`) automatically:
- Builds the APK
- Creates a GitHub Release
- Attaches the APK to the Release

### Step 6 — Back-merge (main → develop)

```
git checkout develop
git merge main --no-edit
git push origin develop
```

```
develop:  A──B──C──D──E──M    ← M = merge main
main:     A──────────────S
```

**Why?** Develop must always contain main. Otherwise the next release will have conflicts.

### Step 7 — Cleanup

```
git branch -d release/v0.3.0-59
git push origin --delete release/v0.3.0-59
```

## Version Number (Semantic Versioning)

```
v0.3.0+3
  ^  ^  ^
  │  │  └── patch: bug fix (0.3.1)
  │  └───── minor: new feature (0.3.0 → 0.4.0)
  └──────── major: breaking change (0.x → 1.0.0)
```

- Bug fix → patch bump (`0.3.0` → `0.3.1`)
- New feature → minor bump (`0.3.0` → `0.4.0`)
- Breaking change → major bump (`0.x` → `1.0.0`)

`pubspec.yaml` format: `version: MAJOR.MINOR.PATCH+BUILD_NUMBER`

## Key Points

- PR base = **main** (releases merge into main, not develop)
- Tag is placed **on main** (CI builds the release commit on main)
- Squash merge: main stays clean (50 commits → 1 commit)
- Develop back-merges main afterwards (Gitflow rule: develop ≥ main)
- Don't wait for builds — use `--admin --squash` to force merge
- `pubspec.lock` is never included in commits
- Release branch is deleted after the release is done (not permanent)

## Architecture style 
- Base services -> Facade -> UI service -> UI 
- UIs cannot reach base services directly.
- UI services cannot reach base services directly such as listeners, sockets, etc
- Facades can reach base services and serve endpoints to UI services.
- This rules cannot breakable.

## QA 
- Always test it what you write.
- Use flutter analyze, dart analyse , compile and build app for errors.
- run al tests.
- If you add a new feature you should add that ones tests.
- Tests should always updated and cover changes that you change, fix or add a new feature.
- DO NOT reach, change any folders or files that they are located outside the project folder.

---

## Branch / PR Strategy for Multi-Task Features

When a single feature spans multiple tasks (e.g. T1–T7), use the **single issue + single branch + multi-commit + single PR** flow:

```
1 issue → #ID
1 branch  → feature/short-slug-#ID (from develop)
N commits → one per task, format: `#ID: imperative subject`
1 PR      → --base develop
Device test by developer → gh issue close #ID && gh pr merge #PR --squash --delete-branch
```

**Rules:**
- All task commits live on the same feature branch (no sub-branches per task)
- Commit subject starts with `#ID:` and uses imperative mood
- The branch is deleted automatically by `--delete-branch` on merge
- Do NOT open multiple PRs for one feature; keep it as one reviewable PR
- If tasks are independent enough to parallelize, commit them separately but still on the same branch and in the same PR

## QA Rules

### Code Formatting
- Run `dart format lib/ test/` before every commit
- Line length: 80 (Dart default)
- CI gate: `dart format --set-exit-if-changed lib/ test/` — fails PR if unformatted

### Static Analysis
- Run `dart analyze --fatal-infos` before every commit — treats warnings as errors
- Run `flutter analyze` before every commit — catches Flutter-specific issues
- Fix ALL warnings: unused imports, unused fields, missing const, etc.
- Never commit with analyzer warnings or info-level issues

### Pre-Commit Checklist
Run the checks for every area touched by the commit. All applicable checks must
pass before committing.

#### Mobile changes

The mobile product targets Android and iOS only, with Android first. Do not
assume Android call, SMS, or notification-capture capabilities exist on iOS.
The retained web scaffold is not a supported product target. Host-side SQLite
tests may inject `databaseFactoryFfi`; this is not desktop runtime support.

Run from `apps/mobile`:

```bash
dart format lib/ test/
dart analyze --fatal-infos
flutter analyze
flutter test
```

- Use Flutter `3.47.1`, matching the CI and release workflow pin.
- Run `flutter build apk --debug` before pushing feature branches.
- Verify no compile errors in release mode before release PRs.

#### Server changes

Run from `apps/server`:

```bash
./gradlew clean build --no-build-cache
docker build --tag mirrorline-server:qa .
test "$(docker image inspect mirrorline-server:qa --format '{{.Config.User}}')" = "mirrorline"
docker run --rm --entrypoint /bin/sh mirrorline-server:qa \
  -c 'test "$(id -u)" -ne 0 && test -r /app/app.jar'
```

The Gradle build must compile the server, create the bootable JAR, run static
checks and unit tests, and pass the Testcontainers PostgreSQL/Flyway integration
test. The Docker checks must build the complete multi-stage image and prove that
the runtime image is non-root and contains a readable application artifact.

#### Infrastructure changes

Run from the repository root with validation-only values:

```bash
POSTGRES_PASSWORD=compose-validation-only \
MIRRORLINE_DOMAIN=localhost \
MIRRORLINE_PAIRING_CODE_HMAC_KEY=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA \
docker compose -f infra/vps/compose.yml config --quiet
```

Do not place real secrets in the repository or command history. Changes that
affect server/container integration must also pass the server checklist.

### Test Coverage

- New feature → add its tests
- Bug fix → add/update test covering the fix
- Tests must cover all changes (DAOs, facades, providers, UI)
- All existing tests must still pass

### CI Expectations

- dart analyze --fatal-infos exits 0 (no warnings)
- dart format --set-exit-if-changed exits 0 (formatted)
- flutter test all pass
- `./gradlew clean build --no-build-cache` passes for server changes
- the server Docker image builds and passes the non-root runtime check
- `docker compose config --quiet` passes for infrastructure changes
- If any of these fail, fix before requesting review

---

## graphify

This project has a knowledge graph at graphify-out/ with god nodes, community structure, and cross-file relationships.

When the user types `/graphify`, use the installed graphify skill or instructions before doing anything else.

Rules:
- For codebase questions, first run `graphify query "<question>"` when graphify-out/graph.json exists. Use `graphify path "<A>" "<B>"` for relationships and `graphify explain "<concept>"` for focused concepts. These return a scoped subgraph, usually much smaller than GRAPH_REPORT.md or raw grep output.
- Dirty graphify-out/ files are expected after hooks or incremental updates; dirty graph files are not a reason to skip graphify. Only skip graphify if the task is about stale or incorrect graph output, or the user explicitly says not to use it.
- If graphify-out/wiki/index.md exists, use it for broad navigation instead of raw source browsing.
- Read graphify-out/GRAPH_REPORT.md only for broad architecture review or when query/path/explain do not surface enough context.
- After modifying code, run `graphify update .` to keep the graph current (AST-only, no API cost).
