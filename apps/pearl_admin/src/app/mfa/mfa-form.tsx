"use client";

import { useState } from "react";
import {
  beginTotpEnrollment,
  verifyEnrollmentAction,
  verifyTotpAction,
} from "./actions";

type FactorOption = { id: string; label: string };

export function MfaForm({ factors, error }: { factors: FactorOption[]; error?: string }) {
  const [setup, setSetup] = useState<{ factorId: string; qrCode: string } | null>(null);
  const [starting, setStarting] = useState(false);
  const [setupFailed, setSetupFailed] = useState(false);
  const hasFactors = factors.length > 0;

  async function startSetup() {
    setStarting(true);
    setSetupFailed(false);
    try {
      const result = await beginTotpEnrollment();
      if (!result.ok) {
        setSetupFailed(true);
        return;
      }
      setSetup({ factorId: result.factorId, qrCode: result.qrCode });
    } catch {
      setSetupFailed(true);
    } finally {
      setStarting(false);
    }
  }

  return (
    <main className="login-page">
      <section className="login-card" aria-labelledby="mfa-title">
        <div className="login-brand">PEARL <span>UNITY</span></div>
        <span className="eyebrow">ADMIN CONSOLE · SECURITY</span>
        <h1 id="mfa-title" style={{ margin: 0, fontSize: 23 }}>
          {hasFactors ? "Verify your authenticator" : "Set up an authenticator"}
        </h1>
        <p className="login-subtitle">
          {hasFactors
            ? "Enter the current six-digit code from one of your registered authenticator apps."
            : "An authenticator app is required before you can access the administration console."}
        </p>

        {error === "verify" && <p role="alert">That code could not be verified. Check the code and try again.</p>}
        {setupFailed && <p role="alert">Secure setup could not be started. Please retry or sign in again.</p>}

        {hasFactors ? (
          <form action={verifyTotpAction} className="mfa-form">
            {factors.length === 1 ? (
              <input type="hidden" name="factorId" value={factors[0].id} />
            ) : (
              <label className="login-label">
                Authenticator
                <select className="input" name="factorId" required defaultValue={factors[0].id}>
                  {factors.map((factor) => <option key={factor.id} value={factor.id}>{factor.label}</option>)}
                </select>
              </label>
            )}
            <label className="login-label">
              Six-digit code
              <input className="input" name="code" type="text" required inputMode="numeric" autoComplete="one-time-code" pattern="[0-9]{6}" minLength={6} maxLength={6} aria-describedby="mfa-recovery" />
            </label>
            <button className="button button-accent" type="submit">Verify and continue</button>
          </form>
        ) : setup ? (
          <div className="mfa-setup">
            <p className="login-subtitle">Scan this QR code with your authenticator app, then enter the six-digit code it generates.</p>
            <div className="mfa-qr"><img src={setup.qrCode} width="220" height="220" alt="One-time authenticator setup QR code" /></div>
            <form action={verifyEnrollmentAction} className="mfa-form">
              <input type="hidden" name="factorId" value={setup.factorId} />
              <label className="login-label">
                Six-digit code
                <input className="input" name="code" type="text" required inputMode="numeric" autoComplete="one-time-code" pattern="[0-9]{6}" minLength={6} maxLength={6} />
              </label>
              <button className="button button-accent" type="submit">Confirm authenticator</button>
            </form>
          </div>
        ) : (
          <button className="button button-accent" type="button" onClick={startSetup} disabled={starting}>
            {starting ? "Preparing secure setup…" : "Set up authenticator"}
          </button>
        )}

        <small className="login-footnote" id="mfa-recovery">
          {hasFactors
            ? "If you registered a backup authenticator, select it above. If you lose access to every registered factor, contact your Pearl Unity project owner; there is no recovery-code bypass."
            : "Keep your authenticator backed up securely. If you lose access to every registered factor, contact your Pearl Unity project owner; recovery codes are not configured."}
        </small>
        <a href="/login" className="login-footnote">Return to sign-in</a>
      </section>
    </main>
  );
}
