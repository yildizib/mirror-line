import { readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { CoverageReport } from 'monocart-coverage-reports';
import { transformWithEsbuild } from 'vite';
import type { FullResult, Reporter, TestCase, TestResult } from '@playwright/test/reporter';

const ownedFiles = () => ['src', 'scripts'].flatMap((directory) =>
  readdirSync(directory, { recursive: true })
    .map(String)
    .filter((file) => /\.(?:tsx?|mjs)$/.test(file))
    .map((file) => `${directory}/${file.replaceAll('\\', '/')}`),
);

export default class QualityReporter implements Reporter {
  private passed = 0;
  private invalid = 0;

  onBegin() {
    rmSync('build/coverage-input', { recursive: true, force: true });
    rmSync('build/coverage', { recursive: true, force: true });
  }

  onTestEnd(_test: TestCase, result: TestResult) {
    if (result.status === 'passed') this.passed += 1;
    else this.invalid += 1;
  }

  async onEnd(result: FullResult): Promise<{ status: 'passed' | 'failed' }> {
    try {
      if (result.status !== 'passed' || this.invalid || !this.passed) {
        throw new Error('Wireframe QA requires a complete passing run with zero skipped tests.');
      }
      const expected = ownedFiles();
      const report = new CoverageReport({
        name: 'MirrorLine wireframe — owned TypeScript/JavaScript',
        outputDir: 'build/coverage',
        reports: ['v8', 'lcovonly', 'console-summary'],
        sourcePath: (path, info) => {
          // Vite inline maps use source basenames; resolve against the entry,
          // retaining directories so equal basenames cannot alias each other.
          const mapped = !path.includes('/') && info.distFile
            ? join(dirname(info.distFile), path)
            : path;
          const normalized = mapped.replaceAll('\\', '/');
          return expected.find((file) => normalized === file || normalized.endsWith(`/${file}`)) ?? normalized;
        },
        sourceFilter: (path) => expected.includes(path),
        outputFilter: (entry) => expected.includes(entry.sourcePath),
        all: {
          dir: ['src', 'scripts'],
          filter: (path) => /\.(?:tsx?|mjs)$/.test(path),
          transformer: async (entry) => {
            const filename = fileURLToPath(entry.url);
            const transformed = await transformWithEsbuild(entry.source, filename, {
              sourcemap: 'external',
              jsx: 'automatic',
            });
            entry.source = transformed.code;
            entry.sourceMap = transformed.map;
          },
        },
      });
      for (const file of readdirSync('build/coverage-input')) {
        await report.add(JSON.parse(readFileSync(resolve('build/coverage-input', file), 'utf8')));
      }
      const coverage = await report.generate();
      if (!coverage) throw new Error('Wireframe coverage was not generated.');
      const measured = new Set(coverage.files.map((file) => file.sourcePath));
      const missing = expected.filter((file) => !measured.has(file));
      const lines = coverage.summary.lines;
      writeFileSync('build/coverage/quality-summary.json', JSON.stringify({
        passed: this.passed,
        skipped: 0,
        missingSources: missing,
        lines,
      }, null, 2));
      if (missing.length || !lines.total || lines.covered * 5 < lines.total * 4) {
        throw new Error(`Wireframe coverage must include every owned source and reach 80%: ${lines.pct}%; missing: ${missing.join(', ')}`);
      }
      return { status: 'passed' };
    } catch (error) {
      console.error(error);
      return { status: 'failed' };
    }
  }
}
