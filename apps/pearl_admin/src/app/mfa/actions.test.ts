import { beforeEach, describe, expect, it, vi } from "vitest";

const { createSupabaseServerClientMock, redirectMock } = vi.hoisted(() => ({
  createSupabaseServerClientMock: vi.fn(),
  redirectMock: vi.fn((path: string): never => { throw new Error(`redirect:${path}`); }),
}));

vi.mock("next/navigation", () => ({ redirect: redirectMock }));
vi.mock("@/lib/supabase/server", () => ({ createSupabaseServerClient: createSupabaseServerClientMock }));

import { beginTotpEnrollment, verifyEnrollmentAction, verifyTotpAction } from "./actions";

function makeClient(overrides: Record<string, unknown> = {}) {
  const client = {
    auth: {
      getUser: vi.fn().mockResolvedValue({ data: { user: { id: "user-1" } }, error: null }),
      mfa: {
        listFactors: vi.fn().mockResolvedValue({ data: { all: [], totp: [] }, error: null }),
        enroll: vi.fn().mockResolvedValue({
          data: { id: "factor-new", totp: { qr_code: "data:image/svg+xml;utf-8,<svg/>", secret: "never-return-this" } },
          error: null,
        }),
        challenge: vi.fn().mockResolvedValue({ data: { id: "challenge-1" }, error: null }),
        verify: vi.fn().mockResolvedValue({ data: {}, error: null }),
        getAuthenticatorAssuranceLevel: vi.fn().mockResolvedValue({ data: { currentLevel: "aal2" }, error: null }),
      },
    },
  };
  Object.assign(client.auth.mfa, overrides);
  createSupabaseServerClientMock.mockResolvedValue(client);
  return client;
}

function formData(factorId: string, code = "123456") {
  return { get: (key: string) => ({ factorId, code }[key as "factorId" | "code"] ?? null) } as unknown as FormData;
}

describe("admin TOTP actions", () => {
  beforeEach(() => vi.clearAllMocks());

  it("returns only the QR needed for enrollment, never the raw seed", async () => {
    const client = makeClient();
    const result = await beginTotpEnrollment();

    expect(result).toEqual({ ok: true, factorId: "factor-new", qrCode: "data:image/svg+xml;utf-8,<svg/>" });
    expect(JSON.stringify(result)).not.toContain("never-return-this");
    expect(client.auth.mfa.enroll).toHaveBeenCalledWith({
      factorType: "totp", friendlyName: "Pearl Unity Admin", issuer: "Pearl Unity",
    });
  });

  it("refuses to enroll over an existing verified factor", async () => {
    const client = makeClient({
      listFactors: vi.fn().mockResolvedValue({
        data: {
          all: [{ id: "existing", factor_type: "totp", status: "verified" }],
          totp: [{ id: "existing", factor_type: "totp", status: "verified" }],
        },
        error: null,
      }),
    });
    expect(await beginTotpEnrollment()).toEqual({ ok: false });
    expect(client.auth.mfa.enroll).not.toHaveBeenCalled();
  });

  it("refuses to create a second pending TOTP enrollment", async () => {
    const client = makeClient({
      listFactors: vi.fn().mockResolvedValue({
        data: { all: [{ id: "pending", factor_type: "totp", status: "unverified" }], totp: [] },
        error: null,
      }),
    });
    expect(await beginTotpEnrollment()).toEqual({ ok: false });
    expect(client.auth.mfa.enroll).not.toHaveBeenCalled();
  });

  it("challenges only a listed verified factor and requires AAL2 before redirect", async () => {
    const client = makeClient({
      listFactors: vi.fn().mockResolvedValue({
        data: {
          all: [{ id: "factor-1", factor_type: "totp", status: "verified" }],
          totp: [{ id: "factor-1", factor_type: "totp", status: "verified" }],
        },
        error: null,
      }),
    });
    await expect(verifyTotpAction(formData("factor-1"))).rejects.toThrow("redirect:/dashboard");
    expect(client.auth.mfa.challenge).toHaveBeenCalledWith({ factorId: "factor-1" });
    expect(client.auth.mfa.verify).toHaveBeenCalledWith({ factorId: "factor-1", challengeId: "challenge-1", code: "123456" });
  });

  it("rejects an unlisted factor and malformed code without challenging", async () => {
    const client = makeClient();
    await expect(verifyTotpAction(formData("not-mine"))).rejects.toThrow("redirect:/mfa?error=verify");
    await expect(verifyTotpAction(formData("not-mine", "12abc"))).rejects.toThrow("redirect:/mfa?error=verify");
    expect(client.auth.mfa.challenge).not.toHaveBeenCalled();
  });

  it("does not challenge an unverified factor via the sign-in verification action", async () => {
    const client = makeClient({
      listFactors: vi.fn().mockResolvedValue({
        data: { all: [{ id: "pending", factor_type: "totp", status: "unverified" }], totp: [] },
        error: null,
      }),
    });
    await expect(verifyTotpAction(formData("pending"))).rejects.toThrow("redirect:/mfa?error=verify");
    expect(client.auth.mfa.challenge).not.toHaveBeenCalled();
  });

  it("only verifies an unverified factor during initial enrollment", async () => {
    const client = makeClient({
      listFactors: vi.fn()
        .mockResolvedValueOnce({
          data: { all: [{ id: "factor-new", factor_type: "totp", status: "unverified" }], totp: [] },
          error: null,
        })
        .mockResolvedValueOnce({
          data: {
            all: [{ id: "factor-new", factor_type: "totp", status: "verified" }],
            totp: [{ id: "factor-new", factor_type: "totp", status: "verified" }],
          },
          error: null,
        }),
    });
    await expect(verifyEnrollmentAction(formData("factor-new"))).rejects.toThrow("redirect:/dashboard");
    expect(client.auth.mfa.verify).toHaveBeenCalledOnce();
  });
});
