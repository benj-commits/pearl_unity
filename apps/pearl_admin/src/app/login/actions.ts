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

  // Protected Pearl Unity tables require the current Supabase Auth session
  // to be registered. PostgreSQL derives auth_session_id from the signed JWT;
  // this random device key is metadata only, never an authorization credential.
  const { error: registrationError } = await supabase.rpc("register_my_device_session", {
    p_device_key: randomUUID(),
    p_device_label: "Pearl Unity admin web session",
    p_platform: "web",
  });

  if (registrationError) {
    await supabase.auth.signOut();
    redirect("/login?error=session");
  }

  redirect("/dashboard");
}
