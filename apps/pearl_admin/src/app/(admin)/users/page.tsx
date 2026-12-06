import { requireAdmin } from "@/lib/auth";

export default async function UsersPage() {
  const { supabase } = await requireAdmin();
  const { data, error } = await supabase
    .from("profiles")
    .select("id, username, display_name, country_code, created_at")
    .order("created_at", { ascending: false })
    .limit(50);

  return (
    <main className="content">
      <h1>Users</h1><p className="muted">Latest 50 profiles visible under current database permissions.</p>
      {error ? <p role="alert">Unable to load profiles. Check the admin role and RLS policies.</p> :
        <div className="table-wrap"><table><thead><tr><th>Name</th><th>Username</th><th>Country</th><th>Joined</th></tr></thead>
          <tbody>{(data ?? []).map((u) => <tr key={u.id}>
            <td>{u.display_name || "—"}</td><td>{u.username || "—"}</td><td>{u.country_code || "—"}</td>
            <td>{new Date(u.created_at).toLocaleDateString()}</td>
          </tr>)}</tbody></table></div>}
    </main>
  );
}
