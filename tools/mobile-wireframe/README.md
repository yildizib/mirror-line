# MirrorLine Mobile Wireframe Prototype

Deterministic, documentation-driven mobile wireframes for the MirrorLine Android
experience. The prototype is intentionally isolated from the production Flutter
application and does not call application services or remote endpoints.

## Commands

```bash
npm install
PLAYWRIGHT_BROWSERS_PATH=.playwright-browsers npx playwright install chromium
npm run dev
npm run validate
npm test
npm run artifact
```

The gallery opens at `http://localhost:5173/#/gallery?locale=tr`. Every screen
has a stable route:

```text
/#/screen/A03?variant=offline&locale=tr
```

`npm run artifact` generates `build/mirrorline-mobile-wireframes.zip`. Generated
screenshots and reports remain outside version control.

## Quality gate

Use Node.js 22.18 or newer. `npm test` requires every Playwright test to pass
with zero skips and at least 80% aggregate line coverage for this package.
Chromium V8 coverage is mapped back to owned sources under `src/` and `scripts/`;
unexecuted JavaScript/TypeScript sources remain in the denominator at zero.
Dependencies, generated bundles, CSS, and test infrastructure are excluded.
This package is assessed independently of the Flutter app and server.

Coverage HTML, LCOV, and the machine-readable quality summary are written to
`build/coverage/`. A missing report, empty test run, skipped test, missing owned
source, or coverage below the threshold fails the test command.

## Sources of truth

The prototype follows the approved documents under `docs/stitch-wireframe/`.
`03_SCREEN_MANIFEST.md` is parsed during validation. That command validates the
documented target inventory; Playwright checks the implemented prototype registry.
The prototype currently contains 90 IDs, while the target manifest contains 97.
The additional target IDs are A12, A13, A14, R08, P17, SS10, and X09, so a passing
prototype test run alone does not establish complete Flutter UI acceptance.
