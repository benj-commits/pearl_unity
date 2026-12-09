"use server";

import { createClient } from "@supabase/supabase-js";
import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { requireAdmin } from "@/lib/auth";

export async function inviteAdminAction(formData: FormData) {
  const { supabase, user, role } = await requireAdmin();
  if (role !== "owner" && role !== "admin") redirect("/unauthorized");

  const email = String(formData.get("email") ?? "").trim().toLowerCase();
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    redirect("/admin-management?error=email");
  }

  const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
  const siteUrl = process.env.NEXT_PUBLIC_SITE_URL;
  if (!supabaseUrl || !serviceRoleKey || !siteUrl) {
    redirect("/admin-management?error=configuration");
  }

  // This client is created only inside a server action. Never expose the service key
  // through a NEXT_PUBLIC_ variable or import this module into client components.
  const adminClient = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const redirectTo = new URL("/auth/callback?next=/dashboard", siteUrl).toString();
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

  if (roleError) {
    // The invited account is deliberately not granted dashboard access unless the
    // admin role write succeeds. An owner can safely retry after resolving the issue.
    redirect("/admin-management?error=role");
  }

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
