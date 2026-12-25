# Studio design system

> Studio section of the design system. `docs/DESIGN_SYSTEM.md` is owned by the iOS stream and
> does not exist yet; this file is linked from there once it does (see Studio S1 report).

The Studio is a dense internal tool for editors: neutral surfaces, one accent, clear states.
Everything here is in `apps/studio/components/ui/` and covered by component tests with axe.

## Tokens (`app/globals.css`)

| Token                                | Use                                                                                   |
| ------------------------------------ | ------------------------------------------------------------------------------------- |
| `ink-50 … ink-950`                   | Text, borders, surfaces. Body text `ink-900`, secondary `ink-600` (AA on white/paper) |
| `paper`                              | App background                                                                        |
| `chinar-300/400/600/700`             | Single accent: brand label, focus rings (`chinar-600`)                                |
| `success-*`, `warning-*`, `danger-*` | Status tints (`-50/-100`) with `-800` text, `danger-700` for errors                   |
| `mock-400`                           | Reserved for the mock-mode banner. Never used for anything else                       |

Fonts are system stacks (no network at build). Kashmiri written forms use `font-nastaliq`
("Noto Nastaliq Urdu", "Jameel Noori Nastaleeq", "Gulzar", Naskh fallback) for `Arab`, rendered
right-to-left, and `font-devanagari` ("Noto Sans Devanagari", "Kohinoor Devanagari") for `Deva`.
Self-hosting a licensed Nastaliq face would remove platform differences (follow-up).

## Components

| Component                                                    | Notes                                                                                                                                                                                    |
| ------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Button`                                                     | `primary · secondary · danger · ghost`, `sm · md`. `loading` sets `aria-busy` and blocks clicks. `notImplemented` renders disabled with a "Not yet implemented" label (master plan §6.9) |
| `Input`, `Textarea`, `Select`                                | Native controls; `aria-invalid` turns the border red                                                                                                                                     |
| `FormField`                                                  | Label + control + hint + error. Wires `htmlFor`, `aria-describedby`, `aria-invalid`, `aria-required`                                                                                     |
| `Alert`                                                      | Inline message; `danger` uses `role="alert"`, others `role="status"`                                                                                                                     |
| `Badge`                                                      | Small status label (`neutral · success · warning · danger`)                                                                                                                              |
| `EmptyState`, `LoadingState`, `ErrorState`, `ForbiddenState` | Every data view uses one of these instead of blank space. `ForbiddenState` is shown for 403s                                                                                             |
| `DataTable`                                                  | Semantic table with screen-reader caption, loading and empty rows. Paging/sorting/filtering are API query parameters owned by the page                                                   |
| `Dialog`, `ConfirmDialog`                                    | Radix Dialog: focus trap, Escape, labelled title/description. `ConfirmDialog` keeps a busy confirm button until an async action settles                                                  |
| `ConflictDialog`                                             | Shown on 412: keep the edits on screen, or load the latest version. Used by words, lessons and learning paths                                                                            |
| `NotesDialog` (publishing)                                   | Confirmation with required notes for publish and rollback. A failure stays inside the dialog and keeps the notes                                                                         |
| `ToastProvider`, `useToast`                                  | Radix Toast for non-blocking confirmations (F8 focuses notifications)                                                                                                                    |
| `ScriptText`, `scriptAttributes`                             | Kashmiri written forms with `lang="ks-<Script>"`; `Arab` gets `dir="rtl"` and `font-nastaliq`, `Deva` gets `font-devanagari`                                                             |
| `VerificationBadge`, `StatusBadge`                           | Written-form verification (legacy / unverified / verified) and content status (draft / published / archived)                                                                             |
| `ApiErrorView`                                               | Failed API call → `ForbiddenState` for 403, otherwise `ErrorState` with a safe message and request id                                                                                    |
| `Progress`                                                   | Determinate progress bar with `role="progressbar"`, name and value text                                                                                                                  |
| `AssetUploadButton`                                          | Opens the file picker and runs the upload pipeline (ADR-0016); phases, progress and errors in a polite live region; `replacesAssetId` uploads a new version                              |
| `AssetDetails`, `AssetStatusBadge`                           | Asset metadata exactly as the API reports it; unknown values say "unknown"                                                                                                               |

## Rules

- Every visible control performs a real operation or is disabled and labelled "Not yet implemented".
- No fabricated numbers: views without data show an empty state that says where data will come from.
- Respect `prefers-reduced-motion` (spinners and skeletons stop animating).
- Mock mode is always visible: banner at the top of every page plus a sidebar note.
