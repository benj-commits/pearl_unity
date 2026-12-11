import Link from "next/link";
import { requireAdmin } from "@/lib/auth";
import { AdminNavigation } from "./admin-navigation";

export default async function AdminLayout({ children }: { children: React.ReactNode }) {
  const { user, role } = await requireAdmin();
  return (
    <div className="shell">
      <aside className="sidebar">
        <Link href="/dashboard" className="brand" aria-label="Pearl Unity administration home">
          <span className="brand-symbol" aria-hidden="true"><i /><i /><i /></span>
          <span className="brand-word">PEARL <b>UNITY</b></span>
          <small>ADMIN CONSOLE</small>
        </Link>
        <div className="sidebar-label">WORKSPACE</div>
        <AdminNavigation />
        <div className="sidebar-footer"><span className="status-dot" /><span><strong>Development</strong><small>environment</small></span></div>
      </aside>
      <section className="main">
        <header className="topbar">
          <div className="topbar-brand"><strong>PEARL <span>UNITY</span></strong><i /> <b>Administration</b></div>
          <div className="admin-identity"><span className="avatar">{(user.email ?? "A").slice(0, 1).toUpperCase()}</span><span><strong>{user.email ?? user.id}</strong><small>{role}</small></span></div>
        </header>
        {children}
      </section>
    </div>
  );
}
