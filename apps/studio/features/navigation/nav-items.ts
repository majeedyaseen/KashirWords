/**
 * Primary Studio navigation. A section is a live link only once its milestone has shipped;
 * until then it is rendered disabled and labelled "Not yet implemented" (master plan §6.9).
 * Role-based filtering is added in milestone S1.
 */
export type StudioMilestone = "S0" | "S1" | "S2" | "S3" | "S4" | "S5";

export interface NavItem {
  label: string;
  href: string;
  /** Milestone in docs/STUDIO_IMPLEMENTATION.md §7 that delivers this section. */
  milestone: StudioMilestone;
  implemented: boolean;
}

export const NAV_ITEMS: readonly NavItem[] = [
  { label: "Dashboard", href: "/dashboard", milestone: "S0", implemented: true },
  { label: "Words", href: "/words", milestone: "S2", implemented: false },
  { label: "Categories", href: "/categories", milestone: "S2", implemented: false },
  { label: "Assets", href: "/assets", milestone: "S3", implemented: false },
  { label: "Lessons", href: "/lessons", milestone: "S4", implemented: false },
  { label: "Learning paths", href: "/learning-paths", milestone: "S4", implemented: false },
  { label: "Publishing", href: "/publishing", milestone: "S5", implemented: false },
  { label: "Audit log", href: "/audit-log", milestone: "S5", implemented: false },
];

export function isActive(item: NavItem, pathname: string): boolean {
  return pathname === item.href || pathname.startsWith(`${item.href}/`);
}
