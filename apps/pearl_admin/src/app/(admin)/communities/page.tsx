import { requireAdmin } from "@/lib/auth";

export default async function CommunitiesPage() {
  const { supabase } = await requireAdmin();
  const { data, error } = await supabase.from("communities")
    .select("id,name,description,is_public,created_at")
    .order("created_at", { ascending: false }).limit(50);
  return <main className="content"><h1>Communities</h1>
    {error ? <p role="alert">Could not load communities.</p> :
      <div className="table-wrap"><table><thead><tr><th>Name</th><th>Visibility</th><th>Created</th></tr></thead>
        <tbody>{(data ?? []).map((c) => <tr key={c.id}><td>{c.name}</td><td>{c.is_public ? "Public" : "Private"}</td><td>{new Date(c.created_at).toLocaleDateString()}</td></tr>)}</tbody>
      </table></div>}
  </main>;
}
