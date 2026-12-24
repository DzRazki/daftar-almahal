// يجعل بريد Google الذي سجّل به المستخدم في التطبيق هو حساب الأدمن لنقاط البيع.
// الإثبات: توكن جلسة مشروع النسخ الاحتياطي (Google). نتحقق منه بقراءة /auth/v1/user فقط (لا نكتب شيئاً هناك).
// ثم ننشئ (أو نحدّث كلمة مرور) حساب الأدمن بنفس البريد، مؤكَّداً، في مشروع نقاط البيع.
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const BACKUP_URL = "https://kgyfnzmnodgbnywxvyea.supabase.co";
const BACKUP_KEY = "sb_publishable_OaL9OV5BeFp_NmvPb58Aww_qrQQYETW";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);
  try {
    const body = await req.json();
    const token = String(body.access_token ?? "");
    const password = String(body.password ?? "");
    if (!token) return json({ error: "unauthorized" }, 401);
    if (password.length < 8) return json({ error: "weak_password" }, 400);

    const r = await fetch(`${BACKUP_URL}/auth/v1/user`, {
      headers: { Authorization: `Bearer ${token}`, apikey: BACKUP_KEY },
    });
    if (!r.ok) return json({ error: "unauthorized" }, 401);
    const u = await r.json();
    const email = String(u?.email ?? "").trim().toLowerCase();
    const viaGoogle = Array.isArray(u?.identities) && u.identities.some((i: any) => i.provider === "google");
    if (!email || !viaGoogle || !u?.email_confirmed_at) return json({ error: "not_google_account" }, 403);

    const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
      { auth: { persistSession: false } });

    const { data: created, error } = await admin.auth.admin.createUser({
      email, password, email_confirm: true, user_metadata: { role: "admin", via: "google" },
    });
    if (error || !created?.user) {
      // موجود مسبقاً: نؤكده ونضبط كلمة المرور (المالك أثبت ملكية البريد عبر Google)
      let found: any = null;
      for (let page = 1; page <= 20 && !found; page++) {
        const { data } = await admin.auth.admin.listUsers({ page, perPage: 200 });
        found = data?.users?.find((x: any) => (x.email ?? "").toLowerCase() === email);
        if (!data?.users?.length || data.users.length < 200) break;
      }
      if (!found) return json({ error: "create_failed", detail: error?.message }, 400);
      if (String(found.email).endsWith("@sellers.matjari.invalid")) return json({ error: "forbidden" }, 403);
      const { error: uErr } = await admin.auth.admin.updateUserById(found.id, { password, email_confirm: true });
      if (uErr) return json({ error: "update_failed", detail: uErr.message }, 400);
    }
    return json({ email });
  } catch (e) {
    return json({ error: "server_error", detail: String(e) }, 500);
  }
});
