import { redirect } from "next/navigation";
import { createSupabaseServerClient } from "@/lib/supabase/server";
import { MfaForm } from "./mfa-form";

export default async function MfaPage({
  searchParams,
}: {
  searchParams: Promise<{ error?: string }>;
}) {
  const params = await searchParams;
  const supabase = await createSupabaseServerClient();
  const { data: { user }, error: userError } = await supabase.auth.getUser();
  if (userError || !user) redirect("/login");

  let currentLevel: string | null | undefined;
  let factors: { id: string; label: string }[];
  try {
    const assuranceResult = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
    if (assuranceResult.error) return <SecurityError />;
    currentLevel = assuranceResult.data?.currentLevel;

    const factorResult = await supabase.auth.mfa.listFactors();
    if (factorResult.error) return <SecurityError />;
    factors = factorResult.data.totp
      .filter((factor) => factor.status === "verified")
      .map((factor, index) => ({
        id: factor.id,
        label: factor.friendly_name?.trim() || `Authenticator ${index + 1}`,
      }));
  } catch {
    return <SecurityError />;
  }

  if (currentLevel === "aal2" && factors.length > 0) redirect("/dashboard");
  return <MfaForm factors={factors} error={params.error === "verify" ? "verify" : undefined} />;
}

function SecurityError() {
  return (
    <main className="login-page">
      <section className="login-card">
        <div className="login-brand">PEARL <span>UNITY</span></div>
        <p role="alert">Your secure sign-in could not be checked. Please sign in again or contact the project owner.</p>
        <a href="/login" className="button button-accent">Return to sign-in</a>
      </section>
    </main>
  );
}
