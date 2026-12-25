import { render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { beforeEach, describe, expect, it, vi } from "vitest";

import { ToastProvider } from "@/components/ui/toast";
import { actionLabel, auditHref, auditQueryFrom } from "@/features/audit/audit-query";
import { describeField, entityHref } from "@/features/publishing/issues";
import { PublishButton, RollbackButton } from "@/features/publishing/publish-controls";
import { ValidationResults } from "@/features/publishing/validation-results";
import type { ValidationReport } from "@/lib/api/types";

import invalidReport from "../../../../contracts/examples/ValidationReport--invalid.json";
import { expectNoAxeViolations } from "./axe";

const publishAction = vi.fn();
const rollbackAction = vi.fn();
const refresh = vi.fn();
vi.mock("@/features/publishing/actions", () => ({
  publishAction: (...args: unknown[]) => publishAction(...args),
  rollbackAction: (...args: unknown[]) => rollbackAction(...args),
}));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn(), refresh }) }));

beforeEach(() => vi.clearAllMocks());

describe("ValidationResults", () => {
  const report = invalidReport as ValidationReport;

  it("separates errors from warnings and links each item to its editor", async () => {
    const wordId = report.issues[0]!.entityId!;
    const { container } = render(
      <ValidationResults report={report} names={{ [wordId]: "Apple" }} />,
    );
    expect(screen.getByText("The draft cannot be published yet")).toBeInTheDocument();
    const errors = screen.getByRole("region", { name: "Errors" });
    expect(within(errors).getByRole("link", { name: "Apple" })).toHaveAttribute(
      "href",
      `/words/${wordId}`,
    );
    expect(errors).toHaveTextContent("Word has no pronunciation audio");
    expect(screen.getByRole("region", { name: "Warnings" })).toHaveTextContent("no image");
    await expectNoAxeViolations(container);
  });

  it("shows problems of the whole draft, and a clean draft", () => {
    const whole: ValidationReport = {
      valid: false,
      draftRevision: 1,
      issues: [{ severity: "error", code: "nothing_to_publish", message: "No lessons" }],
    };
    const { rerender } = render(<ValidationResults report={whole} names={{}} />);
    expect(screen.getByText("Whole draft")).toBeInTheDocument();
    rerender(<ValidationResults report={{ ...whole, valid: true, issues: [] }} names={{}} />);
    expect(screen.getByText("No problems found.")).toBeInTheDocument();
  });
});

describe("publishing controls", () => {
  it("cannot publish an invalid draft", () => {
    render(
      <ToastProvider>
        <PublishButton draftRevision={4} valid={false} warningCount={0} />
      </ToastProvider>,
    );
    expect(screen.getByRole("button", { name: "Publish draft" })).toBeDisabled();
  });

  it("needs notes, publishes the checked revision and reports the new version", async () => {
    publishAction.mockResolvedValue({ ok: true, data: { version: 2 } });
    render(
      <ToastProvider>
        <PublishButton draftRevision={42} valid warningCount={2} />
      </ToastProvider>,
    );
    await userEvent.click(screen.getByRole("button", { name: "Publish draft" }));
    const dialog = screen.getByRole("dialog", { name: "Publish the draft?" });
    expect(dialog).toHaveTextContent("2 warnings remain");
    const confirm = within(dialog).getByRole("button", { name: "Publish new version" });
    expect(confirm).toBeDisabled();
    await userEvent.type(within(dialog).getByLabelText(/Notes/), "New fruit");
    await userEvent.click(confirm);
    await waitFor(() => expect(screen.queryByRole("dialog")).not.toBeInTheDocument());
    expect(publishAction).toHaveBeenCalledWith(42, "New fruit");
    expect(screen.getAllByText("Version 2 is live")[0]).toBeInTheDocument();
    expect(refresh).toHaveBeenCalled();
  });

  it("keeps the dialog and notes when rolling back fails", async () => {
    rollbackAction.mockResolvedValue({ ok: false, kind: "error", message: "API is down." });
    render(
      <ToastProvider>
        <RollbackButton version={1} />
      </ToastProvider>,
    );
    await userEvent.click(screen.getByRole("button", { name: "Roll back to version 1" }));
    const dialog = screen.getByRole("dialog", { name: "Roll back to version 1?" });
    await userEvent.click(within(dialog).getByRole("button", { name: "Roll back" }));
    expect(await within(dialog).findByText("API is down.")).toBeInTheDocument();
    expect(within(dialog).getByLabelText(/Notes/)).toHaveValue("Roll back to version 1");
    expect(rollbackAction).toHaveBeenCalledWith(1, "Roll back to version 1");
  });
});

describe("labels and links", () => {
  it("describes field paths and actions in plain words", () => {
    expect(describeField("units[0].lessonIds[2]")).toBe("Unit 1 › Lesson 3");
    expect(describeField("exerciseSequence[1].config.pairCount")).toBe("Exercise 2 › Pair count");
    expect(describeField("audioAssetId")).toBe("Audio");
    expect(actionLabel("publication.rolledBack")).toBe("Publication rolled back");
    expect(entityHref("lesson", "l1")).toBe("/lessons/l1");
    expect(entityHref("user", "u1")).toBeUndefined();
  });

  it("round-trips audit filters and drops unknown values", () => {
    const entityId = "079abb20-7c2a-5eb2-9faf-ae4dd0745241";
    expect(auditQueryFrom({ entityType: "nope", entityId: "1 or 1" })).toEqual({});
    const query = auditQueryFrom({ entityType: "word", entityId, cursor: "abc" });
    expect(query).toEqual({ entityType: "word", entityId, cursor: "abc" });
    expect(auditHref(query)).toBe(`/audit-log?entityType=word&entityId=${entityId}&cursor=abc`);
  });
});
