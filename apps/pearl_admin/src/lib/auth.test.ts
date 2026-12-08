import { beforeEach, describe, expect, it, vi } from "vitest";

const { createSupabaseServerClientMock, redirectMock } = vi.hoisted(() => ({
  createSupabaseServerClientMock: vi.fn(),
  redirectMock: vi.fn((path: string): never => { throw new Error(`redirect:${path}`); }),
}));

vi.mock("next/navigation", () => ({ redirect: redirectMock }));
vi.mock("@/lib/supabase/server", () => ({ createSupabaseServerClient: createSupabaseServerClientMock }));

import { requireAdmin } from "./auth";

function client(
  currentLevel: string | null,
  roleResult: { data: { role: string } | null; error: unknown } = { data: { role: "admin" }, error: null },
  assuranceError: Error | null = null,
) {
  const maybeSingle = vi.fn().mockResolvedValue(roleResult);
  const eq = vi.fn().mockReturnValue({ maybeSingle });
  const select = vi.fn().mockReturnValue({ eq });
  const from = vi.fn().mockReturnValue({ select });
  const supabase = {
    auth: {
      getUser: vi.fn().mockResolvedValue({ data: { user: { id: "user-1" } }, error: null }),
      mfa: {
        getAuthenticatorAssuranceLevel: vi.fn().mockResolvedValue({ data: { currentLevel }, error: assuranceError }),
        listFactors: vi.fn().mockResolvedValue({ data: { totp: [{ id: "factor-1", status: "verified" }] }, error: null }),
      },
    },
    from,
  };
  createSupabaseServerClientMock.mockResolvedValue(supabase);
  return { supabase, from, maybeSingle };
}

describe("requireAdmin assurance gate", () => {
  beforeEach(() => vi.clearAllMocks());

  it("requires aal2 before querying the admin role", async () => {
    const { from } = client("aal1");
    await expect(requireAdmin()).rejects.toThrow("redirect:/mfa");
    expect(from).not.toHaveBeenCalled();
  });

  it("fails closed when the assurance API errors", async () => {
    const { from } = client("aal1", undefined, new Error("unavailable"));
    await expect(requireAdmin()).rejects.toThrow("redirect:/login?error=auth");
    expect(from).not.toHaveBeenCalled();
  });

  it("requires a verified TOTP factor even if another factor reached aal2", async () => {
    const { supabase, from } = client("aal2");
    supabase.auth.mfa.listFactors.mockResolvedValue({ data: { totp: [] }, error: null });
    await expect(requireAdmin()).rejects.toThrow("redirect:/mfa");
    expect(from).not.toHaveBeenCalled();
  });

  it("preserves server-side role authorization once aal2 is established", async () => {
    const { from, maybeSingle } = client("aal2");
    await expect(requireAdmin()).resolves.toMatchObject({ role: "admin", user: { id: "user-1" } });
    expect(from).toHaveBeenCalledWith("admin_roles");
    expect(maybeSingle).toHaveBeenCalledOnce();
  });

  it("still rejects sessions without an admin role even at aal2", async () => {
    client("aal2", { data: null, error: null });
    await expect(requireAdmin()).rejects.toThrow("redirect:/unauthorized");
  });
});
