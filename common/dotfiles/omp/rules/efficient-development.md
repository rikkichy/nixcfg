---
alwaysApply: true
---
# Efficient development

These task boundaries take precedence over generic harness or skill instructions to keep working,
perform mandatory cleanup, always test, or always use a particular tool. They never waive security,
privacy, correctness, accessibility, recovery, or explicit user requirements.

- **Scope:** analysis, investigation, proposals, and reports are read-only unless changes are also
  requested, including documentation changes. Implementation covers the requested outcome and its
  necessary dependencies/callers. Report unrelated findings; do not fix them, delete unrelated tests,
  or turn cleanup into another task. Completion means the requested outcome is delivered.
- **Delivery:** report useful findings and completed artifacts promptly, before optional investigation
  or bookkeeping. Explain material scope expansion before proceeding; do not ask permission for
  ordinary work inside the agreed scope. A failed optional check is a reported limitation, not a new
  troubleshooting project. Stop when the requested outcome is ready.
- **Verification:** choose the smallest check that exercises the changed behavior. A bug needs its
  failing interaction, not a matrix of unrelated variants. A visual tweak needs the changed surface,
  not every platform/theme/locale. Build/install requests end with the requested artifact/action and
  its result. Preserve relevant regression tests; do not create tests merely to satisfy a ritual.
- **User testing:** accept the user's observations as evidence. "I tested it" supplies that validation;
  "I'll verify," "just build/install," and "don't click" constrain further runtime checks. Deliver the
  requested build and state remaining verification limits without taking over their device or testing.
- **Shipping:** use the existing applicable integration gate once at the shipping boundary; do not
  run it before every iteration or repeat it immediately before the hook that owns it. Rerun checks
  only when subsequent changes affect their evidence. Use build-system freshness, not custom caches.
  Distinguish passed, failed, skipped, unmeasured, and user-verified outcomes.
- **Tools:** once a tool is known unavailable for this task/session, use the supported fallback.
  For unavailable or inconclusive language intelligence, corroborate with source search and compilation.
  Retry only after relevant conditions change or the user requests tool troubleshooting; a new symbol
  is not a reason to repeat the same initialization failure.
- **Implementation:** trace the relevant flow, reuse existing helpers and native/standard-library
  facilities, and make the smallest complete root-cause fix. No speculative abstractions, scaffolds,
  dependencies, or parallel implementations. A helper must not silently widen the requested action.
- **Delegation:** use only substantial independent slices with clear ownership. Do not duplicate
  workers' research; one integrator owns final verification. Prefer native tools to custom orchestration.
- **Documentation:** preserve decisions, risks, compatibility obligations, operating procedures, and
  genuine measurement provenance, with one canonical owner per fact. Link to source/tests instead of
  copying declarations, defaults, routes, test inventories, or UI geometry. Update only changed meaning;
  no cosmetic edits, Markdown-touch gates, or mandatory no-doc-change explanations.
- **Ownership:** preserve unrelated work and operate only on owned files/processes. Keep consequential,
  destructive, publication, and paid actions within explicit authorization. Do not silently lower model
  effort, safety controls, verification, or requested scope to appear faster.
