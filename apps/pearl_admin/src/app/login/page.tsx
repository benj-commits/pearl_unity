import { signInAction } from "./actions";

export default async function LoginPage({
  searchParams,
}: {
  searchParams: Promise<{ error?: string }>;
}) {
  const params = await searchParams;
  return (
    <main className="login-page">
      <form action={signInAction} className="login-card">
        <div className="login-brand">PEARL <span>UNITY</span></div>
        <span className="eyebrow">ADMIN CONSOLE</span>
        <p className="login-subtitle">Sign in to manage the Pearl Unity platform.</p>
        {params.error && <p role="alert" style={{ color: "#D92332" }}>{params.error === "session" ? "Sign-in succeeded, but the secure session could not be set up. Please try again." : params.error === "auth" ? "Your secure session could not be checked. Sign in again." : "Sign-in failed. Check your details."}</p>}
        <label className="login-label">Email address<input className="input" name="email" type="email" required autoComplete="username" placeholder="admin@example.com" /></label>
        <label className="login-label">Password<input className="input" name="password" type="password" required autoComplete="current-password" placeholder="Enter your password" /></label>
        <button className="button button-accent" type="submit">Sign in</button>
        <small className="login-footnote">Your secure web session is registered before MFA. Admin role and MFA assurance are checked on the server.</small>
      </form>
    </main>
  );
}import { signInAction } from "./actions";

export default async function LoginPage({
  searchParams,
}: {
  searchParams: Promise<{ error?: string }>;
}) {
  const params = await searchParams;
  return (
    <main className="login-page">
      <form action={signInAction} className="login-card">
        <div className="login-brand">PEARL <span>UNITY</span></div>
        <span className="eyebrow">ADMIN CONSOLE</span>
        <p className="login-subtitle">Sign in to manage the Pearl Unity platform.</p>
        {params.error && <p role="alert" style={{ color: "#D92332" }}>Sign-in failed. Check your details.</p>}
        <label className="login-label">Email address<input className="input" name="email" type="email" required autoComplete="username" placeholder="admin@example.com" /></label>
        <label className="login-label">Password<input className="input" name="password" type="password" required autoComplete="current-password" placeholder="Enter your password" /></label>
        <button className="button button-accent" type="submit">Sign in</button>
        <small className="login-footnote">Admin role is verified on the server after authentication. Production MFA is not yet implemented.</small>
      </form>
    </main>
  );
}
