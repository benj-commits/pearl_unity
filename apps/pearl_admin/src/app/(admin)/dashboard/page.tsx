import { requireAdmin } from "@/lib/auth";

export default async function DashboardPage() {
  const { supabase } = await requireAdmin();
  const [profiles, communities, reports] = await Promise.all([
    supabase.from("profiles").select("id", { count: "exact", head: true }),
    supabase.from("communities").select("id", { count: "exact", head: true }),
    supabase.from("reports").select("id", { count: "exact", head: true }).eq("status", "open"),
  ]);

  const stats = [
    ["Registered profiles", profiles.count ?? "—"],
    ["Communities", communities.count ?? "—"],
    ["Open reports", reports.count ?? "—"],
    ["System status", "Development"],
  ];

  return (
    <main className="content">
      <div className="page-heading">
        <div><span className="eyebrow">OVERVIEW</span><h1>Dashboard</h1>
          <p className="muted">A live overview of the connected Pearl Unity development environment.</p>
        </div>
        <span className="environment-pill"><i /> Development</span>
      </div>

      <section className="dashboard-hero" aria-label="Pearl Unity brand welcome">
        <div className="dashboard-hero-content">
          <span className="dashboard-hero-kicker">INSPIRED BY UGANDA · BUILT FOR EVERYONE</span>
          <h2>One world.<br />One connection.</h2>
          <p>Welcome to the Pearl Unity operations space.</p>
          <div className="dashboard-flag" aria-label="Ugandan flag colours">
            <span /><span /><span /><span /><span /><span />
          </div>
        </div>
        <div className="dashboard-hero-credit">
          Lake Bunyonyi, Uganda · Photo: flowcomm / Wikimedia Commons · CC BY 2.0
        </div>
      </section>

      <div className="cards">
        {stats.map(([label, value], index) => <article className="card" key={label}>
          <span className={`stat-mark stat-${index}`} aria-hidden="true" />
          <p className="muted">{label}</p><h2>{value}</h2>
        </article>)}
      </div>
      <section className="dashboard-note">
        <div><strong>Platform operations</strong><p className="muted">Use the workspace navigation to review users, communities, reports and administrative activity.</p></div>
        <span className="note-icon">✦</span>
      </section>
      {(profiles.error || communities.error || reports.error) && <p role="alert">Some statistics could not be loaded. Check database migrations and permissions.</p>}
    </main>
  );
}
