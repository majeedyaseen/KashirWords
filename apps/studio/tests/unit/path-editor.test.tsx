import { render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { beforeEach, describe, expect, it, vi } from "vitest";

import { ToastProvider } from "@/components/ui/toast";
import { PathEditor } from "@/features/learning-paths/path-editor";
import type { Category, LearningPath, Lesson } from "@/lib/api/types";

import { expectNoAxeViolations } from "./axe";

const saveLearningPathsAction = vi.fn();
vi.mock("@/features/learning-paths/actions", () => ({
  saveLearningPathsAction: (...args: unknown[]) => saveLearningPathsAction(...args),
}));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn(), refresh: vi.fn() }) }));

const categories: Category[] = [
  { id: "c1", title: "Fruits", sortOrder: 10, status: "published" },
  { id: "c2", title: "Colors", sortOrder: 20, status: "published" },
];
const lesson = (id: string, title: string, categoryId: string): Lesson => ({
  id,
  title,
  categoryId,
  wordIds: ["w"],
  exerciseSequence: [],
  entitlement: "free",
  status: "published",
});
const lessons = [
  lesson("l1", "First", "c1"),
  lesson("l2", "Second", "c1"),
  lesson("l3", "Loose", "c2"),
];
const unit = (
  id: string,
  title: string,
  categoryId: string,
  lessonIds: string[],
  sortOrder: number,
) => ({
  id,
  title,
  categoryId,
  lessonIds,
  sortOrder,
  locationKey: null,
});
// Deliberately stored out of order.
const paths: LearningPath[] = [
  {
    id: "p1",
    title: "Basics",
    units: [unit("u2", "Colors", "c2", [], 20), unit("u1", "Fruits", "c1", ["l1", "l2"], 10)],
  },
];
const renderEditor = (initialPaths = paths) =>
  render(
    <ToastProvider>
      <PathEditor initialPaths={initialPaths} lessons={lessons} categories={categories} />
    </ToastProvider>,
  );
const saveButton = () => screen.getByRole("button", { name: "Save learning paths" });

beforeEach(() =>
  saveLearningPathsAction.mockReset().mockResolvedValue({ ok: true, data: undefined }),
);

describe("PathEditor", () => {
  it("shows units in sort order with warnings, and passes axe", async () => {
    const { container } = renderEditor();
    expect(screen.getByRole("listitem", { name: "Unit 1" })).toHaveTextContent("Fruits");
    expect(screen.getByText(/learners never reach them: Loose\./)).toBeInTheDocument();
    expect(saveButton()).toBeDisabled();
    await expectNoAxeViolations(container);
  });

  it("places and reorders lessons, moves units and saves the structure", async () => {
    const user = userEvent.setup();
    renderEditor();
    await user.click(screen.getByRole("button", { name: "Move Second up" }));
    const colors = screen.getByRole("listitem", { name: "Unit 2" });
    await user.selectOptions(within(colors).getByLabelText("Add a lesson to unit 2"), "l3");
    await user.click(within(colors).getByRole("button", { name: "Add lesson" }));
    await user.click(screen.getByRole("button", { name: "Move unit 2 up" }));
    await user.click(saveButton());
    await waitFor(() => expect(saveLearningPathsAction).toHaveBeenCalledOnce());
    const [saved] = saveLearningPathsAction.mock.calls[0]![0] as LearningPath[];
    expect(saved!.units.map((u) => [u.id, u.lessonIds])).toEqual([
      ["u2", ["l3"]],
      ["u1", ["l2", "l1"]],
    ]);
    await waitFor(() => expect(saveButton()).toBeDisabled());
  });

  it("confirms before removing a unit, and can discard changes", async () => {
    const user = userEvent.setup();
    renderEditor();
    await user.click(screen.getByRole("button", { name: "Remove unit 1" }));
    await user.click(
      within(await screen.findByRole("dialog")).getByRole("button", { name: "Remove unit" }),
    );
    await waitFor(() => expect(screen.queryByRole("listitem", { name: "Unit 2" })).toBeNull());
    await user.click(screen.getByRole("button", { name: "Discard changes" }));
    expect(screen.getByRole("listitem", { name: "Unit 2" })).toBeInTheDocument();
  });

  it("shows field errors on the right unit", async () => {
    saveLearningPathsAction.mockResolvedValue({
      ok: false,
      kind: "validation",
      message: "Some fields need attention.",
      fieldErrors: { "0.units.1.locationKey": "Use a camelCase key." },
    });
    const user = userEvent.setup();
    renderEditor();
    await user.type(
      within(screen.getByRole("listitem", { name: "Unit 2" })).getByLabelText("Map location key"),
      "Bad key",
    );
    await user.click(saveButton());
    expect(
      await within(screen.getByRole("listitem", { name: "Unit 2" })).findByText(
        "Use a camelCase key.",
      ),
    ).toBeInTheDocument();
  });

  it("can start a path when none exists", async () => {
    renderEditor([]);
    await userEvent.click(screen.getByRole("button", { name: "Create a learning path" }));
    expect(screen.getByLabelText(/^Learning path title/)).toBeInTheDocument();
  });
});
