import { signInAction } from "./actions";

export default async function LoginPage({
  searchParams,
}: {
  searchParams: Promise<{ error?: string }>;
}) {
  const params = await searchParams;
  const message = params.error === "invite"
    ? "That invitation link is invalid or expired. Ask an administrator to send a new one."
    : params.error
      ? "Sign-in failed. Check your details."
      : null;
  return (
    <main className="login-page">
      <form action={signInAction} className="login-card">
        <div className="login-brand">PEARL <span>UNITY</span></div>
        <span className="eyebrow">ADMIN CONSOLE</span>
        <p className="login-subtitle">Sign in to manage the Pearl Unity platform.</p>
        {message && <p role="alert" style={{ color: "#D92332" }}>{message}</p>}
        <label className="login-label">Email address<input className="input" name="email" type="email" required autoComplete="username" placeholder="admin@example.com" /></label>
        <label className="login-label">Password<input className="input" name="password" type="password" required autoComplete="current-password" placeholder="Enter your password" /></label>
        <button className="button button-accent" type="submit">Sign in</button>
        <small className="login-footnote">Admin role is verified on the server after authentication. Production MFA is not yet implemented.</small>
      </form>
    </main>
  );
}
