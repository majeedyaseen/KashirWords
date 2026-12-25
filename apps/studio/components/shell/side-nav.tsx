"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";

import { isActive, type NavItem } from "@/features/navigation/nav-items";

export function SideNav({ items }: { items: readonly NavItem[] }) {
  const pathname = usePathname() ?? "";

  return (
    <nav aria-label="Studio sections">
      <ul className="flex flex-col gap-0.5">
        {items.map((item) => (
          <li key={item.href}>
            {item.implemented ? (
              <Link
                href={item.href}
                aria-current={isActive(item, pathname) ? "page" : undefined}
                className="flex items-center rounded-md px-3 py-2 text-sm font-medium text-ink-200 transition-colors hover:bg-ink-800 hover:text-white focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-chinar-400 aria-[current=page]:bg-ink-800 aria-[current=page]:text-white"
              >
                {item.label}
              </Link>
            ) : (
              <span
                aria-disabled="true"
                title={`Not yet implemented — planned for milestone ${item.milestone}`}
                className="flex cursor-not-allowed items-center justify-between gap-2 rounded-md px-3 py-2 text-sm text-ink-500"
              >
                <span className="truncate">{item.label}</span>
                <span className="shrink-0 rounded border border-ink-700 px-1 py-0.5 text-[10px] whitespace-nowrap uppercase">
                  Not yet implemented
                </span>
              </span>
            )}
          </li>
        ))}
      </ul>
    </nav>
  );
}
