import { render, screen, within } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";

import { SideNav } from "@/components/shell/side-nav";
import { NAV_ITEMS, navItemsFor } from "@/features/navigation/nav-items";

import { expectNoAxeViolations } from "./axe";

vi.mock("next/navigation", () => ({ usePathname: () => "/dashboard" }));

describe("SideNav", () => {
  it("renders implemented sections as links and marks the current page", () => {
    render(<SideNav items={NAV_ITEMS} />);
    const link = screen.getByRole("link", { name: "Dashboard" });
    expect(link).toHaveAttribute("href", "/dashboard");
    expect(link).toHaveAttribute("aria-current", "page");
  });

  it("renders unimplemented sections as disabled, non-link items", async () => {
    const { container } = render(<SideNav items={NAV_ITEMS} />);
    const nav = screen.getByRole("navigation", { name: "Studio sections" });
    expect(within(nav).getAllByRole("link")).toHaveLength(6);
    const publishing = within(nav).getByText("Publishing").parentElement!;
    expect(publishing).toHaveAttribute("aria-disabled", "true");
    expect(within(nav).getAllByText("Not yet implemented")).toHaveLength(NAV_ITEMS.length - 6);
    await expectNoAxeViolations(container);
  });

  it("renders only the items it is given (role filtering happens on the server)", () => {
    render(<SideNav items={navItemsFor(["contentEditor"])} />);
    expect(screen.queryByText("Publishing")).not.toBeInTheDocument();
    expect(screen.queryByText("Audit log")).not.toBeInTheDocument();
  });
});
