"use client";

export default function AdminError({ reset }: { error: Error & { digest?: string }; reset: () => void }) {
  return <main className="content"><h1>Something went wrong</h1>
    <p>Unable to load this administration page.</p>
    <button className="button" onClick={() => reset()}>Try again</button>
  </main>;
}
