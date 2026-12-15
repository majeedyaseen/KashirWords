# KASHIR WORDS — MASTER PRODUCT BUILD PLAN
## Premium SwiftUI learning game + server platform + content management studio

**Purpose:** This document is the source of truth for building Kashir Words as three connected products from scratch:

1. **Kashir Words iOS** — a polished, native SwiftUI learning game for children.
2. **Kashir Words Backend** — APIs, database, authentication, content delivery, asset management and progress synchronisation.
3. **Kashir Words Studio** — a web admin dashboard for managing vocabulary, recordings, images, lessons, learning paths and publishing content.

The goal is not to produce three disconnected prototypes. Build one coherent product with clear contracts between the iOS app, backend and admin dashboard.

---

# 1. Product vision

Kashir Words should make learning Kashmiri feel like exploring a beautiful interactive world.

A child opens the app and enters an illustrated Kashmiri landscape. A memorable mascot welcomes them. They explore locations, listen to Kashmiri words, identify pictures, match vocabulary, complete challenges and unlock new places.

The experience should have the engagement, motion quality and interaction craftsmanship of a premium consumer game, while remaining age-appropriate, accessible and educational.

The product must also be operationally manageable: an authorised editor should be able to add a word, upload its pronunciation audio, attach an image, add it to a lesson and publish it without an iOS App Store release.

## Product principles

- Native, polished and delightful on iPhone.
- Kashmiri cultural identity, not a generic language-app template.
- Offline-first learning.
- Server-managed content.
- No invented Kashmiri translations or pronunciations.
- Safe, positive and age-appropriate gamification.
- Maintainable architecture and documented APIs.
- No fake backend integrations or hardcoded production assumptions.

---

# 2. Technology decisions

Use the following as the initial recommended stack. Document any proposed change and its trade-offs before adopting it.

| Area | Technology |
|---|---|
| iOS | Swift 6, SwiftUI |
| iOS architecture | MVVM with repository and service boundaries |
| Backend | Swift + Vapor |
| Database | PostgreSQL |
| Database migrations | Fluent migrations |
| Asset storage | S3-compatible object storage |
| Asset delivery | CDN in front of object storage |
| Admin dashboard | Next.js + TypeScript |
| Admin styling | Tailwind CSS and an accessible component system |
| API | REST, JSON, versioned under `/v1` |
| API contract | OpenAPI |
| Authentication | Secure, short-lived access tokens and refresh-token rotation |
| iOS local data | SwiftData or a well-justified local persistence layer |
| Local assets | App container file storage with metadata in the local database |
| Backend deployment | Docker |
| CI | Automated build, lint, migration and test pipelines |
| Observability | Structured logs, error reporting, health checks and metrics |

Do not introduce microservices initially. Build a modular monolith backend with clear domain boundaries. It is easier to develop, deploy and operate at this stage.

Use managed PostgreSQL and object storage in production where practical. Never store uploaded MP3 or image binaries directly in PostgreSQL.

Do not commit credentials, signing keys, production secrets or `.env` files.

---

# 3. Repository and project organisation

Create one monorepo with independent applications and shared documentation.

```text
kashir-words/
├── apps/
│   ├── ios/
│   │   ├── KashirWords.xcodeproj
│   │   ├── KashirWords/
│   │   ├── KashirWordsTests/
│   │   └── README.md
│   └── studio/
│       ├── app/
│       ├── components/
│       ├── features/
│       ├── lib/
│       ├── tests/
│       └── README.md
├── services/
│   └── api/
│       ├── Sources/
│       ├── Tests/
│       ├── Migrations/
│       └── README.md
├── contracts/
│   ├── openapi.yaml
│   ├── schemas/
│   └── examples/
├── docs/
│   ├── PRODUCT_REQUIREMENTS.md
│   ├── SYSTEM_ARCHITECTURE.md
│   ├── DATA_MODEL.md
│   ├── API_CONTRACT.md
│   ├── CONTENT_WORKFLOW.md
│   ├── OFFLINE_SYNC.md
│   ├── SECURITY.md
│   ├── DEPLOYMENT.md
│   ├── DESIGN_SYSTEM.md
│   └── DECISIONS/
├── infra/
│   ├── docker/
│   ├── local-development/
│   └── deployment/
├── scripts/
├── .gitignore
├── .env.example
└── README.md
```

Adapt the existing iOS project into `apps/ios` carefully. Preserve its source content and assets before moving or restructuring anything. Do not overwrite or delete the existing project as a shortcut.

Keep API contracts in `contracts/` as the shared agreement between the backend, Studio and iOS app. Do not duplicate incompatible definitions in each application.

---

# 4. Product A — Kashir Words iOS

## 4.1 Design direction

Create a premium illustrated Kashmiri world inspired by:

- Dal Lake and houseboats.
- Snow-covered Himalayan mountains.
- Chinar trees and autumn leaves.
- Kashmiri gardens and flowers.
- Traditional wooden architecture.
- Mountain villages and meadows.

The design must feel art-directed. Avoid generic educational cards, repetitive rounded rectangles, excessive pastel colours, random floating shapes and screens dominated by SF Symbols.

Use layered landscapes, depth, atmospheric lighting, rich but controlled colour, custom typography, foreground elements and subtle environmental movement.

Study the supplied App Store reference for interaction craftsmanship and motion quality:

https://apps.apple.com/in/app/who-goes-party-games/id6777402559

Use it as a quality reference only. Do not copy its branding, artwork, layouts or assets.

## 4.2 Mascot

Create an original Kashir Words character with a memorable silhouette and personality. It must be drawn and animated natively using SwiftUI shapes, paths, gradients and custom drawing.

Required states:

- Idle, breathing and blinking.
- Looking around.
- Waving.
- Thinking.
- Surprised.
- Encouraging.
- Jumping.
- Dancing.
- Celebrating.

Use coordinated animation with anticipation, movement, follow-through and settling. Do not make a simple circle with eyes or use an emoji as the character.

## 4.3 Learning journey

Create an illustrated, vertically scrolling adventure map. Represent the six original learning categories and twelve existing lessons in the new visual world.

Possible locations include Dal Lake, Chinar Garden, Snowy Mountains, Kashmiri Village, Flower Meadows and Himalayan Adventure.

Provide distinct lesson states:

- Locked.
- Available.
- In progress.
- Completed.
- Perfectly completed.

Completing a lesson can reveal a new path, illuminate a location or animate flowers and environmental elements.

## 4.4 Gameplay

Build a reusable exercise engine that renders supported exercise types from server-provided configuration.

Initial exercise types:

1. Picture recognition.
2. Listen and identify.
3. Word recognition.
4. Audio matching.
5. Memory matching.
6. Drag-and-drop word matching.
7. Word discovery.
8. Quick challenge.
9. Review challenge.

Do not force every type into every lesson. Only generate exercises supported by the available content and learning mode.

Preserve two learning modes:

- **Pictures:** prioritise images, listening and visual recognition.
- **Words:** prioritise written vocabulary, matching and word recognition.

Only use verified lexicon entries and their associated recordings. If a content item lacks a reliable written form, pronunciation or image, do not invent one.

## 4.5 Motion design

Motion quality is a core acceptance criterion, not a finishing detail.

Use native SwiftUI capabilities such as:

- KeyframeAnimator and PhaseAnimator.
- Custom Animatable shapes and modifiers.
- GeometryEffect.
- matchedGeometryEffect.
- Canvas particle effects.
- 3D transforms and perspective.
- Gesture-driven interactions.
- Carefully tuned spring animations.
- TimelineView for controlled ambient motion.

Create reusable motion components and a coherent motion system.

Required interactions:

- Tactile lesson selection and expansion.
- 3D card flip and reveal.
- Drag, snap and match.
- Correct-answer transformation and celebration.
- Gentle incorrect-answer feedback.
- XP travelling towards the counter.
- Stars appearing and collecting.
- Full-screen lesson completion.
- Achievement reveal and location unlock.
- Environmental animation such as snowfall, rippling water and drifting leaves.

Do not simply apply `.spring()` to every view. Choreograph complete sequences with anticipation, main movement, follow-through and a purposeful end state.

## 4.6 Rewards and progression

Implement data-driven:

- XP.
- Three-star lesson ratings.
- Achievements.
- Daily learning goals.
- Streaks.
- Lesson unlocks.
- Review rewards.

Prevent duplicate reward events from repeated taps or replaying a completed action. Define scoring and reward rules centrally rather than inside SwiftUI views.

Keep streaks encouraging, not guilt-inducing. Avoid manipulative urgency and aggressive notifications.

## 4.7 Audio, haptics and accessibility

Use native audio playback and appropriate UIKit haptic feedback. Preserve pronunciation recordings. Provide clear replay controls and useful audio states.

Support VoiceOver, Dynamic Type where practical, sufficient contrast, large touch targets and Reduce Motion. Pause or reduce ambient animation when appropriate.

## 4.8 iOS architecture

Separate presentation, gameplay, content delivery, persistence and asset management.

Suggested boundaries:

- DesignSystem
- Environments
- Mascot
- Motion
- Home
- LearningPath
- Lessons
- Exercises
- Rewards
- Achievements
- Profile
- Content
- Networking
- Persistence
- Audio
- AssetCache
- Configuration

Use protocols and dependency injection. Avoid giant SwiftUI views and direct network requests from views.

---

# 5. Product B — Kashir Words Backend

Build the backend from scratch as a modular Vapor application.

## 5.1 Backend responsibilities

The backend owns:

- User and administrator authentication.
- Vocabulary and category records.
- Lessons and learning paths.
- Exercise configuration.
- Content publishing and versioning.
- Audio and image asset metadata.
- Upload authorisation.
- Feature and reward configuration.
- Entitlements configuration.
- User progress and synchronisation.
- Audit history for content changes.
- Admin permissions.

The backend provides content and configuration. It does not send executable code or arbitrary SwiftUI layouts.

## 5.2 Suggested domain modules

- Authentication
- Users
- RolesAndPermissions
- Lexicon
- Categories
- LearningPaths
- Lessons
- Exercises
- Assets
- ContentPublishing
- ContentManifest
- FeatureConfiguration
- RewardConfiguration
- Entitlements
- Progress
- Sync
- AuditLog

Keep the initial backend as a modular monolith. Separate modules by domain and enforce clear boundaries.

## 5.3 Database model

Design and document relational tables for at least:

- users
- roles
- user_roles
- refresh_tokens or sessions
- words
- word_translations
- categories
- word_category_assignments
- learning_paths
- learning_path_units
- lessons
- lesson_words
- exercises
- exercise_configurations
- assets
- lesson_asset_assignments
- content_versions
- content_publications
- feature_configurations
- reward_configurations
- achievements
- user_progress
- progress_events
- user_achievements
- audit_logs

Refine the schema where needed. Use stable UUID identifiers, timestamps, appropriate indexes, foreign keys and unique constraints.

Store structured content in normalised relational records where it benefits querying and editing. Use versioned JSON configuration for flexible exercise configuration where appropriate. Validate JSON against defined schemas.

Every published content package must have a stable version and a reproducible manifest.

## 5.4 Content lifecycle

Implement a safe publishing workflow:

1. Admin creates or edits content in draft state.
2. Backend validates required fields and asset references.
3. Admin previews the lesson and its exercises.
4. Admin publishes a new content version.
5. Backend generates a manifest and immutable published snapshot.
6. iOS clients discover the new version on sync.
7. Clients download and validate required assets.
8. Clients activate the new version only when it is complete and valid.

Support draft, published and archived states. Editing a published draft must not silently mutate content already being used by clients.

## 5.5 Asset storage

Store audio and image files in S3-compatible object storage, not in PostgreSQL.

Store metadata in the database:

- Asset ID.
- Asset type.
- Related word or lesson.
- Object key.
- MIME type.
- File size.
- Checksum.
- Version.
- Dimensions or duration where applicable.
- Publication status.
- Created and updated timestamps.

Use authorised uploads, preferably presigned upload URLs. Validate file type, size and checksum. Do not trust file extensions alone.

Serve published assets through a CDN or controlled delivery URL. Do not expose storage credentials to the iOS app or browser.

Support MP3 initially and define a clear policy for supported image formats and sizes.

## 5.6 API design

Use versioned REST endpoints under `/v1`.

Initial proposed endpoints:

### Authentication
- `POST /v1/auth/login`
- `POST /v1/auth/refresh`
- `POST /v1/auth/logout`
- `POST /v1/auth/register` if account creation is required

### Content
- `GET /v1/content/manifest`
- `GET /v1/content/lexicon`
- `GET /v1/content/categories`
- `GET /v1/content/learning-paths`
- `GET /v1/content/lessons/{id}`
- `GET /v1/content/versions/{version}`

### Admin content
- `POST /v1/admin/words`
- `PATCH /v1/admin/words/{id}`
- `POST /v1/admin/categories`
- `POST /v1/admin/lessons`
- `PATCH /v1/admin/lessons/{id}`
- `POST /v1/admin/assets/upload-intents`
- `POST /v1/admin/assets/{id}/complete`
- `POST /v1/admin/content/validate`
- `POST /v1/admin/content/publish`

### Configuration
- `GET /v1/config/features`
- `GET /v1/config/rewards`
- `GET /v1/config/entitlements`

### Progress
- `GET /v1/progress`
- `POST /v1/progress/sync`

These are proposed contracts, not existing endpoints. Refine them based on the final data model. Document authentication, authorisation, pagination, filtering, error responses, rate limits and version semantics.

Generate and maintain an OpenAPI specification. The Studio and iOS teams must use the same contract.

## 5.7 Progress synchronisation

The app must record progress locally even without an account or network connection.

Design progress events with:

- Unique event ID.
- User or installation identity as appropriate.
- Event type.
- Related lesson, word or exercise.
- Event timestamp.
- Payload version.
- Idempotency key.

The sync endpoint must safely handle retries and duplicate event submissions. Define conflict resolution and server reconciliation. Never award XP twice because a request was retried.

Do not store unnecessary child personal data. Design account and parental-consent requirements before enabling child accounts or collecting identifiable information.

## 5.8 Security and operations

Implement:

- Role-based access control.
- Secure password handling if passwords are supported.
- Token expiry and refresh rotation.
- Rate limiting.
- Input validation.
- File upload validation.
- Audit logs for admin actions.
- Secrets via environment or secret manager.
- Database backups and restore documentation.
- Health and readiness endpoints.
- Structured logging.
- Error monitoring.
- Database migrations.
- CORS restricted to the Studio's actual origins.
- HTTPS in deployed environments.

Do not place admin credentials or storage secrets in the iOS application.

---

# 6. Product C — Kashir Words Studio (Admin Dashboard)

Build a real web-based content management system from scratch using Next.js and TypeScript.

This is an internal operational tool, not a public marketing website.

It should be fast, clear and professional. Optimise for editors managing many words and lessons.

## 6.1 Dashboard

Show useful operational information:

- Total words.
- Total categories.
- Total lessons.
- Draft content.
- Published content version.
- Assets awaiting processing or validation.
- Recent publishing activity.

Do not show fabricated analytics. If metrics are not available, show a useful empty state.

## 6.2 Vocabulary management

Allow an authorised editor to:

- Create a Kashmiri word.
- Edit a word.
- Add the exact Kashmiri written form.
- Add translations and language labels.
- Add transliteration if verified.
- Assign categories.
- Add explanatory notes.
- Attach pronunciation audio.
- Attach images.
- Preview the word.
- Save as draft.
- Validate and publish.

Use stable word IDs. Do not use the word's spelling as its database identifier.

Support search, filtering, pagination and duplicate detection.

Never automatically invent translations or pronunciation.

## 6.3 Audio management

Allow editors to:

- Upload MP3 recordings.
- Associate a recording with a word.
- Preview playback.
- Replace an incorrect recording.
- View duration, file size and upload status.
- Validate file type and checksum.

A published asset should not be overwritten in place. Create a new asset version and update the relevant content publication.

## 6.4 Image management

Allow editors to:

- Upload images.
- Preview images.
- Associate images with words or lessons.
- Add alt text.
- Select a primary image.
- View dimensions and file size.
- Replace an image through a new version.

Validate file formats and sizes. Provide image cropping or appropriate variants if required.

## 6.5 Category management

Allow authorised editors to:

- Create and edit categories.
- Add titles and descriptions.
- Assign visual themes.
- Set ordering.
- Add a category illustration.
- Enable or archive categories.

## 6.6 Lesson and learning-path builder

Create a usable lesson editor where an admin can:

- Create lessons.
- Add existing words.
- Arrange word order.
- Configure supported exercise types.
- Set question counts and difficulty.
- Configure answer choices.
- Set XP and star rules through approved reward configuration.
- Preview the lesson.
- Save as draft.
- Validate.
- Publish.

Create a learning-path editor to organise categories, units and lessons into the Kashmiri adventure journey.

The backend must validate all referenced words and assets before publication.

## 6.7 Publishing workflow

Provide:

- Draft preview.
- Validation results.
- Missing audio or image warnings.
- Duplicate and broken-reference warnings.
- Publish confirmation.
- Published version history.
- Rollback to a previous published content snapshot, with a new version number.

Do not allow a partially valid lesson to be published.

## 6.8 Admin permissions

Start with sensible roles:

- Super Admin.
- Content Editor.
- Reviewer / Publisher.

Enforce permissions in the backend, not just by hiding dashboard buttons.

Record important changes in the audit log.

## 6.9 Dashboard quality

Use accessible forms, clear validation messages, loading states, empty states, confirmation dialogs and responsive layouts.

Avoid building a decorative dashboard with non-functional buttons. Every visible control must perform a real operation against the backend or be clearly marked as not yet implemented.

---

# 7. Shared content contract

The backend is the source of truth for published learning content.

The iOS app and Studio must use the same documented data model.

A simplified illustrative word object:

```json
{
  "id": "uuid",
  "schemaVersion": 1,
  "status": "published",
  "writtenForm": {
    "script": "confirmed-script-code",
    "value": "verified-kashmiri-word"
  },
  "translations": [
    {
      "language": "en",
      "value": "verified-translation"
    }
  ],
  "categoryIds": ["uuid"],
  "audioAssetId": "uuid",
  "imageAssetIds": ["uuid"],
  "contentVersion": 1
}
```

This is a structural example only. Do not use placeholder values as actual Kashmiri content. Define the supported Kashmiri script, transliteration conventions and language codes explicitly with verified source material.

A simplified lesson configuration:

```json
{
  "id": "uuid",
  "title": "Lesson title",
  "wordIds": ["uuid", "uuid"],
  "exerciseSequence": [
    {
      "type": "pictureRecognition",
      "questionCount": 3,
      "difficulty": "beginner"
    },
    {
      "type": "listenAndIdentify",
      "questionCount": 2,
      "difficulty": "beginner"
    }
  ],
  "rewardConfigurationId": "uuid"
}
```

The backend may configure supported exercise types, but the iOS app must validate that it supports each type. Unknown exercise types should fail gracefully and be excluded or reported, not crash the app.

Keep schemas versioned. Define required and optional fields, validation rules and migration behaviour.

---

# 8. Offline-first iOS content strategy

The iOS app must remain useful without internet access.

Implement this content lifecycle:

1. Launch using the latest valid local content.
2. Fetch the remote manifest when connectivity is available.
3. Compare content versions.
4. Fetch changed metadata and content.
5. Identify required audio and image assets.
6. Download assets according to the chosen policy.
7. Verify file size and checksum.
8. Store files in a versioned local cache.
9. Atomically activate the new content package.
10. Retain the previous valid package until activation succeeds.

Never delete the last valid package before a replacement has been verified.

Support:

- Bundled seed content on first install.
- Cached content on subsequent launches.
- Background or opportunistic updates where supported.
- On-demand asset downloads.
- Preloading the next lesson.
- Explicit downloadable learning packs if added later.
- Retry after interrupted downloads.
- Cache size management.

Use stable asset IDs and content versions. Do not rely on remote URLs as permanent identities.

The existing 61 bundled words and MP3 recordings should be imported as the initial seed content. Preserve them until the remote versions have been validated and the migration is proven.

---

# 9. Privacy, child safety and product policy

The app is designed for children. Privacy and safety must be considered before introducing accounts, analytics, advertising, subscriptions or social features.

- Collect the minimum information needed.
- Do not require a child's real name.
- Keep learning usable without an account where feasible.
- Put parent-facing settings behind an appropriate parental gate.
- Do not expose child progress publicly.
- Do not introduce behavioural advertising.
- Do not add open chat or public profiles.
- Review applicable child privacy laws and App Store requirements before launch.
- Obtain appropriate parental consent where required.
- Avoid manipulative streaks, timers and notifications.

Document data collected, purpose, retention, deletion and access controls.

---

# 10. Testing strategy

## iOS tests

Test:

- Content decoding.
- Content version migrations.
- Local repository behaviour.
- Remote repository behaviour using mocks.
- Offline launch.
- Asset checksum validation.
- Audio fallback.
- Exercise generation.
- Correct and incorrect answers.
- XP and star calculations.
- Duplicate reward prevention.
- Achievement unlocking.
- Progress persistence.
- Progress sync retry and idempotency.
- Both learning modes.
- Feature flags.
- Unknown exercise types.

Verify all 61 initial word entries and their MP3 mappings.

## Backend tests

Test:

- Authentication and permissions.
- CRUD operations.
- Database migrations.
- Content validation.
- Draft and publish workflow.
- Content manifest generation.
- Asset upload authorisation.
- Asset checksum validation.
- Version history.
- Progress sync idempotency.
- Invalid references.
- Role restrictions.

## Studio tests

Test:

- Authentication.
- Form validation.
- Word creation and editing.
- Audio upload and preview.
- Image upload and preview.
- Lesson creation.
- Lesson validation.
- Publishing.
- Permission enforcement.
- Error, loading and empty states.

## Integration tests

Test the complete journey:

1. Admin creates a word.
2. Admin uploads its audio and image.
3. Admin adds the word to a lesson.
4. Admin validates and publishes.
5. Backend generates a new content version.
6. iOS detects the update.
7. iOS downloads the metadata and assets.
8. Child completes the lesson offline.
9. Progress is saved locally.
10. Progress synchronises when connectivity returns.

This end-to-end flow is a major acceptance test.

---

# 11. Development and delivery phases

Do not ask Cursor to generate the entire platform in one unreviewed operation. Build in the following sequence, keeping the repository buildable after each phase.

## Phase 0 — Audit and foundation

- Inspect the existing iOS project and assets.
- Inventory the 61 words and all MP3 mappings.
- Confirm the six categories and twelve lessons.
- Create the monorepo.
- Create architecture and product documents.
- Define coding standards, environments and local setup.
- Establish the API contract approach.

**Exit criteria:** existing content is safely preserved, repository structure is documented and all three application boundaries are clear.

## Phase 1 — Backend foundation

- Create Vapor application.
- Configure PostgreSQL.
- Add migrations.
- Implement authentication and roles.
- Implement health endpoints.
- Add initial domain models.
- Add automated tests.
- Add Docker-based local development.

**Exit criteria:** backend starts locally, migrations run and protected endpoints are tested.

## Phase 2 — Content APIs and asset storage

- Implement words and categories.
- Implement lessons and learning paths.
- Implement asset metadata.
- Integrate object storage.
- Implement upload intents and validation.
- Implement content manifests and versioning.
- Generate OpenAPI documentation.

**Exit criteria:** content can be created and retrieved through tested APIs.

## Phase 3 — Studio foundation

- Create Next.js dashboard.
- Implement authentication.
- Implement role-aware navigation.
- Build dashboard overview.
- Build word and category management.
- Build audio and image uploads.
- Build lesson editor.
- Build validation and publishing.

**Exit criteria:** an editor can create and publish a valid lesson through the dashboard.

## Phase 4 — iOS architecture foundation

- Refactor the existing iOS project safely.
- Introduce content models and repositories.
- Import bundled seed content.
- Implement local persistence.
- Implement remote content client.
- Implement manifest comparison.
- Implement cache and asset managers.

**Exit criteria:** the app can load seed content locally and fetch content from a local development backend.

## Phase 5 — Premium iOS visual experience

- Establish design system.
- Create original mascot.
- Build illustrated Kashmiri environment.
- Build immersive home screen.
- Build learning path.
- Implement motion system.
- Validate screens in the simulator.

**Exit criteria:** the home screen and learning journey meet the visual quality bar before the full exercise catalogue is implemented.

## Phase 6 — Gameplay and rewards

- Build exercise engine.
- Implement initial exercise types.
- Implement scoring.
- Implement XP and stars.
- Implement achievements.
- Implement lesson completion.
- Implement both learning modes.

**Exit criteria:** the initial curriculum is playable end to end.

## Phase 7 — Offline and synchronisation

- Implement atomic content updates.
- Implement audio and image downloads.
- Implement checksum validation.
- Implement progress event queue.
- Implement idempotent sync.
- Test network interruptions and recovery.

**Exit criteria:** content updates safely and completed lessons remain playable offline.

## Phase 8 — Integration and release readiness

- Complete end-to-end tests.
- Inspect every iOS screen.
- Test Studio publishing.
- Test fresh install and upgrade.
- Test offline behaviour.
- Review privacy and security.
- Add deployment documentation.
- Prepare staging and production environments.

**Exit criteria:** the three products work together, critical tests pass and operational limitations are documented.

---

# 12. Cursor execution rules

Cursor must follow these rules throughout the project:

1. Inspect before modifying.
2. Make a plan before large changes.
3. Work in small, reviewable milestones.
4. Do not overwrite existing assets or source files without a verified migration.
5. Do not invent Kashmiri content.
6. Do not invent production endpoints or credentials.
7. Do not hardcode content that belongs in the backend.
8. Do not pretend mocked integrations are production integrations.
9. Do not use placeholder buttons for required features.
10. Do not declare visual work complete based only on compilation.
11. Build and run tests after each meaningful milestone.
12. Capture and inspect actual simulator screenshots for iOS visual work.
13. Keep OpenAPI and data contracts synchronised.
14. Keep setup instructions current.
15. Record significant architectural decisions in `docs/DECISIONS/`.
16. Clearly identify incomplete work and external dependencies.
17. Never delete the last valid local content package during sync.
18. Enforce permissions on the backend, not only in the frontend.
19. Do not commit secrets.
20. Do not proceed past a failed milestone without explaining and resolving the failure.

If a required external service is not configured, implement the integration boundary and a clearly labelled local development adapter. Do not claim that production storage, authentication or deployment is operational.

---

# 13. Definition of a successful product

Kashir Words is successful when all of the following are true:

### iOS
- Looks and feels like a professionally designed game.
- Has an original character and Kashmiri visual identity.
- Has polished motion and interactions.
- Has genuinely engaging learning exercises.
- Supports offline learning.
- Receives content from the backend.
- Saves progress reliably.

### Backend
- Owns published content and configuration.
- Has a versioned, documented API.
- Stores metadata in PostgreSQL.
- Stores binary assets in object storage.
- Has safe content publishing.
- Supports progress synchronisation.
- Enforces authentication and permissions.

### Studio
- Allows authorised editors to manage words.
- Supports audio and image uploads.
- Supports category and lesson management.
- Validates content before publishing.
- Publishes new content versions.
- Shows useful validation and error messages.

### End-to-end
An editor can add a new verified Kashmiri word, attach a recording and image, add it to a lesson and publish it. An iPhone can download the new content, make it available offline, play its recording and save the learner's progress.

No iOS App Store release should be required for ordinary vocabulary, lesson, audio or image updates.

---

# 14. Required final documentation

Maintain these documents as the implementation progresses:

- `README.md` — how to run all three applications.
- `docs/PRODUCT_REQUIREMENTS.md`
- `docs/SYSTEM_ARCHITECTURE.md`
- `docs/DATA_MODEL.md`
- `docs/API_CONTRACT.md`
- `docs/CONTENT_WORKFLOW.md`
- `docs/OFFLINE_SYNC.md`
- `docs/SECURITY.md`
- `docs/DEPLOYMENT.md`
- `docs/DESIGN_SYSTEM.md`
- `contracts/openapi.yaml`
- `.env.example`

At the end of every phase, report:

- What was implemented.
- Files added or modified.
- Commands and tests executed.
- Screenshots or other verification evidence.
- Known limitations.
- Next milestone.

---

# FINAL INSTRUCTION

Build Kashir Words as a real product platform, not three disconnected demos.

The iOS app must deliver an exceptional learning experience. The backend must reliably manage content and progress. The Studio must make it practical to continuously grow the Kashmiri curriculum.

Prioritise excellent product design, strong engineering boundaries, reliable offline behaviour and a genuinely usable content publishing workflow.

Do not attempt to impress by generating a huge amount of code in one pass. Demonstrate quality through working milestones, verified integration and careful iteration.

Start with Phase 0. Inspect the existing project, preserve the content, create the repository plan and document the architecture. Do not start implementing all three products before the foundation and contracts have been reviewed.
