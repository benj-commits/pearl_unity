"use server";

import { createClient } from "@supabase/supabase-js";
import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { requireAdmin } from "@/lib/auth";

export async function inviteAdminAction(formData: FormData) {
  const { user, role } = await requireAdmin();
  if (role !== "owner" && role !== "admin") redirect("/unauthorized");

  const email = String(formData.get("email") ?? "").trim().toLowerCase();
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    redirect("/admin-management?error=email");
  }

  const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL;
  // Prefer the current Supabase secret key; accept the legacy service-role
  // key during migration. Both are server-only credentials.
  const secretKey = process.env.SUPABASE_SECRET_KEY ?? process.env.SUPABASE_SERVICE_ROLE_KEY;
  const siteUrl = process.env.NEXT_PUBLIC_SITE_URL;
  if (!supabaseUrl || !secretKey || !siteUrl) {
    redirect("/admin-management?error=configuration");
  }

  const adminClient = createClient(supabaseUrl, secretKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const redirectTo = new URL("/auth/confirm?next=/dashboard", siteUrl).toString();
  const { data, error } = await adminClient.auth.admin.inviteUserByEmail(email, {
    redirectTo,
    data: { invited_as: "pearl_unity_admin" },
  });

  if (error || !data.user) redirect("/admin-management?error=invite");

  const { error: roleError } = await adminClient.from("admin_roles").upsert({
    user_id: data.user.id,
    role: "admin",
    created_by: user.id,
  }, { onConflict: "user_id" });

  if (roleError) redirect("/admin-management?error=role");

  const { error: auditError } = await adminClient.from("admin_audit_logs").insert({
    actor_id: user.id,
    action: "admin.invited",
    target_type: "admin",
    target_id: data.user.id,
    metadata: { invited_email: email },
  });

  if (auditError) redirect("/admin-management?error=audit");
  revalidatePath("/admin-management");
  redirect("/admin-management?success=invited");
}
