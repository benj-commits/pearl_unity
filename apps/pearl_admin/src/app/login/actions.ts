"use server";

import { randomUUID } from "node:crypto";
import { redirect } from "next/navigation";
import { createSupabaseServerClient } from "@/lib/supabase/server";

export async function signInAction(formData: FormData) {
  const email = String(formData.get("email") ?? "").trim();
  const password = String(formData.get("password") ?? "");
  if (!email || !password) redirect("/login?error=missing");

  const supabase = await createSupabaseServerClient();
  const { error } = await supabase.auth.signInWithPassword({ email, password });
  if (error) redirect("/login?error=invalid");

  // Bind this web session to the authenticated JWT before allowing the MFA flow.
  // The random key is device metadata, never an authorization credential.
  const deviceKey = randomUUID();
  let registrationFailed = false;
  try {
    const { error: sessionError } = await supabase.rpc("register_my_device_session", {
      p_device_key: deviceKey,
      p_device_label: "Pearl Unity admin web session",
      p_platform: "web",
    });
    registrationFailed = Boolean(sessionError);
  } catch {
    registrationFailed = true;
  }

  if (registrationFailed) {
    // The registration may have committed even if its response was lost.
    try {
      await supabase.rpc("revoke_my_current_device_session", { p_device_key: deviceKey });
    } catch {
      // Database access still requires an active, non-revoked registry row.
    }
    try {
      await supabase.auth.signOut();
    } catch {
      // Never treat cleanup failure as a successful sign-in.
    }
    redirect("/login?error=session");
  }

  // /mfa chooses challenge vs first-time enrollment using the authenticated
  // session's current AAL and the server-side factor list. No next URL is accepted.
  redirect("/mfa");
}"use server";

import { redirect } from "next/navigation";
import { createSupabaseServerClient } from "@/lib/supabase/server";

export async function signInAction(formData: FormData) {
  const email = String(formData.get("email") ?? "").trim();
  const password = String(formData.get("password") ?? "");
  if (!email || !password) redirect("/login?error=missing");

  const supabase = await createSupabaseServerClient();
  const { error } = await supabase.auth.signInWithPassword({ email, password });
  if (error) redirect("/login?error=invalid");

  redirect("/dashboard");
}
