# V1-300 delivery record

## Current handoff note

2026-12-15 — 2/8 tasks complete. The work branch is
`feature/300-primary-account-sessions`, based on Phase 1 merge `7756eda`.
The Pure Kotlin password and email verification policies are in place. Next:
T2a (2A), Android screens and navigation with emulator test data. T3 and T4
deliver the local server flow in 2B, then T4a and T5 complete session and
account controls in 2C. No PR is open.

## Targeted evidence

- The password policy accepts both approved separators and rejects short
  passwords, missing required character groups, and unsupported characters.
- `ktlintCheck`, `detekt`, and the account-core targeted test and Kover
  checks passed. Six tests passed with no failures or skips; 18/18
  account-core executable lines were covered.
- The verification policy covers ASCII code format, exact expiry and resend
  boundaries, failure limit, and rolling issuance limit. The persistence
  adapter must atomically preserve failed attempts across resend, invalidate
  replaced codes, and enqueue the email. That flow remains open under T3.

## Final acceptance

Pending K0–K3 on a fixed candidate.
