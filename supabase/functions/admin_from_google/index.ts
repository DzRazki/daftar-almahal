// يربط حساب Google الحالي في التطبيق بمستخدم نقاط البيع، بلا كلمة مرور ثانية.
// 1) يتحقق الخادم من جلسة Google بقراءة /auth/v1/user فقط من مشروع النسخ الاحتياطي (لا يكتب هناك).
// 2) المفتاح هو معرّف Google الثابت (sub) وليس البريد: حساب Google = مستخدم واحد، ولا يُدمج أي مستخدمين بتشابه البريد.
// 3) ينشئ المستخدم أول مرة ببريد داخلي مشتق من sub، ثم يُصدر رمز دخول لمرة واحدة (token_hash) يحوّله التطبيق إلى جلسة.
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const BACKUP_URL = "https://kgyfnzmnodgbnywxvyea.supabase.co";
const BACKUP_KEY = "sb_publishable_OaL9OV5BeFp_NmvPb58Aww_qrQQYETW";

async function sha256Hex(text: string): Promise<string> {
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return Array.from(new Uint8Array(buf)).map((b) => b.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);
  try {
    const body = await req.json();
    const token = String(body.access_token ?? "");
    if (!token) return json({ error: "unauthorized" }, 401);

    const r = await fetch(`${BACKUP_URL}/auth/v1/user`, {
      headers: { Authorization: `Bearer ${token}`, apikey: BACKUP_KEY },
    });
    if (!r.ok) return json({ error: "unauthorized" }, 401);
    const u = await r.json();
    const google = Array.isArray(u?.identities) ? u.identities.find((i: any) => i.provider === "google") : null;
    const sub = String(google?.identity_data?.sub ?? google?.provider_id ?? "");
    const googleEmail = String(u?.email ?? "").trim().toLowerCase();
    if (!sub || !googleEmail || !u?.email_confirmed_at) return json({ error: "not_google_account" }, 403);

    const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
      { auth: { persistSession: false } });
    const internalEmail = `g.${(await sha256Hex(sub)).slice(0, 32)}@google.matjari.invalid`;

    const lookup = async () => {
      const { data } = await admin.from("google_identities").select("user_id").eq("google_sub", sub).maybeSingle();
      return data?.user_id as string | undefined;
    };

    let userId = await lookup();
    if (!userId) {
      let created = await admin.auth.admin.createUser({
        email: internalEmail, email_confirm: true,
        user_metadata: { via: "google", google_email: googleEmail },
      });
      let newId = created.data?.user?.id;
      if (!newId) {
        // سباق/إعادة محاولة: المستخدم الداخلي موجود مسبقاً (البريد مشتق من sub نفسه)
        for (let page = 1; page <= 20 && !newId; page++) {
          const { data } = await admin.auth.admin.listUsers({ page, perPage: 200 });
          newId = data?.users?.find((x: any) => (x.email ?? "").toLowerCase() === internalEmail)?.id;
          if (!data?.users?.length || data.users.length < 200) break;
        }
      }
      if (!newId) return json({ error: "create_failed", detail: created.error?.message }, 400);
      await admin.from("google_identities").upsert(
        { google_sub: sub, user_id: newId, email: googleEmail },
        { onConflict: "google_sub", ignoreDuplicates: true });
      userId = await lookup();
    }
    if (!userId) return json({ error: "create_failed" }, 400);

    const { data: link, error: linkErr } = await admin.auth.admin.generateLink({
      type: "magiclink", email: internalEmail,
    });
    const tokenHash = link?.properties?.hashed_token;
    if (linkErr || !tokenHash) return json({ error: "link_failed", detail: linkErr?.message }, 400);
    return json({ token_hash: tokenHash, email: googleEmail });
  } catch (e) {
    return json({ error: "server_error", detail: String(e) }, 500);
  }
});
