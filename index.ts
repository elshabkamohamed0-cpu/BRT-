// Supabase Edge Function: notify
// Called by a Database Webhook on INSERT into public.reports.
// Configure secrets: RESEND_API_KEY, NOTIFY_EMAIL, META_WA_TOKEN, META_WA_PHONE_NUMBER_ID, NOTIFY_WHATSAPP
import { serve } from "https://deno.land/std@0.224.0/http/server.ts";

serve(async (req) => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const secret = Deno.env.get("DB_WEBHOOK_SECRET");
  if (secret && req.headers.get("x-brt-webhook-secret") !== secret) {
    return new Response("Unauthorized", { status: 401 });
  }
  const body = await req.json();
  const report = body.record ?? body;
  if (!report.ticket_no) return new Response("Missing report record", { status: 400 });

  const message = [
    "بلاغ مفقودات جديد - BRT",
    `رقم البلاغ: ${report.ticket_no}`,
    `نوع البلاغ: ${report.kind}`,
    `المحطة: ${report.station}`,
    `الحاجة: ${report.item} - ${report.color}`,
    `التاريخ: ${report.incident_date}`,
    `رقم تواصل المواطن: ${report.phone}`,
    `التفاصيل: ${report.details ?? "لا يوجد"}`
  ].join("\n");

  const results: string[] = [];
  const resendKey = Deno.env.get("RESEND_API_KEY");
  const notifyEmail = Deno.env.get("NOTIFY_EMAIL");
  if (resendKey && notifyEmail) {
    const r = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: { Authorization: `Bearer ${resendKey}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        from: Deno.env.get("EMAIL_FROM") ?? "BRT Lost & Found <onboarding@resend.dev>",
        to: [notifyEmail],
        subject: `بلاغ جديد ${report.ticket_no} - ${report.station}`,
        text: message
      })
    });
    results.push(`email:${r.status}`);
  }

  const waToken = Deno.env.get("META_WA_TOKEN");
  const waPhoneId = Deno.env.get("META_WA_PHONE_NUMBER_ID");
  const waTo = Deno.env.get("NOTIFY_WHATSAPP");
  if (waToken && waPhoneId && waTo) {
    const r = await fetch(`https://graph.facebook.com/v21.0/${waPhoneId}/messages`, {
      method: "POST",
      headers: { Authorization: `Bearer ${waToken}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        messaging_product: "whatsapp",
        to: waTo,
        type: "text",
        text: { body: message }
      })
    });
    results.push(`whatsapp:${r.status}`);
  }

  return Response.json({ ok: true, ticket_no: report.ticket_no, notifications: results });
});
