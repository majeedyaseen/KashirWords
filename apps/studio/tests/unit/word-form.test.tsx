import { render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { beforeEach, describe, expect, it, vi } from "vitest";

import { ToastProvider } from "@/components/ui/toast";
import { WordForm } from "@/features/words/word-form";
import type { Category, Word } from "@/lib/api/types";

import { expectNoAxeViolations } from "./axe";

const saveWordAction = vi.fn();
const findDuplicatesAction = vi.fn();
const router = { push: vi.fn(), refresh: vi.fn() };
vi.mock("@/features/words/actions", () => ({
  saveWordAction: (...args: unknown[]) => saveWordAction(...args),
  findDuplicatesAction: (...args: unknown[]) => findDuplicatesAction(...args),
}));
vi.mock("next/navigation", () => ({ useRouter: () => router }));

const categories: Category[] = [
  { id: "c1", title: "Fruits", sortOrder: 10, status: "published", revision: 1 },
  { id: "c2", title: "Colors", sortOrder: 20, status: "published", revision: 1 },
];
const word: Word = {
  id: "w1",
  legacyKey: "fruits.apple",
  schemaVersion: 1,
  status: "published",
  writtenForms: [{ script: "Latn", value: "Chount", verificationStatus: "legacy" }],
  translations: [{ language: "en", value: "Apple" }],
  notes: null,
  categoryIds: ["c1"],
  audioAssetId: "a1",
  imageAssetIds: [],
  visual: { kind: "emoji", value: "🍎" },
  revision: 4,
  updatedAt: "2026-12-16T00:00:00Z",
};

function renderForm(props: Partial<Parameters<typeof WordForm>[0]> = {}) {
  return render(
    <ToastProvider>
      <WordForm word={word} categories={categories} canVerify={false} assets={{}} {...props} />
    </ToastProvider>,
  );
}

beforeEach(() => {
  saveWordAction.mockReset();
  findDuplicatesAction.mockReset().mockResolvedValue([]);
  router.push.mockReset();
  router.refresh.mockReset();
});

describe("WordForm", () => {
  it("shows the stored word, its legacy status and a live preview, and passes axe", async () => {
    const { container } = renderForm();
    expect(screen.getByLabelText(/Roman written form/)).toHaveValue("Chount");
    expect(screen.getAllByText("Legacy — needs review").length).toBeGreaterThan(0);
    const preview = screen.getByRole("region", { name: "Preview" });
    expect(within(preview).getByText("Apple")).toBeInTheDocument();
    expect(within(preview).getByText("Fruits")).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Upload image" })).toBeEnabled();
    expect(screen.getByRole("button", { name: "Replace audio" })).toBeEnabled();
    expect(screen.getByText(/details could not be loaded/)).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "Check and publish" })).toHaveAttribute(
      "href",
      "/publishing",
    );
    await userEvent.type(screen.getByLabelText(/Notes/), "x");
    expect(screen.getByRole("button", { name: "Check and publish" })).toBeDisabled();
    await expectNoAxeViolations(container);
  });

  it("marks an edited legacy form unverified; only reviewers can mark verified", async () => {
    const user = userEvent.setup();
    const { unmount } = renderForm();
    expect(screen.queryByRole("button", { name: "Mark verified" })).not.toBeInTheDocument();
    await user.type(screen.getByLabelText(/Roman written form/), "x");
    expect(screen.getAllByText("Unverified").length).toBeGreaterThan(0);
    unmount();

    renderForm({ canVerify: true });
    await user.click(screen.getByRole("button", { name: "Mark verified" }));
    expect(screen.getAllByText("Verified").length).toBeGreaterThan(0);
  });

  it("adds Perso-Arabic forms as right-to-left ks-Arab inputs, one per script", async () => {
    const user = userEvent.setup();
    renderForm();
    await user.click(screen.getByRole("button", { name: "Add written form" }));
    const arabic = screen.getByLabelText(/Perso-Arabic written form/);
    expect(arabic).toHaveAttribute("dir", "rtl");
    expect(arabic).toHaveAttribute("lang", "ks-Arab");
    await user.click(screen.getByRole("button", { name: "Add written form" }));
    expect(screen.getByLabelText(/Devanagari written form/)).toHaveAttribute("lang", "ks-Deva");
    expect(screen.queryByRole("button", { name: "Add written form" })).not.toBeInTheDocument();
  });

  it("submits with the revision and shows API field errors", async () => {
    saveWordAction.mockResolvedValue({
      ok: false,
      kind: "validation",
      message: "Some fields need attention.",
      fieldErrors: { "translations.0.value": "Server says no." },
    });
    const user = userEvent.setup();
    renderForm();
    await user.type(screen.getByLabelText(/Notes/), "Checked");
    await user.click(screen.getByRole("button", { name: "Save draft" }));
    await waitFor(() =>
      expect(saveWordAction).toHaveBeenCalledWith(
        { id: "w1", revision: 4 },
        expect.objectContaining({ notes: "Checked", categoryIds: ["c1"] }),
      ),
    );
    expect(await screen.findByText("Server says no.")).toBeInTheDocument();
    expect(screen.getByLabelText(/^Translation/)).toHaveAttribute("aria-invalid", "true");
  });

  it("opens a conflict dialog on 412 and reloads on request", async () => {
    saveWordAction.mockResolvedValue({ ok: false, kind: "conflict", message: "changed" });
    const user = userEvent.setup();
    renderForm();
    await user.type(screen.getByLabelText(/Notes/), "x");
    await user.click(screen.getByRole("button", { name: "Save draft" }));
    expect(
      await screen.findByRole("dialog", { name: "This word was changed by someone else" }),
    ).toBeInTheDocument();
    await user.click(screen.getByRole("button", { name: "Load latest version" }));
    expect(router.refresh).toHaveBeenCalled();
  });

  it("creates a new word and navigates to it", async () => {
    saveWordAction.mockResolvedValue({ ok: true, data: { ...word, id: "new-id" } });
    const user = userEvent.setup();
    renderForm({ word: undefined });
    await user.click(screen.getByRole("button", { name: "Create draft" }));
    expect(
      await screen.findByText("Enter the translation, or remove this row."),
    ).toBeInTheDocument();
    await user.type(screen.getByLabelText(/^Translation/), "Test entry");
    await user.click(screen.getByRole("button", { name: "Create draft" }));
    await waitFor(() => expect(router.push).toHaveBeenCalledWith("/words/new-id"));
  });

  it("warns about possible duplicates with links", async () => {
    findDuplicatesAction.mockResolvedValue([
      { id: "w9", label: "Apple", reason: "same English translation “Apple”" },
    ]);
    renderForm({ word: undefined });
    const user = userEvent.setup();
    await user.type(screen.getByLabelText(/^Translation/), "Apple");
    const alert = await screen.findByText("Possible duplicate", {}, { timeout: 3000 });
    expect(alert.parentElement).toHaveTextContent("same English translation");
    expect(screen.getByRole("link", { name: "Apple" })).toHaveAttribute("href", "/words/w9");
  });
});
