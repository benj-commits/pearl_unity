import Link from "next/link";

export default function MessagingPage() {
  return (
    <main className="content">
      <h1>Messaging oversight</h1>
      <p className="muted">
        Operational and safety oversight for Pearl Unity messaging.
      </p>
      <div className="cards">
        <article className="card">
          <p className="muted">Private conversation access</p>
          <h2>Restricted</h2>
          <p>Administrators do not routinely browse private message bodies.</p>
        </article>
        <article className="card">
          <p className="muted">Moderation workflow</p>
          <h2>Reports-led</h2>
          <p>Review user-submitted reports and take authorised actions.</p>
        </article>
        <article className="card">
          <p className="muted">Live delivery</p>
          <h2>Supabase Realtime</h2>
          <p>Realtime delivery is enabled for member-authorised chat clients.</p>
        </article>
        <article className="card">
          <p className="muted">Encryption status</p>
          <h2>Not E2EE</h2>
          <p>This initial implementation does not claim end-to-end encryption.</p>
        </article>
      </div>
      <section className="card" style={{ marginTop: 18 }}>
        <h2>Moderation queue</h2>
        <p className="muted">
          Use reports to investigate reported content under documented policy.
          Private conversations are not exposed as an administrator inbox.
        </p>
        <Link className="button button-accent" href="/reports">Open reports</Link>
      </section>
    </main>
  );
}
