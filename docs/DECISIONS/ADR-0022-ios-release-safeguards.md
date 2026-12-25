# ADR-0022: iOS release safeguards

Status: Accepted (iOS, M7)

## Context

The M7 review found three problems in the running app. In dark mode, text without its own colour was
white on white, among others on the grown-ups page. A child could leave the app through the contact
links on the profile. The app had no privacy manifest.

## Decision

- **Light only.** `UIUserInterfaceStyle` is `Light`. The colour-block palette (ADR-0019) has no dark
  version, and its contrast was checked in light only.
- **Links out of the app are always behind the grown-ups question**, whatever the `parentalGate`
  feature says. That feature still decides whether the learning notes need it too. The question is a
  multiplication; the old sum of small numbers was within a young learner's reach.
- **The privacy manifest declares what is sent when sync is on**, although Release sends nothing yet.
  Under-declaring after switching sync on would be the worse mistake.

## Consequences

- A dark palette is a design task of its own; remove the lock only together with it.
- The question keeps young children in the app. It does not verify a parent's identity or consent.
- `PRIVACY.md`, the manifest and the in-app texts change together; tests pin the manifest.
