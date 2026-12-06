import { requireAdmin } from "@/lib/auth";

export default async function AuditLogsPage() {
  const { supabase } = await requireAdmin();
  const { data, error } = await supabase.from("admin_audit_logs")
    .select("id,actor_id,action,target_type,target_id,created_at")
    .order("created_at", { ascending: false }).limit(100);
  return <main className="content"><h1>Audit logs</h1>
    <p className="muted">Sensitive admin mutations are not yet enabled in this scaffold.</p>
    {error ? <p role="alert">Could not load audit logs.</p> :
      <div className="table-wrap"><table><thead><tr><th>Actor</th><th>Action</th><th>Target</th><th>Date</th></tr></thead>
        <tbody>{(data ?? []).map((r) => <tr key={r.id}><td>{r.actor_id}</td><td>{r.action}</td><td>{r.target_type ?? "—"} {r.target_id ?? ""}</td><td>{new Date(r.created_at).toLocaleString()}</td></tr>)}</tbody></table></div>}
  </main>;
}
