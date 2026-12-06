"use server";

import { revalidatePath } from "next/cache";
import { requireAdmin } from "@/lib/auth";

const allowedStatuses = new Set(["reviewing", "resolved", "dismissed"]);
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

export async function updateReportStatus(formData: FormData) {
  const reportId = String(formData.get("reportId") ?? "");
  const status = String(formData.get("status") ?? "");
  if (!uuidPattern.test(reportId) || !allowedStatuses.has(status)) {
    throw new Error("Invalid report review request.");
  }

  const { supabase, role } = await requireAdmin();
  if (!["owner", "admin", "moderator"].includes(role)) {
    throw new Error("Moderator permission is required to review reports.");
  }

  const { error } = await supabase.rpc("review_report", {
    target_report_id: reportId,
    new_status: status,
  });
  if (error) throw new Error("Could not update this report.");
  revalidatePath("/reports");
}
