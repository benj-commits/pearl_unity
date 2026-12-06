"use server";

// Deliberately no suspend/delete action in the scaffold. Such actions must be
// server-authorised, input-validated, audited and covered by integration tests.
export async function reservedForAuditedUserActions() {
  throw new Error("User mutation actions are not enabled in this foundation release.");
}
