import { requireAdmin } from "@/lib/auth";

export default async function UsersPage() {
  const { supabase } = await requireAdmin();
  const { data, error } = await supabase.rpc("admin_list_profiles");

  return (
    <main className="content">
      <h1>Users</h1>
      <p className="muted">Latest 50 profiles, available through the admin-only database projection.</p>
      {error ? <p role="alert">Unable to load profiles. Check the admin role and active session.</p> :
        <div className="table-wrap"><table><thead><tr><th>Name</th><th>Username</th><th>Country</th><th>Joined</th></tr></thead>
          <tbody>{(data ?? []).map((u) => <tr key={u.id}>
            <td>{u.display_name || "—"}</td><td>{u.username || "—"}</td><td>{u.country_code || "—"}</td>
            <td>{new Date(u.created_at).toLocaleDateString()}</td>
          </tr>)}</tbody></table></div>}
    </main>
  );
}
