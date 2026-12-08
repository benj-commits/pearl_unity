"use server";

import { redirect } from "next/navigation";
import { createSupabaseServerClient } from "@/lib/supabase/server";

export type EnrollmentResult =
  | { ok: true; factorId: string; qrCode: string }
  | { ok: false };

async function hasAuthenticatedUser(supabase: Awaited<ReturnType<typeof createSupabaseServerClient>>) {
  const { data: { user }, error } = await supabase.auth.getUser();
  return !error && Boolean(user);
}

export async function beginTotpEnrollment(): Promise<EnrollmentResult> {
  try {
    const supabase = await createSupabaseServerClient();
    if (!(await hasAuthenticatedUser(supabase))) return { ok: false };

    const { data: factorList, error: listError } = await supabase.auth.mfa.listFactors();
    if (
      listError ||
      // `totp` contains verified factors only. `all` also includes pending
      // enrollments, so use it to avoid creating another unverified secret.
      factorList.all.some((factor) => factor.factor_type === "totp")
    ) {
      return { ok: false };
    }

    const { data, error } = await supabase.auth.mfa.enroll({
      factorType: "totp",
      friendlyName: "Pearl Unity Admin",
      issuer: "Pearl Unity",
    });
    if (error || !data?.id || !data.totp?.qr_code) return { ok: false };

    // Supabase returns an SVG data URI containing the one-time TOTP seed. Only
    // return the QR needed for setup; never log, render, or return the raw seed/URI.
    const qrCode = data.totp.qr_code;
    if (!/^data:image\/svg\+xml(?:;[^,]*)?,/i.test(qrCode)) return { ok: false };
    return { ok: true, factorId: data.id, qrCode };
  } catch {
    return { ok: false };
  }
}

function submittedCode(formData: FormData) {
  const code = String(formData.get("code") ?? "").trim();
  const factorId = String(formData.get("factorId") ?? "").trim();
  if (!/^\d{6}$/.test(code) || !factorId || factorId.length > 128) return null;
  return { code, factorId };
}

async function completeVerification(factorId: string, code: string, mustBeUnverified: boolean) {
  const supabase = await createSupabaseServerClient();
  if (!(await hasAuthenticatedUser(supabase))) return false;

  const { data: factors, error: listError } = await supabase.auth.mfa.listFactors();
  if (listError) return false;
  // `totp` is the verified-only convenience list. Pending enrollments are
  // present only in `all`; select the correct list for the intended operation.
  const candidateFactors = mustBeUnverified ? factors.all : factors.totp;
  const factor = candidateFactors.find(
    (item) => item.id === factorId && item.factor_type === "totp",
  );
  if (!factor) return false;
  if (mustBeUnverified ? factor.status !== "unverified" : factor.status !== "verified") {
    return false;
  }
  // Do not allow another enrollment while a verified TOTP factor exists.
  if (mustBeUnverified && factors.totp.some((item) => item.status === "verified")) return false;

  const { data: challenge, error: challengeError } = await supabase.auth.mfa.challenge({ factorId });
  if (challengeError || !challenge?.id) return false;

  const { error: verifyError } = await supabase.auth.mfa.verify({
    factorId,
    challengeId: challenge.id,
    code,
  });
  if (verifyError) return false;

  // Verify the persisted factor state too; AAL2 alone could have come from a
  // different factor already active in the session.
  const { data: updatedFactors, error: updatedFactorsError } = await supabase.auth.mfa.listFactors();
  if (updatedFactorsError || !updatedFactors.totp.some((item) => item.id === factorId && item.status === "verified")) {
    return false;
  }
  const { data: assurance, error: assuranceError } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
  return !assuranceError && assurance?.currentLevel === "aal2";
}

export async function verifyTotpAction(formData: FormData) {
  const input = submittedCode(formData);
  if (!input) redirect("/mfa?error=verify");

  let verified = false;
  try {
    verified = await completeVerification(input.factorId, input.code, false);
  } catch {
    verified = false;
  }
  if (!verified) redirect("/mfa?error=verify");
  redirect("/dashboard");
}

export async function verifyEnrollmentAction(formData: FormData) {
  const input = submittedCode(formData);
  if (!input) redirect("/mfa?error=verify");

  let verified = false;
  try {
    verified = await completeVerification(input.factorId, input.code, true);
  } catch {
    verified = false;
  }
  if (!verified) redirect("/mfa?error=verify");
  redirect("/dashboard");
}"use server";

import { redirect } from "next/navigation";
import { createSupabaseServerClient } from "@/lib/supabase/server";

export type EnrollmentResult =
  | { ok: true; factorId: string; qrCode: string }
  | { ok: false };

async function hasAuthenticatedUser(supabase: Awaited<ReturnType<typeof createSupabaseServerClient>>) {
  const { data: { user }, error } = await supabase.auth.getUser();
  return !error && Boolean(user);
}

export async function beginTotpEnrollment(): Promise<EnrollmentResult> {
  try {
    const supabase = await createSupabaseServerClient();
    if (!(await hasAuthenticatedUser(supabase))) return { ok: false };

    const { data: factorList, error: listError } = await supabase.auth.mfa.listFactors();
    if (listError || factorList.totp.some((factor) => factor.status === "verified")) {
      return { ok: false };
    }

    const { data, error } = await supabase.auth.mfa.enroll({
      factorType: "totp",
      friendlyName: "Pearl Unity Admin",
      issuer: "Pearl Unity",
    });
    if (error || !data?.id || !data.totp?.qr_code) return { ok: false };

    // Supabase returns an SVG data URI containing the one-time TOTP seed. Only
    // return the QR needed for setup; never log, render, or return the raw seed/URI.
    const qrCode = data.totp.qr_code;
    if (!/^data:image\/svg\+xml(?:;[^,]*)?,/i.test(qrCode)) return { ok: false };
    return { ok: true, factorId: data.id, qrCode };
  } catch {
    return { ok: false };
  }
}

function submittedCode(formData: FormData) {
  const code = String(formData.get("code") ?? "").trim();
  const factorId = String(formData.get("factorId") ?? "").trim();
  if (!/^\d{6}$/.test(code) || !factorId || factorId.length > 128) return null;
  return { code, factorId };
}

async function completeVerification(factorId: string, code: string, mustBeUnverified: boolean) {
  const supabase = await createSupabaseServerClient();
  if (!(await hasAuthenticatedUser(supabase))) return false;

  const { data: factors, error: listError } = await supabase.auth.mfa.listFactors();
  if (listError) return false;
  const factor = factors.totp.find((item) => item.id === factorId);
  if (!factor || (mustBeUnverified ? factor.status !== "unverified" : factor.status !== "verified")) {
    return false;
  }
  // Do not allow another enrollment while a verified factor already exists.
  if (mustBeUnverified && factors.totp.some((item) => item.status === "verified")) return false;

  const { data: challenge, error: challengeError } = await supabase.auth.mfa.challenge({ factorId });
  if (challengeError || !challenge?.id) return false;

  const { error: verifyError } = await supabase.auth.mfa.verify({
    factorId,
    challengeId: challenge.id,
    code,
  });
  if (verifyError) return false;

  // Verify the persisted factor state too; AAL2 alone could have come from a
  // different factor already active in the session.
  const { data: updatedFactors, error: updatedFactorsError } = await supabase.auth.mfa.listFactors();
  if (updatedFactorsError || !updatedFactors.totp.some((item) => item.id === factorId && item.status === "verified")) {
    return false;
  }
  const { data: assurance, error: assuranceError } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
  return !assuranceError && assurance?.currentLevel === "aal2";
}

export async function verifyTotpAction(formData: FormData) {
  const input = submittedCode(formData);
  if (!input) redirect("/mfa?error=verify");

  let verified = false;
  try {
    verified = await completeVerification(input.factorId, input.code, false);
  } catch {
    verified = false;
  }
  if (!verified) redirect("/mfa?error=verify");
  redirect("/dashboard");
}

export async function verifyEnrollmentAction(formData: FormData) {
  const input = submittedCode(formData);
  if (!input) redirect("/mfa?error=verify");

  let verified = false;
  try {
    verified = await completeVerification(input.factorId, input.code, true);
  } catch {
    verified = false;
  }
  if (!verified) redirect("/mfa?error=verify");
  redirect("/dashboard");
}
