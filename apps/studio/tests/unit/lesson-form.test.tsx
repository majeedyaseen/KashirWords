import { render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { beforeEach, describe, expect, it, vi } from "vitest";

import { ToastProvider } from "@/components/ui/toast";
import { LessonForm } from "@/features/lessons/lesson-form";
import type { Category, Lesson, RewardConfiguration, Word } from "@/lib/api/types";

import { expectNoAxeViolations } from "./axe";

const saveLessonAction = vi.fn();
const router = { push: vi.fn(), refresh: vi.fn() };
vi.mock("@/features/lessons/actions", () => ({
  saveLessonAction: (...args: unknown[]) => saveLessonAction(...args),
}));
vi.mock("next/navigation", () => ({ useRouter: () => router }));

const categories: Category[] = [
  { id: "c1", title: "Fruits", sortOrder: 10, status: "published", revision: 1 },
];
const word = (id: string, english: string): Word => ({
  id,
  schemaVersion: 1,
  status: "published",
  writtenForms: [],
  translations: [{ language: "en", value: english }],
  categoryIds: ["c1"],
  imageAssetIds: [],
  audioAssetId: `a-${id}`,
  revision: 1,
  updatedAt: "2026-12-16T00:00:00Z",
});
const words = [word("w1", "Apple"), word("w2", "Banana"), word("w3", "Grapes")];
const rewards: RewardConfiguration = {
  id: "11111111-1111-4111-8111-111111111111",
  xpPerCorrect: 10,
  perfectLessonBonus: 15,
  reviewBonus: 5,
  replayXpScale: 0,
  dailyGoalOptions: [10],
  starThresholds: [{ minimumAccuracy: 0.6, stars: 2 }],
};
const lesson: Lesson = {
  id: "l1",
  title: "Fruit basket",
  categoryId: "c1",
  wordIds: ["w1", "w2"],
  exerciseSequence: [
    {
      type: "quickChallenge",
      questionCount: 4,
      difficulty: "beginner",
      answerChoiceCount: 2,
      config: { seconds: 12 } as never,
    },
    { type: "memoryMatching", questionCount: 3, difficulty: "advanced" },
  ],
  entitlement: "free",
  status: "draft",
  revision: 1,
};

const renderForm = (props: Partial<Parameters<typeof LessonForm>[0]> = {}) =>
  render(
    <ToastProvider>
      <LessonForm categories={categories} words={words} rewards={rewards} {...props} />
    </ToastProvider>,
  );

beforeEach(() => {
  saveLessonAction.mockReset().mockResolvedValue({ ok: true, data: { ...lesson, id: "new" } });
  router.push.mockReset();
});

describe("LessonForm", () => {
  it("shows a stored lesson with totals and preview, and passes axe", async () => {
    const { container } = renderForm({ lesson });
    const preview = screen.getByRole("region", { name: "Preview" });
    expect(preview).toHaveTextContent("2 word(s) · 2 exercise(s) · 7 question(s)");
    expect(preview).toHaveTextContent("Up to 85 XP");
    expect(screen.getByRole("button", { name: "Save draft" })).toBeDisabled();
    await expectNoAxeViolations(container);
  });

  it("builds a new lesson: pick words, reorder, add an exercise, create", async () => {
    const user = userEvent.setup();
    renderForm();
    await user.type(screen.getByLabelText(/^Title/), "My lesson");
    await user.click(screen.getByRole("button", { name: "Add Apple" }));
    await user.click(screen.getByRole("button", { name: "Add Banana" }));
    expect(screen.queryByRole("button", { name: "Add Apple" })).not.toBeInTheDocument();
    await user.click(screen.getByRole("button", { name: "Move Banana up" }));
    await user.click(screen.getByRole("button", { name: "Add exercise" }));
    expect(screen.getByLabelText("Answer choices")).toBeDisabled();
    await user.selectOptions(screen.getByLabelText("Type"), "wordRecognition");
    await user.type(screen.getByLabelText("Answer choices"), "2");
    await user.click(screen.getByRole("button", { name: "Create draft" }));
    await waitFor(() => expect(router.push).toHaveBeenCalledWith("/lessons/new"));
    expect(saveLessonAction.mock.calls[0]).toMatchObject([
      null,
      {
        title: "My lesson",
        wordIds: ["w2", "w1"],
        exerciseSequence: [{ type: "wordRecognition", questionCount: 5, answerChoiceCount: 2 }],
      },
    ]);
  });

  it("keeps type-specific config with its exercise when reordering, drops it on type change", async () => {
    const user = userEvent.setup();
    renderForm({ lesson });
    await user.click(screen.getByRole("button", { name: "Move exercise 1 down" }));
    await user.click(screen.getByRole("button", { name: "Save draft" }));
    await waitFor(() => expect(saveLessonAction).toHaveBeenCalledTimes(1));
    const sequence = saveLessonAction.mock.calls[0]![1].exerciseSequence;
    expect(sequence[0].config).toBeUndefined();
    expect(sequence[1]).toMatchObject({ type: "quickChallenge", config: { seconds: 12 } });

    const second = screen.getByRole("group", { name: "Exercise 2" });
    await user.selectOptions(within(second).getByLabelText("Type"), "reviewChallenge");
    await user.click(screen.getByRole("button", { name: "Save draft" }));
    await waitFor(() => expect(saveLessonAction).toHaveBeenCalledTimes(2));
    expect(saveLessonAction.mock.calls[1]![1].exerciseSequence[1].config).toBeUndefined();
  });

  it("sends the loaded revision and explains a conflict", async () => {
    saveLessonAction.mockResolvedValue({ ok: false, kind: "conflict", message: "changed" });
    const user = userEvent.setup();
    renderForm({ lesson: { ...lesson, revision: 7 } });
    await user.type(screen.getByLabelText(/^Title/), "!");
    await user.click(screen.getByRole("button", { name: "Save draft" }));
    expect(
      await screen.findByRole("dialog", { name: "This lesson was changed by someone else" }),
    ).toBeInTheDocument();
    expect(saveLessonAction.mock.calls[0]![0]).toEqual({ id: "l1", revision: 7 });
    await user.click(screen.getByRole("button", { name: "Keep my edits on screen" }));
    expect(screen.getByLabelText(/^Title/)).toHaveValue("Fruit basket!");
  });

  it("blocks invalid lessons and shows API field errors", async () => {
    const user = userEvent.setup();
    renderForm();
    await user.click(screen.getByRole("button", { name: "Create draft" }));
    expect(await screen.findByText("Enter a title.")).toBeInTheDocument();
    expect(screen.getByText("Add at least one word.")).toBeInTheDocument();
    expect(saveLessonAction).not.toHaveBeenCalled();

    saveLessonAction.mockResolvedValue({
      ok: false,
      kind: "validation",
      message: "Some fields need attention.",
      fieldErrors: { title: "Title already used." },
    });
    await user.type(screen.getByLabelText(/^Title/), "X");
    await user.click(screen.getByRole("button", { name: "Add Apple" }));
    await user.click(screen.getByRole("button", { name: "Create draft" }));
    expect(await screen.findByText("Title already used.")).toBeInTheDocument();
  });
});
