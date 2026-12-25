import { render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { beforeEach, describe, expect, it, vi } from "vitest";

import { LoginForm } from "@/features/auth/login-form";

import { expectNoAxeViolations } from "./axe";

const loginAction = vi.fn();
vi.mock("@/features/auth/actions", () => ({
  loginAction: (...args: unknown[]) => loginAction(...args),
}));

describe("LoginForm", () => {
  beforeEach(() => loginAction.mockReset());

  it("validates on the client before calling the server", async () => {
    const user = userEvent.setup();
    const { container } = render(<LoginForm />);
    await user.click(screen.getByRole("button", { name: "Sign in" }));
    expect(await screen.findByText("Enter your email address.")).toBeInTheDocument();
    expect(screen.getByText("Enter your password.")).toBeInTheDocument();
    expect(screen.getByLabelText(/Email/)).toHaveAttribute("aria-invalid", "true");
    expect(loginAction).not.toHaveBeenCalled();
    await expectNoAxeViolations(container);

    await user.type(screen.getByLabelText(/Email/), "not-an-email");
    await user.click(screen.getByRole("button", { name: "Sign in" }));
    expect(await screen.findByText("Enter a valid email address.")).toBeInTheDocument();
  });

  it("submits trimmed credentials with the next path and shows server errors", async () => {
    loginAction.mockResolvedValue({ ok: false, message: "Email or password is incorrect." });
    const user = userEvent.setup();
    render(<LoginForm next="/words" />);
    await user.type(screen.getByLabelText(/Email/), "  editor@mock.kashirwords.test ");
    await user.type(screen.getByLabelText(/Password/), "wrong");
    await user.click(screen.getByRole("button", { name: "Sign in" }));

    await waitFor(() =>
      expect(loginAction).toHaveBeenCalledWith(
        { email: "editor@mock.kashirwords.test", password: "wrong" },
        "/words",
      ),
    );
    expect(await screen.findByRole("alert")).toHaveTextContent("Email or password is incorrect.");
  });
});
