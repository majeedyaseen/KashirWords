import { render, screen, within } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";

import { SideNav } from "@/components/shell/side-nav";
import { NAV_ITEMS } from "@/features/navigation/nav-items";

vi.mock("next/navigation", () => ({ usePathname: () => "/dashboard" }));

describe("SideNav", () => {
  it("renders implemented sections as links and marks the current page", () => {
    render(<SideNav items={NAV_ITEMS} />);
    const link = screen.getByRole("link", { name: "Dashboard" });
    expect(link).toHaveAttribute("href", "/dashboard");
    expect(link).toHaveAttribute("aria-current", "page");
  });

  it("renders unimplemented sections as disabled, non-link items", () => {
    render(<SideNav items={NAV_ITEMS} />);
    const nav = screen.getByRole("navigation", { name: "Studio sections" });
    expect(within(nav).getAllByRole("link")).toHaveLength(1);

    const words = within(nav).getByText("Words").parentElement!;
    expect(words).toHaveAttribute("aria-disabled", "true");
    expect(words).toHaveTextContent("Not yet implemented");
    expect(within(nav).getAllByText("Not yet implemented")).toHaveLength(NAV_ITEMS.length - 1);
  });
});
