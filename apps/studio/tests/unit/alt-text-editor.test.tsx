import { render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { beforeEach, describe, expect, it, vi } from "vitest";

import { AltTextEditor } from "@/features/assets/alt-text-editor";
import type { Asset } from "@/lib/api/types";

import { expectNoAxeViolations } from "./axe";

const updateAltTextAction = vi.fn();
vi.mock("@/features/assets/actions", () => ({
  updateAltTextAction: (...args: unknown[]) => updateAltTextAction(...args),
}));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn() }) }));

const asset: Asset = {
  id: "i1",
  kind: "image",
  mimeType: "image/png",
  byteSize: 10,
  sha256: "a".repeat(64),
  version: 1,
  altText: null,
  status: "ready",
  failureReasons: [],
  createdAt: "2026-12-16T00:00:00Z",
};

beforeEach(() => updateAltTextAction.mockReset());

describe("AltTextEditor", () => {
  it("saves with Enter without submitting the surrounding word form", async () => {
    const saved = { ...asset, altText: "A bear" };
    updateAltTextAction.mockResolvedValue({ ok: true, data: saved });
    const onSaved = vi.fn();
    const onSubmit = vi.fn();
    const { container } = render(
      <form onSubmit={onSubmit}>
        <AltTextEditor asset={asset} name="image 1" onSaved={onSaved} />
        <button type="submit">Save word</button>
      </form>,
    );
    expect(screen.getByRole("button", { name: "Save alt text" })).toBeDisabled();
    await expectNoAxeViolations(container);
    await userEvent.type(screen.getByLabelText("Alt text for image 1"), "A bear{Enter}");
    await waitFor(() => expect(onSaved).toHaveBeenCalledWith(saved));
    expect(updateAltTextAction).toHaveBeenCalledWith("i1", "A bear");
    expect(onSubmit).not.toHaveBeenCalled();
  });

  it("shows why saving failed", async () => {
    updateAltTextAction.mockResolvedValue({
      ok: false,
      kind: "validation",
      message: "Some fields need attention.",
      fieldErrors: { altText: "Too long." },
    });
    render(<AltTextEditor asset={asset} name="image 1" onSaved={vi.fn()} />);
    await userEvent.type(screen.getByLabelText("Alt text for image 1"), "x");
    await userEvent.click(screen.getByRole("button", { name: "Save alt text" }));
    expect(await screen.findByText("Too long.")).toBeInTheDocument();
  });
});
