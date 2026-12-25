import { render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { beforeEach, describe, expect, it, vi } from "vitest";

import { ToastProvider } from "@/components/ui/toast";
import { PathEditor } from "@/features/learning-paths/path-editor";
import type { Category, LearningPath, Lesson } from "@/lib/api/types";

import { expectNoAxeViolations } from "./axe";

const saveLearningPathAction = vi.fn();
vi.mock("@/features/learning-paths/actions", () => ({
  saveLearningPathAction: (...args: unknown[]) => saveLearningPathAction(...args),
}));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn(), refresh: vi.fn() }) }));

const categories: Category[] = [
  { id: "c1", title: "Fruits", sortOrder: 10, status: "published", revision: 1 },
  { id: "c2", title: "Colors", sortOrder: 20, status: "published", revision: 1 },
];
const lesson = (id: string, title: string, categoryId: string): Lesson => ({
  id,
  title,
  categoryId,
  wordIds: ["w"],
  exerciseSequence: [],
  entitlement: "free",
  status: "published",
  revision: 1,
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
    status: "published",
    revision: 3,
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

beforeEach(() => {
  saveLearningPathAction.mockReset().mockImplementation(async (target, input) => ({
    ok: true,
    data: {
      id: target?.id ?? "new",
      title: input.title,
      status: "draft",
      revision: (target?.revision ?? 0) + 1,
      units: input.units.map((u: object, sortOrder: number) => ({
        id: `u-${sortOrder}`,
        ...u,
        sortOrder,
      })),
    },
  }));
});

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
    await waitFor(() => expect(saveLearningPathAction).toHaveBeenCalledOnce());
    const [target, input] = saveLearningPathAction.mock.calls[0]!;
    expect(target).toEqual({ id: "p1", revision: 3 });
    expect(
      input.units.map((u: { id: string; lessonIds: string[] }) => [u.id, u.lessonIds]),
    ).toEqual([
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
    saveLearningPathAction.mockResolvedValue({
      ok: false,
      kind: "validation",
      message: "Some fields need attention.",
      fieldErrors: { "units.1.locationKey": "Use a camelCase key." },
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

  it("creates a path without sending local ids", async () => {
    const user = userEvent.setup();
    renderEditor([]);
    await user.click(screen.getByRole("button", { name: "Create a learning path" }));
    await user.type(screen.getByLabelText(/^Learning path title/), "New path");
    await user.click(screen.getByRole("button", { name: "Add unit" }));
    await user.type(screen.getByLabelText(/^Unit title/), "Start");
    await user.click(saveButton());
    await waitFor(() => expect(saveButton()).toBeDisabled());
    expect(saveLearningPathAction).toHaveBeenCalledWith(null, {
      title: "New path",
      units: [{ title: "Start", categoryId: "", locationKey: null, lessonIds: [] }],
    });
  });

  it("explains a conflict and keeps the edits", async () => {
    saveLearningPathAction.mockResolvedValue({ ok: false, kind: "conflict", message: "changed" });
    const user = userEvent.setup();
    renderEditor();
    await user.click(screen.getByRole("button", { name: "Move unit 2 up" }));
    await user.click(saveButton());
    await user.click(await screen.findByRole("button", { name: "Keep my edits on screen" }));
    expect(screen.getByRole("listitem", { name: "Unit 1" })).toHaveTextContent("Colors");
    expect(saveButton()).toBeEnabled();
  });
});
