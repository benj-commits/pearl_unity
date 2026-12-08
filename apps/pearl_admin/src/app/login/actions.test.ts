import { beforeEach, describe, expect, it, vi } from "vitest";

const { createSupabaseServerClientMock, redirectMock } = vi.hoisted(() => ({
  createSupabaseServerClientMock: vi.fn(),
  redirectMock: vi.fn((path: string): never => {
    throw new Error(`redirect:${path}`);
  }),
}));

vi.mock("next/navigation", () => ({ redirect: redirectMock }));
vi.mock("@/lib/supabase/server", () => ({
  createSupabaseServerClient: createSupabaseServerClientMock,
}));

import { signInAction } from "./actions";

function formData() {
  return { get: (key: string) => ({ email: "admin@example.test", password: "test-password" }[key as "email" | "password"] ?? null) } as unknown as FormData;
}

function mockClient(rpc: ReturnType<typeof vi.fn>, signOut = vi.fn().mockResolvedValue({ error: null })) {
  const client = {
    auth: { signInWithPassword: vi.fn().mockResolvedValue({ error: null }), signOut },
    rpc,
  };
  createSupabaseServerClientMock.mockResolvedValue(client);
  return client;
}

describe("admin sign-in session registration", () => {
  beforeEach(() => {
    vi.clearAllMocks();
  });

  it("only proceeds to MFA after the registry RPC succeeds", async () => {
    const rpc = vi.fn().mockResolvedValue({ error: null });
    mockClient(rpc);

    await expect(signInAction(formData())).rejects.toThrow("redirect:/mfa");
    expect(rpc).toHaveBeenCalledWith("register_my_device_session", expect.objectContaining({
      p_device_key: expect.stringMatching(/^[0-9a-f-]{36}$/),
      p_device_label: "Pearl Unity admin web session",
      p_platform: "web",
    }));
    expect(redirectMock).toHaveBeenCalledWith("/mfa");
  });

  it("fails closed on thrown registration and cleanup exceptions", async () => {
    const rpc = vi.fn()
      .mockRejectedValueOnce(new Error("registration transport failure"))
      .mockRejectedValueOnce(new Error("revocation transport failure"));
    const signOut = vi.fn().mockRejectedValue(new Error("sign-out transport failure"));
    mockClient(rpc, signOut);

    await expect(signInAction(formData())).rejects.toThrow("redirect:/login?error=session");
    expect(rpc).toHaveBeenNthCalledWith(1, "register_my_device_session", expect.any(Object));
    expect(rpc).toHaveBeenNthCalledWith(2, "revoke_my_current_device_session", expect.any(Object));
    expect(signOut).toHaveBeenCalledOnce();
    expect(redirectMock).toHaveBeenCalledWith("/login?error=session");
    expect(redirectMock).not.toHaveBeenCalledWith("/mfa");
  });

  it("fails closed when registration returns a database error", async () => {
    const rpc = vi.fn()
      .mockResolvedValueOnce({ error: new Error("database rejected registration") })
      .mockResolvedValueOnce({ error: null });
    const signOut = vi.fn().mockResolvedValue({ error: null });
    mockClient(rpc, signOut);

    await expect(signInAction(formData())).rejects.toThrow("redirect:/login?error=session");
    expect(rpc).toHaveBeenNthCalledWith(2, "revoke_my_current_device_session", expect.any(Object));
    expect(signOut).toHaveBeenCalledOnce();
  });
});
