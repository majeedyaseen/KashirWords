import { act, render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it, vi } from "vitest";

import { Alert } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { DataTable } from "@/components/ui/data-table";
import { ConfirmDialog } from "@/components/ui/dialog";
import { FormField } from "@/components/ui/form-field";
import { Input, Select } from "@/components/ui/input";
import { EmptyState, ErrorState, ForbiddenState, LoadingState } from "@/components/ui/states";
import { ToastProvider, useToast } from "@/components/ui/toast";

import { expectNoAxeViolations } from "./axe";

describe("Button", () => {
  it("blocks clicks and announces busy state while loading", async () => {
    const onClick = vi.fn();
    render(
      <Button loading onClick={onClick}>
        Save
      </Button>,
    );
    const button = screen.getByRole("button", { name: "Save" });
    expect(button).toBeDisabled();
    expect(button).toHaveAttribute("aria-busy", "true");
    await userEvent.click(button);
    expect(onClick).not.toHaveBeenCalled();
  });

  it("renders not-yet-implemented controls disabled and labelled", () => {
    render(<Button notImplemented>Publish</Button>);
    const button = screen.getByRole("button", { name: /Publish/ });
    expect(button).toBeDisabled();
    expect(button).toHaveTextContent("Not yet implemented");
  });
});

describe("FormField", () => {
  it("associates label, hint and error with the control", async () => {
    const { container } = render(
      <FormField
        label="English translation"
        hint="As used by a verified source."
        error="Required."
        required
      >
        <Input />
      </FormField>,
    );
    const input = screen.getByLabelText(/English translation/);
    expect(input).toHaveAttribute("aria-invalid", "true");
    expect(input).toHaveAttribute("aria-required", "true");
    expect(input).toHaveAccessibleDescription("As used by a verified source. Required.");
    await expectNoAxeViolations(container);
  });

  it("works with selects and omits aria-invalid without an error", () => {
    render(
      <FormField label="Script">
        <Select defaultValue="Latn">
          <option value="Latn">Latin</option>
        </Select>
      </FormField>,
    );
    expect(screen.getByLabelText("Script")).not.toHaveAttribute("aria-invalid");
  });
});

describe("states", () => {
  it("use the right live-region roles and pass axe", async () => {
    const { container } = render(
      <div>
        <EmptyState title="No words yet" description="Create the first word." />
        <LoadingState label="Loading words…" />
        <ErrorState description="The API could not be reached." />
        <ForbiddenState />
        <Alert tone="danger">Email or password is incorrect.</Alert>
      </div>,
    );
    expect(screen.getByRole("status", { name: "" })).toHaveTextContent("Loading words…");
    expect(screen.getAllByRole("alert")).toHaveLength(3);
    expect(screen.getByText("You don't have access to this")).toBeInTheDocument();
    await expectNoAxeViolations(container);
  });
});

describe("DataTable", () => {
  const columns = [
    {
      key: "english",
      header: "English",
      cell: (row: { id: string; english: string }) => row.english,
    },
  ];

  it("renders a captioned table with column headers and rows", async () => {
    const { container } = render(
      <DataTable
        caption="Words"
        columns={columns}
        rows={[{ id: "1", english: "Apple" }]}
        rowKey={(row) => row.id}
      />,
    );
    const table = screen.getByRole("table", { name: "Words" });
    expect(within(table).getByRole("columnheader", { name: "English" })).toBeInTheDocument();
    expect(within(table).getByRole("cell", { name: "Apple" })).toBeInTheDocument();
    await expectNoAxeViolations(container);
  });

  it("shows empty and loading states", () => {
    const { rerender } = render(
      <DataTable
        caption="Words"
        columns={columns}
        rows={[]}
        rowKey={(row) => row.id}
        empty="No words match."
      />,
    );
    expect(screen.getByText("No words match.")).toBeInTheDocument();
    rerender(
      <DataTable caption="Words" columns={columns} rows={[]} rowKey={(row) => row.id} loading />,
    );
    expect(screen.getByRole("table")).toHaveAttribute("aria-busy", "true");
    expect(screen.getByRole("status")).toHaveTextContent("Loading…");
  });
});

describe("ConfirmDialog", () => {
  it("opens a labelled modal, closes on Escape, and runs onConfirm", async () => {
    const user = userEvent.setup();
    let resolve!: () => void;
    const onConfirm = vi.fn(() => new Promise<void>((done) => (resolve = done)));
    render(
      <ConfirmDialog
        trigger={<Button>Archive</Button>}
        title="Archive this category?"
        description="It will no longer be offered to learners."
        confirmLabel="Archive category"
        destructive
        onConfirm={onConfirm}
      />,
    );

    await user.click(screen.getByRole("button", { name: "Archive" }));
    expect(
      screen.getByRole("dialog", { name: "Archive this category?" }),
    ).toHaveAccessibleDescription("It will no longer be offered to learners.");
    await user.keyboard("{Escape}");
    await waitFor(() => expect(screen.queryByRole("dialog")).not.toBeInTheDocument());

    await user.click(screen.getByRole("button", { name: "Archive" }));
    await user.click(screen.getByRole("button", { name: "Archive category" }));
    expect(onConfirm).toHaveBeenCalledTimes(1);
    expect(screen.getByRole("button", { name: "Archive category" })).toHaveAttribute(
      "aria-busy",
      "true",
    );
    await act(async () => resolve());
    await waitFor(() => expect(screen.queryByRole("dialog")).not.toBeInTheDocument());
  });
});

describe("Toast", () => {
  function Notifier() {
    const notify = useToast();
    return <Button onClick={() => notify({ title: "Word saved", tone: "success" })}>Notify</Button>;
  }

  it("shows a dismissible notification", async () => {
    const user = userEvent.setup();
    render(
      <ToastProvider>
        <Notifier />
      </ToastProvider>,
    );
    await user.click(screen.getByRole("button", { name: "Notify" }));
    expect(await screen.findAllByText("Word saved")).not.toHaveLength(0);
    await user.click(screen.getByRole("button", { name: "Dismiss" }));
    await waitFor(() =>
      expect(screen.queryByRole("button", { name: "Dismiss" })).not.toBeInTheDocument(),
    );
  });

  it("throws a helpful error outside the provider", () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    expect(() => render(<Notifier />)).toThrow(/ToastProvider/);
  });
});
