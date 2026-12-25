import { render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { beforeEach, describe, expect, it, vi } from "vitest";

import { Button } from "@/components/ui/button";
import { ToastProvider } from "@/components/ui/toast";
import { CategoryFormDialog } from "@/features/categories/category-form-dialog";

const saveCategoryAction = vi.fn();
const router = { refresh: vi.fn() };
vi.mock("@/features/categories/actions", () => ({
  saveCategoryAction: (...a: unknown[]) => saveCategoryAction(...a),
}));
vi.mock("next/navigation", () => ({ useRouter: () => router }));

beforeEach(() => saveCategoryAction.mockReset());

describe("CategoryFormDialog", () => {
  it("validates, then creates with the suggested sort order", async () => {
    saveCategoryAction.mockResolvedValue({ ok: true, data: {} });
    const user = userEvent.setup();
    render(
      <ToastProvider>
        <CategoryFormDialog nextSortOrder={70} trigger={<Button>New category</Button>} />
      </ToastProvider>,
    );
    await user.click(screen.getByRole("button", { name: "New category" }));
    expect(screen.getByLabelText(/Sort order/)).toHaveValue(70);
    await user.click(screen.getByRole("button", { name: "Create category" }));
    expect(await screen.findByText("Enter a title.")).toBeInTheDocument();
    await user.type(screen.getByLabelText(/Visual theme key/), "Dal Lake");
    await user.type(screen.getByLabelText(/^Title/), "Kitchen");
    await user.click(screen.getByRole("button", { name: "Create category" }));
    expect(await screen.findByText(/camelCase theme key/)).toBeInTheDocument();
    await user.clear(screen.getByLabelText(/Visual theme key/));
    await user.click(screen.getByRole("button", { name: "Create category" }));
    await waitFor(() =>
      expect(saveCategoryAction).toHaveBeenCalledWith(null, {
        title: "Kitchen",
        description: "",
        themeKey: "",
        sortOrder: 70,
      }),
    );
    await waitFor(() => expect(screen.queryByRole("dialog")).not.toBeInTheDocument());
    expect(router.refresh).toHaveBeenCalled();
  });
});
