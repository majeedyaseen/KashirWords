/**
 * MOCK ONLY. Validation, publishing, rollback and the audit log of contracts/openapi.yaml for
 * STUDIO_API_MODE=mock. Follows docs/API_CONTRACT.md §7 closely enough to exercise the Studio:
 * what learners can reach from a learning path must be complete (errors), anything else is left
 * out with a warning. Not a reference implementation; no files or manifests are written.
 */
import { createHash } from "node:crypto";

import { http } from "msw";

import type {
  AuditPage,
  Lesson,
  Publication,
  PublishRequest,
  ValidationIssue,
  ValidationReport,
  Word,
} from "@/lib/api/types";
import { canPublish, canReadAuditLog } from "@/lib/auth/permissions";

import { recordAudit } from "./mock-audit";
import { mockStore, type MockSnapshot } from "./mock-content-store";
import { userForAccessToken } from "./mock-handlers";
import { error, issue, page, unauthorized, unprocessable } from "./mock-responses";

type EntityType = NonNullable<ValidationIssue["entityType"]>;
type Problem = [code: string, message: string, field?: string];

const live = <T extends { status: string }>(items: Map<string, T>) =>
  [...items.values()].filter((item) => item.status !== "archived");

function wordProblems(word: Word): Problem[] {
  const { assets } = mockStore();
  const problems: Problem[] = [];
  if (!word.translations.some((t) => t.language.toLowerCase().split("-")[0] === "en"))
    problems.push(["missing_translation", "Word has no English translation", "translations"]);
  if (word.writtenForms.length === 0)
    problems.push(["missing_written_form", "Word has no written form", "writtenForms"]);
  else if (word.writtenForms.every((f) => f.verificationStatus === "unverified"))
    problems.push(["unverified_written_form", "No written form is verified yet", "writtenForms"]);
  if (!word.audioAssetId)
    problems.push(["missing_audio", "Word has no pronunciation audio", "audioAssetId"]);
  else if (assets.get(word.audioAssetId)?.status !== "ready")
    problems.push(["missing_audio", "The recording has not finished uploading", "audioAssetId"]);
  return problems;
}

function lessonProblems(lesson: Lesson, complete: Set<string>, reachable: boolean): Problem[] {
  const store = mockStore();
  const problems: Problem[] = [];
  lesson.wordIds.forEach((id, i) => {
    if (store.words.get(id)?.status === "archived")
      problems.push(["broken_reference", "This word is archived.", `wordIds[${i}]`]);
    else if (!complete.has(id) && !reachable)
      problems.push(["incomplete_word", "This word is not complete yet", `wordIds[${i}]`]);
  });
  if (lesson.categoryId && store.categories.get(lesson.categoryId)?.status === "archived")
    problems.push(["broken_reference", "The category is archived.", "categoryId"]);
  if (lesson.exerciseSequence.length === 0)
    problems.push(["empty_lesson", "Lesson has no exercises", "exerciseSequence"]);
  lesson.exerciseSequence.forEach((step, i) => {
    const needed = step.type === "wordDiscovery" || step.type === "reviewChallenge" ? 1 : 2;
    if (lesson.wordIds.length < needed)
      problems.push([
        "insufficient_words",
        `${step.type} needs at least ${needed} usable words; the lesson has ${lesson.wordIds.length}`,
        `exerciseSequence[${i}]`,
      ]);
  });
  return problems;
}

/** The report and what would be published. */
export function reviewDraft(): { report: ValidationReport; content: MockSnapshot } {
  const store = mockStore();
  const issues: ValidationIssue[] = [];
  const add = (
    severity: ValidationIssue["severity"],
    entityType: EntityType,
    entityId: string,
    [code, message, field]: Problem,
  ) => issues.push({ severity, code, message, entityType, entityId, ...(field && { field }) });
  const report = (problems: Problem[], type: EntityType, id: string, reachable: boolean) =>
    problems.forEach(([code, message, field]) =>
      add(reachable ? "error" : "warning", type, id, [
        code,
        reachable ? message : `${message} (not in a learning path; left out)`,
        field,
      ]),
    );

  const paths = live(store.learningPaths);
  const liveLessons = new Map(live(store.lessons).map((l) => [l.id, l]));
  const reachableLessons = new Set(
    paths.flatMap((p) => p.units.flatMap((u) => u.lessonIds)).filter((id) => liveLessons.has(id)),
  );
  const reachableWords = new Set(
    [...reachableLessons].flatMap((id) => liveLessons.get(id)!.wordIds),
  );

  const words = live(store.words).filter((word) => {
    const problems = wordProblems(word);
    report(problems, "word", word.id, reachableWords.has(word.id));
    if (problems.length) return false;
    word.writtenForms.forEach((form, i) => {
      if (form.verificationStatus === "unverified")
        add("warning", "word", word.id, [
          "unverified_written_form",
          `This ${form.script} form is not verified yet; it is left out`,
          `writtenForms[${i}]`,
        ]);
    });
    if (!word.visual && !word.imageAssetIds?.length)
      add("warning", "word", word.id, [
        "missing_image",
        "Word has no image or visual; exercises that show pictures skip it",
        "imageAssetIds",
      ]);
    return true;
  });
  const complete = new Set(words.map((w) => w.id));

  const lessons = [...liveLessons.values()].filter((lesson) => {
    const reachable = reachableLessons.has(lesson.id);
    const problems = lessonProblems(lesson, complete, reachable);
    report(problems, "lesson", lesson.id, reachable);
    if (problems.length) return false;
    if (!reachable)
      add("warning", "lesson", lesson.id, [
        "not_in_learning_path",
        "Learners cannot open this lesson: it is in no learning path",
      ]);
    return true;
  });

  for (const path of paths)
    path.units.forEach((unit, u) => {
      if (store.categories.get(unit.categoryId)?.status === "archived")
        add("error", "learningPath", path.id, [
          "broken_reference",
          "The category is archived. Choose another one or restore it.",
          `units[${u}].categoryId`,
        ]);
      if (unit.lessonIds.length === 0)
        add("warning", "learningPath", path.id, [
          "empty_unit",
          "This unit has no lessons; learners do not see it",
          `units[${u}].lessonIds`,
        ]);
    });
  if (reachableLessons.size === 0)
    issues.push({
      severity: "error",
      code: "nothing_to_publish",
      message: "No learning path contains a lesson",
    });

  const all = [store.words, store.categories, store.lessons, store.learningPaths];
  return {
    report: {
      valid: !issues.some((i) => i.severity === "error"),
      // Nothing is ever deleted, so the sum of revisions grows with every draft change.
      draftRevision: all
        .flatMap((items) => [...items.values()])
        .reduce((sum, item) => sum + item.revision, 0),
      issues: [
        ...issues.filter((i) => i.severity === "error"),
        ...issues.filter((i) => i.severity === "warning"),
      ],
    },
    content: structuredClone({
      words: words.map((word) => ({
        ...word,
        notes: null,
        writtenForms: word.writtenForms.filter((f) => f.verificationStatus !== "unverified"),
      })),
      categories: live(store.categories),
      lessons,
      learningPaths: paths,
    }),
  };
}

/** Status and bookkeeping aside, is this the same content? */
const contentOf = (item: object) =>
  JSON.stringify({ ...item, status: undefined, revision: undefined, updatedAt: undefined });

function activate(
  request: Request,
  content: MockSnapshot,
  notes: string,
  rolledBackFromVersion: number | null,
): Publication {
  const store = mockStore();
  const draft = reviewDraft().content;
  const version = Math.max(0, ...store.publications.map((p) => p.version)) + 1;
  const hash = (part: string) =>
    createHash("sha256")
      .update(`${part}:${version}:${JSON.stringify(content)}`)
      .digest("hex");
  const publication: Publication = {
    version,
    publishedAt: new Date().toISOString(),
    publishedBy: userForAccessToken(request)?.id ?? null,
    notes: notes.trim(),
    packageSha256: hash("package"),
    manifestSha256: hash("manifest"),
    rolledBackFromVersion,
    isActive: true,
  };
  store.publications = [publication, ...store.publications.map((p) => ({ ...p, isActive: false }))];
  store.snapshots.set(version, structuredClone(content));

  // `published` = learners now get exactly this item's draft content.
  const update = <T extends { id: string; status: string }>(
    items: Map<string, T>,
    drafts: T[],
    published: T[],
  ) => {
    const current = new Map(published.map((item) => [item.id, contentOf(item)]));
    const same = new Set(
      drafts.filter((item) => current.get(item.id) === contentOf(item)).map((item) => item.id),
    );
    for (const [id, item] of items)
      if (item.status !== "archived")
        items.set(id, { ...item, status: same.has(id) ? "published" : "draft" });
  };
  update(store.words, draft.words, content.words);
  update(store.categories, draft.categories, content.categories);
  update(store.lessons, draft.lessons, content.lessons);
  update(store.learningPaths, draft.learningPaths, content.learningPaths);

  recordAudit(
    request,
    rolledBackFromVersion ? "publication.rolledBack" : "publication.published",
    "publication",
    crypto.randomUUID(),
    null,
    publication,
  );
  return publication;
}

const notesProblem = (notes: unknown) =>
  typeof notes !== "string" || !notes.trim() || notes.length > 2000
    ? unprocessable([issue("notes", "Enter 1 to 2000 characters.", "publication")])
    : undefined;

export function createMockPublishingHandlers(baseUrl: string) {
  const url = (path: string) => `${baseUrl}${path}`;
  const publisherOnly = (request: Request) => {
    const user = userForAccessToken(request);
    if (!user) return unauthorized();
    if (!canPublish(user.roles)) return error(403, "forbidden", "Your role cannot publish.");
    return undefined;
  };
  return [
    http.post(url("/admin/content/validate"), ({ request }) =>
      userForAccessToken(request)
        ? Response.json(reviewDraft().report satisfies ValidationReport)
        : unauthorized(),
    ),

    http.post(url("/admin/content/publish"), async ({ request }) => {
      const refused = publisherOnly(request);
      if (refused) return refused;
      const input = (await request.json()) as PublishRequest;
      const invalid = notesProblem(input.notes);
      if (invalid) return invalid;
      const { report, content } = reviewDraft();
      if (
        input.expectedDraftRevision != null &&
        input.expectedDraftRevision !== report.draftRevision
      )
        return error(
          409,
          "draft_changed",
          "The draft has changed since you checked it. Validate again.",
        );
      if (!report.valid) return Response.json(report satisfies ValidationReport, { status: 422 });
      return Response.json(activate(request, content, input.notes, null) satisfies Publication, {
        status: 201,
      });
    }),

    http.get(url("/admin/content/publications"), ({ request }) =>
      userForAccessToken(request)
        ? Response.json(mockStore().publications satisfies Publication[])
        : unauthorized(),
    ),

    http.post(url("/admin/content/publications/:version/rollback"), async ({ request, params }) => {
      const refused = publisherOnly(request);
      if (refused) return refused;
      const { notes } = (await request.json()) as { notes: string };
      const invalid = notesProblem(notes);
      if (invalid) return invalid;
      const version = Number(params.version);
      const snapshot = mockStore().snapshots.get(version);
      if (!snapshot) return error(404, "not_found", "No such version.");
      return Response.json(activate(request, snapshot, notes, version) satisfies Publication, {
        status: 201,
      });
    }),

    http.get(url("/admin/audit-log"), ({ request }) => {
      const user = userForAccessToken(request);
      if (!user) return unauthorized();
      if (!canReadAuditLog(user.roles))
        return error(403, "forbidden", "Your role cannot read the audit log.");
      const params = new URL(request.url).searchParams;
      const entries = mockStore()
        .audit.filter((e) => !params.get("entityType") || e.entityType === params.get("entityType"))
        .filter((e) => !params.get("entityId") || e.entityId === params.get("entityId"))
        .filter((e) => !params.get("actorId") || e.actor.userId === params.get("actorId"));
      return Response.json(page(entries, params) satisfies AuditPage);
    }),
  ];
}
