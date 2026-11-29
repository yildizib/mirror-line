import { mkdirSync, writeFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { test as base, expect } from '@playwright/test';

export const test = base.extend<{ collectCoverage: void }>({
  collectCoverage: [async ({ page }, use) => {
    await page.coverage.startJSCoverage({ resetOnNavigation: false });
    await use();
    const entries = await page.coverage.stopJSCoverage();
    mkdirSync('build/coverage-input', { recursive: true });
    writeFileSync(
      `build/coverage-input/${randomUUID()}.json`,
      JSON.stringify(entries.filter((entry) =>
        entry.url.startsWith('http://127.0.0.1:4173/src/') &&
        /\.(?:ts|tsx)(?:\?|$)/.test(entry.url),
      )),
    );
  }, { auto: true }],
});

export { expect };
