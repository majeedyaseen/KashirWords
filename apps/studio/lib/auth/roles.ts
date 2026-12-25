import type { Role } from "@/lib/api/types";

export const ROLE_LABELS: Record<Role, string> = {
  superAdmin: "Super Admin",
  contentEditor: "Content Editor",
  publisher: "Reviewer / Publisher",
};

export const ALL_ROLES: readonly Role[] = ["superAdmin", "contentEditor", "publisher"];

/** UI-only check. The backend is the enforcement point (master plan §6.8). */
export function hasAnyRole(userRoles: readonly Role[], allowed: readonly Role[]): boolean {
  return allowed.some((role) => userRoles.includes(role));
}
