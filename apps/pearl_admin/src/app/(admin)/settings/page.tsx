export default function SettingsPage() {
  return <main className="content"><h1>Platform settings</h1>
    <div className="card"><h3>Development configuration</h3>
      <p className="muted">Feature flags, policy editing, admin role management and security settings are intentionally not exposed until audited server-side actions and MFA are implemented.</p>
    </div>
  </main>;
}
