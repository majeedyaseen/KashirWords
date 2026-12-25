/**
 * MOCK ONLY. Fake Studio accounts answered by the in-process mock API (STUDIO_API_MODE=mock).
 * These are not real credentials and do not exist in any backend.
 */
import type { AdminUser } from "@/lib/api/types";

export const MOCK_PASSWORD = "mock-password";

export const MOCK_ACCOUNTS: readonly AdminUser[] = [
  {
    id: "00000000-0000-4000-8000-000000000001",
    email: "superadmin@mock.kashirwords.test",
    displayName: "Mock Super Admin",
    roles: ["superAdmin"],
    isActive: true,
    revision: 1,
  },
  {
    id: "00000000-0000-4000-8000-000000000002",
    email: "editor@mock.kashirwords.test",
    displayName: "Mock Content Editor",
    roles: ["contentEditor"],
    isActive: true,
    revision: 1,
  },
  {
    id: "00000000-0000-4000-8000-000000000003",
    email: "publisher@mock.kashirwords.test",
    displayName: "Mock Publisher",
    roles: ["publisher"],
    isActive: true,
    revision: 1,
  },
];
