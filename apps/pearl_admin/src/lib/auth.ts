import { redirect } from "next/navigation";
import { createSupabaseServerClient } from "@/lib/supabase/server";

export async function requireAdmin() {
  const supabase = await createSupabaseServerClient();
  const { data: { user }, error } = await supabase.auth.getUser();

  if (error || !user) redirect("/login");

  // Enforce MFA before any admin data or role information is queried. Never
  // infer assurance from a client cookie or a caller-supplied URL parameter.
  let currentLevel: string | null | undefined;
  let assuranceFailed = false;
  try {
    const { data, error: assuranceError } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
    assuranceFailed = Boolean(assuranceError);
    currentLevel = data?.currentLevel;
  } catch {
    assuranceFailed = true;
  }
  if (assuranceFailed) redirect("/login?error=auth");
  if (currentLevel !== "aal2") redirect("/mfa");

  // AAL2 could have been established by a different factor type. This admin
  // console explicitly requires at least one verified TOTP factor as well.
  let hasVerifiedTotp = false;
  let factorCheckFailed = false;
  try {
    const { data: factors, error: factorError } = await supabase.auth.mfa.listFactors();
    factorCheckFailed = Boolean(factorError);
    hasVerifiedTotp = Boolean(factors?.totp.some((factor) => factor.status === "verified"));
  } catch {
    factorCheckFailed = true;
  }
  if (factorCheckFailed) redirect("/login?error=auth");
  if (!hasVerifiedTotp) redirect("/mfa");

  const { data: role, error: roleError } = await supabase
    .from("admin_roles")
    .select("role")
    .eq("user_id", user.id)
    .maybeSingle();

  if (roleError || !role) redirect("/unauthorized");

  return { supabase, user, role: role.role as string };
}import { redirect } from "next/navigation";
import { createSupabaseServerClient } from "@/lib/supabase/server";

export async function requireAdmin() {
  const supabase = await createSupabaseServerClient();
  const { data: { user }, error } = await supabase.auth.getUser();

  if (error || !user) redirect("/login");

  const { data: role, error: roleError } = await supabase
    .from("admin_roles")
    .select("role")
    .eq("user_id", user.id)
    .maybeSingle();

  if (roleError || !role) redirect("/unauthorized");

  return { supabase, user, role: role.role as string };
}
