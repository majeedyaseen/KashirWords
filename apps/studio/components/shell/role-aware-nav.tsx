import { navItemsFor } from "@/features/navigation/nav-items";
import { getCurrentUser } from "@/lib/auth/dal";

import { SideNav } from "./side-nav";

export async function RoleAwareNav() {
  const user = await getCurrentUser();
  return <SideNav items={navItemsFor(user.roles)} />;
}

export function NavSkeleton() {
  return (
    <div role="status" aria-label="Loading navigation" className="flex flex-col gap-2 px-3">
      {Array.from({ length: 6 }, (_, index) => (
        <span
          key={index}
          className="h-5 animate-pulse rounded bg-ink-800 motion-reduce:animate-none"
        />
      ))}
    </div>
  );
}
