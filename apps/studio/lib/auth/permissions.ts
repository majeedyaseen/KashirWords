import type { Role } from "@/lib/api/types";

import { hasAnyRole } from "./roles";

/**
 * UI affordances per role (master plan §6.8). The backend enforces the real permissions;
 * these only decide what the Studio offers.
 * - All three roles may create and edit words and categories (reviewers correct content too).
 * - Only Super Admins and Reviewer/Publishers may mark a written form as verified.
 * - The same two roles may publish, roll back and read the audit log. Everyone may check the draft.
 */
export function canEditContent(roles: readonly Role[]): boolean {
  return hasAnyRole(roles, ["superAdmin", "contentEditor", "publisher"]);
}

export function canVerifyWrittenForms(roles: readonly Role[]): boolean {
  return hasAnyRole(roles, ["superAdmin", "publisher"]);
}

export function canPublish(roles: readonly Role[]): boolean {
  return hasAnyRole(roles, ["superAdmin", "publisher"]);
}

export function canReadAuditLog(roles: readonly Role[]): boolean {
  return hasAnyRole(roles, ["superAdmin", "publisher"]);
}
