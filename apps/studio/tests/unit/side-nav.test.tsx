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
    const { container } = render(
      <SideNav
        items={[
          ...NAV_ITEMS,
          { ...NAV_ITEMS[0]!, label: "Later", href: "/later", implemented: false },
        ]}
      />,
    );
    const nav = screen.getByRole("navigation", { name: "Studio sections" });
    expect(within(nav).getAllByRole("link")).toHaveLength(NAV_ITEMS.length);
    const later = within(nav).getByText("Later").parentElement!;
    expect(later).toHaveAttribute("aria-disabled", "true");
    expect(within(nav).getAllByText("Not yet implemented")).toHaveLength(1);
    await expectNoAxeViolations(container);
  });

  it("renders only the items it is given (role filtering happens on the server)", () => {
    render(<SideNav items={navItemsFor(["contentEditor"])} />);
    expect(screen.queryByText("Audit log")).not.toBeInTheDocument();
  });
});
