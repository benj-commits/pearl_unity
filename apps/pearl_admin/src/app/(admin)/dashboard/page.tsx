import Link from "next/link";
import { requireAdmin } from "@/lib/auth";

export default async function DashboardPage() {
  const { supabase } = await requireAdmin();
  const [profiles, communities, reports] = await Promise.all([
    supabase.from("profiles").select("id", { count: "exact", head: true }),
    supabase.from("communities").select("id", { count: "exact", head: true }),
    supabase.from("reports").select("id", { count: "exact", head: true }).eq("status", "open"),
  ]);

  const stats = [
    { label: "Registered profiles", value: profiles.count ?? "—", icon: "♙", tone: "yellow", detail: "Profiles in Pearl Unity" },
    { label: "Communities", value: communities.count ?? "—", icon: "♧", tone: "purple", detail: "Created communities" },
    { label: "Open reports", value: reports.count ?? "—", icon: "⚑", tone: "red", detail: "Awaiting review" },
    { label: "System status", value: "Development", icon: "✓", tone: "green", detail: "Current environment" },
  ];

  return (
    <main className="content dashboard-content">
      <div className="page-heading dashboard-heading">
        <div>
          <h1>Dashboard</h1>
          <p className="muted">A live overview of the connected Pearl Unity development environment.</p>
        </div>
        <span className="environment-pill"><i /> Development</span>
      </div>

      <section className="dashboard-hero" aria-label="Pearl Unity welcome">
        <div className="dashboard-hero-content">
          <h2>One world. <span>One connection.</span></h2>
          <p>Welcome to the Pearl Unity operations space.</p>
        </div>
        <div className="dashboard-hero-location"><span aria-hidden="true">●</span> Lake Bunyonyi, Uganda</div>
        <div className="dashboard-flag" aria-label="Ugandan flag colours"><span /><span /><span /></div>
      </section>

      <section className="dashboard-stats" aria-label="Platform statistics">
        {stats.map((stat) => <article className="dashboard-stat-card" key={stat.label}>
          <div className={`dashboard-stat-icon ${stat.tone}`} aria-hidden="true">{stat.icon}</div>
          <div className="dashboard-stat-copy">
            <p>{stat.label}</p>
            <h2>{stat.value}</h2>
            <span>{stat.detail}</span>
          </div>
        </article>)}
      </section>

      <section className="dashboard-note">
        <div className="operations-icon" aria-hidden="true">⚑</div>
        <div className="operations-copy">
          <strong>Platform operations</strong>
          <p className="muted">Pearl Unity is running in the development environment. Review platform activity and address reports from the administration workspace.</p>
        </div>
        <Link className="operations-link" href="/audit-logs"><span aria-hidden="true">↗</span> View logs</Link>
      </section>

      {(profiles.error || communities.error || reports.error) && <p role="alert">Some statistics could not be loaded. Check database permissions and connectivity.</p>}
    </main>
  );
}
