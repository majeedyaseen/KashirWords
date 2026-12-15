import type { Role } from "@/lib/api/types";
import { ALL_ROLES, hasAnyRole } from "@/lib/auth/roles";

/**
 * Primary Studio navigation. A section is a live link only once its milestone has shipped;
 * until then it is rendered disabled and labelled "Not yet implemented" (master plan §6.9).
 * `roles` hides sections a role cannot use; the backend still enforces every permission.
 */
export type StudioMilestone = "S0" | "S1" | "S2" | "S3" | "S4" | "S5";

export interface NavItem {
  label: string;
  href: string;
  /** Milestone in docs/STUDIO_IMPLEMENTATION.md §7 that delivers this section. */
  milestone: StudioMilestone;
  implemented: boolean;
  roles: readonly Role[];
}

const EDITORIAL: readonly Role[] = ALL_ROLES;
const PUBLISHING: readonly Role[] = ["superAdmin", "publisher"];
const ADMIN_ONLY: readonly Role[] = ["superAdmin"];

export const NAV_ITEMS: readonly NavItem[] = [
  { label: "Dashboard", href: "/dashboard", milestone: "S0", implemented: true, roles: ALL_ROLES },
  { label: "Words", href: "/words", milestone: "S2", implemented: false, roles: EDITORIAL },
  {
    label: "Categories",
    href: "/categories",
    milestone: "S2",
    implemented: false,
    roles: EDITORIAL,
  },
  { label: "Assets", href: "/assets", milestone: "S3", implemented: false, roles: EDITORIAL },
  { label: "Lessons", href: "/lessons", milestone: "S4", implemented: false, roles: EDITORIAL },
  {
    label: "Learning paths",
    href: "/learning-paths",
    milestone: "S4",
    implemented: false,
    roles: EDITORIAL,
  },
  {
    label: "Publishing",
    href: "/publishing",
    milestone: "S5",
    implemented: false,
    roles: PUBLISHING,
  },
  {
    label: "Audit log",
    href: "/audit-log",
    milestone: "S5",
    implemented: false,
    roles: ADMIN_ONLY,
  },
];

export function navItemsFor(roles: readonly Role[]): NavItem[] {
  return NAV_ITEMS.filter((item) => hasAnyRole(roles, item.roles));
}

export function isActive(item: NavItem, pathname: string): boolean {
  return pathname === item.href || pathname.startsWith(`${item.href}/`);
}
