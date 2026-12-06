import Link from "next/link";
import { requireAdmin } from "@/lib/auth";
import { AdminNavigation } from "./admin-navigation";

export default async function AdminLayout({ children }: { children: React.ReactNode }) {
  const { user, role } = await requireAdmin();
  return (
    <div className="shell">
      <aside className="sidebar">
        <Link href="/dashboard" className="brand" aria-label="Pearl Unity administration home">PEARL <span>UNITY</span><small>ADMIN CONSOLE</small></Link>
        <div className="sidebar-label">WORKSPACE</div>
        <AdminNavigation />
        <div className="sidebar-footer"><span className="status-dot" /> Development environment</div>
      </aside>
      <section className="main">
        <header className="topbar">
          <div><span className="eyebrow">PEARL UNITY</span><strong>Administration</strong></div>
          <div className="admin-identity"><span className="avatar">{(user.email ?? "A").slice(0, 1).toUpperCase()}</span><span><strong>{user.email ?? user.id}</strong><small>{role}</small></span></div>
        </header>
        {children}
      </section>
    </div>
  );
}
