# Studio Implementation Brief — `apps/studio`

> **Authoritative source of truth:** [`MASTER_BUILD_PLAN.md`](MASTER_BUILD_PLAN.md) (§2, §6, §7, §10, §12).
> Also read: [`PROJECT_ORGANISATION.md`](PROJECT_ORGANISATION.md), [`CONTENT_INVENTORY.md`](CONTENT_INVENTORY.md),
> [`contracts/README.md`](../contracts/README.md), [`DECISIONS/`](DECISIONS/).
> If this brief conflicts with the master plan, the master plan wins — record it in an ADR.

## 1. Product scope

An internal, fast, accessible content-management web app for editors, reviewers and publishers:
login, role-aware navigation, operational dashboard (real counts only), vocabulary management
(written forms in Perso-Arabic / Devanagari / roman, translations, notes, categories, audio, images,
preview, duplicate detection), audio and image management with versioned replacement, category
management, lesson builder and learning-path editor, validation and publishing workflow with
history and rollback, and an audit-log view.

Out of scope: public marketing site, learner data or progress, any business rule the backend must
enforce (Studio mirrors validation for UX; the backend decides).

## 2. Technology stack

| Concern | Choice |
|---|---|
| Framework | Next.js (App Router) + TypeScript (strict) |
| Styling / components | Tailwind CSS + Radix UI primitives (shadcn/ui-style, accessible) |
| API types | `openapi-typescript` generated from `contracts/openapi.yaml` → `lib/api/schema.d.ts`; `openapi-fetch` client |
| Data fetching | Server Components + Route Handlers; TanStack Query for client-side mutations/optimistic UI |
| Forms | React Hook Form + Zod (schemas mirror the contract) |
| Auth | Backend-issued tokens kept in **httpOnly, Secure, SameSite=Lax cookies** by a Next.js BFF layer; browser JS never sees tokens |
| Uploads | Browser computes SHA-256 (Web Crypto) → `upload-intents` → direct PUT to presigned URL → `complete` |
| Tests | Vitest + Testing Library (unit/component), MSW (contract-based mocks), Playwright (E2E) |
| Lint / format | ESLint, Prettier, `tsc --noEmit` |
| Package manager | pnpm |

## 3. Architecture

```text
app/ (routes, layouts, server components)  →  features/<domain>/ (UI + hooks + zod forms)
                                                  ↓
                                lib/api/ (typed client, generated schema, error mapping)
                                                  ↓
                     app/api/** route handlers (BFF: attaches token from cookie, refreshes)
                                                  ↓
                                   Kashir Words API  /v1/auth/*  /v1/admin/*
```

- Every visible control performs a real backend operation, or is visibly marked "Not yet
  implemented" and disabled (master plan §6.9).
- Role-aware navigation hides what a role cannot do, but **the backend is the enforcement point**;
  403 responses are handled gracefully.
- Validation issues from `/admin/content/validate` are shown grouped by entity with deep links.
- Optimistic concurrency: send `If-Match` revision on PATCH; show a conflict dialog on 412.
- Mock mode (`STUDIO_API_MODE=mock`) uses MSW handlers built from `contracts/examples/`. A
  persistent banner says "MOCK DATA — not connected to the backend". Never default to mock.

## 4. Folder structure

```text
apps/studio/
├── app/
│   ├── (auth)/login/
│   ├── (studio)/layout.tsx             # shell, nav, role guard
│   ├── (studio)/dashboard/
│   ├── (studio)/words/  [id]/  new/
│   ├── (studio)/categories/
│   ├── (studio)/lessons/  [id]/
│   ├── (studio)/learning-paths/
│   ├── (studio)/assets/                # audio + images
│   ├── (studio)/publishing/            # validate, publish, history, rollback
│   ├── (studio)/audit-log/
│   └── api/                            # BFF route handlers (auth, proxy)
├── components/                         # design-system primitives (Button, Dialog, DataTable…)
├── features/                           # words/, categories/, lessons/, assets/, publishing/, auth/
├── lib/
│   ├── api/                            # schema.d.ts (generated), client.ts, errors.ts
│   ├── auth/                           # cookie session helpers
│   └── mocks/                          # MSW handlers from contracts/examples (opt-in only)
├── tests/  (unit/, e2e/)
├── .env.example
└── README.md
```

## 5. Responsibilities

- Everything in `apps/studio/**`; Studio section of root `README.md` and `.env.example`;
  editor side of `docs/CONTENT_WORKFLOW.md`; a Studio section in `docs/DESIGN_SYSTEM.md`.
- Never auto-generate translations, transliterations, script forms or pronunciations. Inputs for
  `Arab` text use `dir="rtl"` and a Nastaliq-capable font; `Deva` uses an appropriate font.
- Surface `verificationStatus` (legacy / unverified / verified) and make verifying an explicit action.

## 6. Dependencies

| Needs | From | When | Until then |
|---|---|---|---|
| Contract v1.0 + examples | Backend B1/B2 (I-1) | S2 | Generate types from v0.1 draft; regenerate on every contract merge |
| Auth + CRUD endpoints | Backend B2 | S2 integration | Labelled MSW mock mode |
| Upload, validate, publish | Backend B3 | S3 / I-2 | Labelled MSW mock mode |
| Admin account for local testing | Backend `create-admin` command | S2 | — |

## 7. Implementation milestones

Branch per milestone: `studio/<slug>`.

| ID | Milestone | Exit criteria |
|---|---|---|
| **S0** | `studio/m0-next-skeleton`: Next.js + TS strict + Tailwind + lint/format/test tooling in `apps/studio`, app shell, generated API types script (`pnpm gen:api`), env handling, README | `pnpm lint && pnpm typecheck && pnpm test && pnpm build` green |
| **S1** | `studio/m1-design-system-auth`: accessible primitives (forms, tables, dialogs, toasts, empty/loading/error states), login via BFF with httpOnly cookies, refresh rotation, logout, role-aware nav, mock mode with banner | Component tests; auth flow test against mock; axe checks clean |
| **S2** | `studio/m2-vocabulary-categories`: dashboard (real counts), words list (search, filter, pagination), word editor (written forms per script, translations, notes, categories, duplicate warning, preview), categories CRUD + ordering + archive | Form validation tests; against real backend B2 when available |
| **S3** | `studio/m3-assets`: audio upload (MP3 only, SHA-256, progress, preview playback, duration/size, replace-as-new-version), image upload (formats/size, preview, alt text, primary image, dimensions) | Upload tests incl. checksum failure; **Checkpoint I-2** |
| **S4** | `studio/m4-lessons-paths`: lesson builder (add/order words, exercise sequence, counts, difficulty, answer choices, reward config selection, preview), learning-path editor (units, lesson order, map location key) | Lesson validation tests |
| **S5** | `studio/m5-publishing`: validation results with deep links, missing audio/image + broken reference warnings, publish confirmation, version history, rollback-as-new-version, audit log view | Playwright E2E: login → create word → upload MP3 → add to lesson → validate → publish |

## 8. Testing requirements

From master plan §10 (Studio): authentication; form validation; word creation and editing; audio
upload and preview; image upload and preview; lesson creation; lesson validation; publishing;
permission enforcement (UI handles 403 and hides disallowed actions per role); error, loading and
empty states. Accessibility checks (axe) on each page. E2E tests run against the real local
backend for I-2; mock-mode tests are labelled as such.

Run before each report: `pnpm lint`, `pnpm typecheck`, `pnpm test`, `pnpm build`, and Playwright
where relevant. Include screenshots of new pages in the report.

## 9. Acceptance criteria

- Authorised editors manage words, categories, lessons, learning paths, audio and images.
- Uploads are checksum-verified and replace by new version, never in place.
- Validation results are clear; a partially valid lesson cannot be published.
- Publishing produces a new version; history and rollback work.
- No fabricated analytics; no dead buttons; no tokens accessible to browser JS.

## 10. Working independently

- Touch only `apps/studio/**` and your docs sections. Never edit `services/api`, the iOS app, or
  `contracts/**` directly — use a `contract/*` branch or a cross-stream request.
- Regenerate API types after every contract merge; a type error is a contract signal, not
  something to silence with `any`.
- Do not seed or invent Kashmiri content in fixtures beyond values in `CONTENT_INVENTORY.md`.

## 11. Integration requirements

- Talk only to `/v1/auth/*` and `/v1/admin/*` through the BFF; base URL from `STUDIO_API_BASE_URL`.
- Studio origin (`http://localhost:3000` locally) must be in the backend's `CORS_ALLOWED_ORIGINS`
  only if the browser calls the API directly (presigned uploads go to storage, not the API).
- MinIO bucket CORS must allow PUT from the Studio origin for presigned uploads — request this
  from the Backend stream.
