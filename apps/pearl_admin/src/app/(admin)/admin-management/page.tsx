import { requireAdmin } from "@/lib/auth";
import { inviteAdminAction } from "./actions";

export default async function AdminManagementPage({
  searchParams,
}: {
  searchParams: Promise<{ error?: string; success?: string }>;
}) {
  const { role } = await requireAdmin();
  const params = await searchParams;
  if (role !== "owner" && role !== "admin") {
    return <main className="content"><h1>Admin management</h1><p role="alert">You do not have permission to invite administrators.</p></main>;
  }

  const messages: Record<string, string> = {
    email: "Enter a valid email address.",
    configuration: "Admin invitations are not configured. Add the required server environment variables.",
    invite: "The invitation could not be sent. The email may already have an account or Supabase rejected the request.",
    role: "The invitation was created, but the admin role could not be assigned. Do not ask the invitee to sign in until this is resolved.",
    audit: "The admin role was assigned, but the audit event could not be saved. Review the audit log before continuing.",
  };

  return (
    <main className="content">
      <div className="page-heading">
        <span className="eyebrow">ACCESS CONTROL</span>
        <h1>Admin management</h1>
        <p className="muted">Invite trusted people to manage Pearl Unity. New administrators receive an email invitation and must accept it before signing in.</p>
      </div>
      <section className="card" aria-labelledby="invite-admin-title">
        <h2 id="invite-admin-title">Invite an administrator</h2>
        <p className="muted">Every invited person receives the unified Admin role. Invitations are not public self-registration.</p>
        {params.error && <p role="alert" className="form-error">{messages[params.error] ?? "Something went wrong."}</p>}
        {params.success === "invited" && <p role="status" className="form-success">Invitation sent. Ask the recipient to check their email.</p>}
        <form action={inviteAdminAction} className="admin-invite-form">
          <label className="login-label" htmlFor="admin-email">Administrator email</label>
          <input className="input" id="admin-email" name="email" type="email" required autoComplete="email" placeholder="name@example.com" />
          <button className="button button-accent" type="submit">Send admin invitation</button>
        </form>
      </section>
      <p className="muted">Security note: only an existing owner or administrator can send invitations. The recipient must complete Supabase’s email invitation flow. Keep the Supabase service-role key server-side.</p>
    </main>
  );
}
