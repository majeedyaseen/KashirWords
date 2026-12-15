import { logoutAction } from "@/features/auth/actions";
import { getCurrentUser } from "@/lib/auth/dal";
import { ROLE_LABELS } from "@/lib/auth/roles";

import { SignOutButton } from "./sign-out-button";

export async function UserMenu() {
  const user = await getCurrentUser();
  return (
    <div className="flex flex-col gap-2 border-t border-ink-800 pt-4">
      <div>
        <p className="truncate text-sm font-medium text-white">{user.displayName ?? user.email}</p>
        {user.displayName && <p className="truncate text-xs text-ink-400">{user.email}</p>}
        <p className="mt-1 text-xs text-ink-300" aria-label="Roles">
          {user.roles.map((role) => ROLE_LABELS[role]).join(", ")}
        </p>
      </div>
      <form action={logoutAction}>
        <SignOutButton />
      </form>
    </div>
  );
}
