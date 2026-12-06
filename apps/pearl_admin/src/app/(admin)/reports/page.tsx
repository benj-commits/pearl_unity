import { requireAdmin } from "@/lib/auth";
import { updateReportStatus } from "./actions";

export default async function ReportsPage() {
  const { supabase, role } = await requireAdmin();
  const { data, error } = await supabase.from("reports")
    .select("id,target_type,reason,status,created_at,reviewed_at")
    .order("created_at", { ascending: false }).limit(100);
  const canReview = ["owner", "admin", "moderator"].includes(role);

  return <main className="content">
    <h1>Reports</h1>
    <p className="muted">Review user-submitted reports. Private message bodies and attachment contents are not exposed here.</p>
    {error ? <p role="alert">Could not load reports.</p> :
      <div className="table-wrap"><table><thead><tr><th>Type</th><th>Reason</th><th>Status</th><th>Submitted</th>{canReview && <th>Review actions</th>}</tr></thead>
        <tbody>{(data ?? []).map((report) => <tr key={report.id}>
          <td>{report.target_type}</td>
          <td>{report.reason}</td>
          <td>{report.status}</td>
          <td>{new Date(report.created_at).toLocaleDateString()}</td>
          {canReview && <td>
            <div className="row-actions">
              {report.status !== "reviewing" && <form action={updateReportStatus}>
                <input type="hidden" name="reportId" value={report.id} />
                <input type="hidden" name="status" value="reviewing" />
                <button type="submit">Review</button>
              </form>}
              {report.status !== "resolved" && <form action={updateReportStatus}>
                <input type="hidden" name="reportId" value={report.id} />
                <input type="hidden" name="status" value="resolved" />
                <button type="submit">Resolve</button>
              </form>}
              {report.status !== "dismissed" && <form action={updateReportStatus}>
                <input type="hidden" name="reportId" value={report.id} />
                <input type="hidden" name="status" value="dismissed" />
                <button type="submit">Dismiss</button>
              </form>}
            </div>
          </td>}
        </tr>)}</tbody></table></div>}
  </main>;
}
