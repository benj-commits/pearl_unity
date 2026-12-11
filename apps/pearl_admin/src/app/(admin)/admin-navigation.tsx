"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";

const links = [
  ["Dashboard", "/dashboard", "⌂"],
  ["Users", "/users", "◎"],
  ["Admin management", "/admin-management", "♙"],
  ["Messaging", "/messaging", "▤"],
  ["Communities", "/communities", "♧"],
  ["Reports", "/reports", "⚑"],
  ["Audit logs", "/audit-logs", "◷"],
  ["Settings", "/settings", "⚙"],
] as const;

export function AdminNavigation() {
  const pathname = usePathname();
  return (
    <nav className="nav" aria-label="Administration navigation">
      {links.map(([label, href, icon]) => {
        const active = pathname === href || (href !== "/dashboard" && pathname.startsWith(`${href}/`));
        return <Link key={href} href={href} className={active ? "active" : undefined} aria-current={active ? "page" : undefined}>
          <span className="nav-icon" aria-hidden="true">{icon}</span><span>{label}</span>
        </Link>;
      })}
    </nav>
  );
}
