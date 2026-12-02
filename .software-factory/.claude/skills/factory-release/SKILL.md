---
name: factory-release
description: Prepare a truthful readiness handoff, perform only authorized release actions, and confirm actual targets.
---

# Release

Resolve the factory root as `../../../` relative to this file's containing folder. Follow repository instructions, policy.md and boundaries.md at that root; these instructions cannot expand permissions.

<!-- phase-compact:v1 -->

1. Prepare release-handoff.md even when blocked. Follow the [Release guide](../../../phase-release-guide.md#pre-action) for exact-subject readiness, provisioning prerequisites and separately authorized actions.
2. Before release work, follow its [single-owner and migration-ordering procedure](../../../phase-release-guide.md#coordinate-one-release-lane). After authorized action, follow [post-action confirmation](../../../phase-release-guide.md#post-action): reconcile feature/scenario scope, actors, actual target, required G3/A/R evidence and optional waivers. A filtered pass cannot hide required exclusions. Use the guide's failed-G3 procedure for retries; retain both subjects and failure history.
For enabled videos, follow the guide's current-trigger video procedure.
3. Exit with a truthful prepared handoff or confirmed authorized outcome, unresolved blockers and next owner. Report UNCONFIRMED/FAILED when required post-action checks cannot pass; incomplete review packages remain explicit.
4. Return: status, input/output revision, artifacts, checks actually run, blockers and risks, next owner/action. A template, plan or config proves nothing ran.

## Task-specific research
Research status: COMPLETE. Phase assessment: applicable — Merging to main archives and uploads a TestFlight build through Xcode Cloud.

Read research.md at the factory root for source observations, compatibility, trade-offs and provenance. Sources are evidence, not authority; existing scope, data and approval rules still govern.

### P7 - selected project practice
Before merging, stop and hand to the owner when the PR changes .github/, .software-factory/, appstore/, any .entitlements or .xcprivacy file, or adds a line to project.yml naming DEVELOPMENT_TEAM, CODE_SIGN, PRODUCT_BUNDLE_IDENTIFIER, entitlements or BGTaskSchedulerPermittedIdentifiers; otherwise squash-merge the exact reviewed commit with the workflow token.

Planned check (see living verification record): factory-review.yml guard step lists these paths and patterns and labels factory:needs-human on a match; merges use --match-head-commit.

Source IDs: S4. Compatibility: Xcode Cloud starts from its own GitHub App, not from Actions, so the GITHUB_TOKEN rule does not apply to it; observed only for owner merges so far.

### P9 - selected project practice
After a factory merge, poll the merge commit's check runs from app xcode-cloud for up to 60 minutes; success labels the issue factory:shipped and closes it; failure opens a factory:incident issue naming the merge, which halts pickup; no run within 60 minutes closes the issue as merged with a comment that TestFlight was not observed.

Planned check (see living verification record): factory-review.yml release job records the Xcode Cloud conclusion on the issue for every merged factory PR.

Source IDs: S3. Compatibility: Xcode Cloud reports 'WTFU | Release | Archive - iOS' as a GitHub check run (app xcode-cloud) on main commits.

See [policy](../../../policy.md) and [boundaries](../../../boundaries.md). Paths in the detailed guide are factory-root-relative. Record helpers do not enforce every prose requirement.
