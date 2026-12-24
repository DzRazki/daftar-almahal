// تغيير كلمة مرور بائع (أدمن المحل فقط). يعمل بمفتاح الخدمة على الخادم.
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);
  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const caller = createClient(url, anon, {
      global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } },
    });
    const { data: u } = await caller.auth.getUser();
    if (!u?.user) return json({ error: "unauthorized" }, 401);

    const body = await req.json();
    const shopId = String(body.shop_id ?? "");
    const userId = String(body.user_id ?? "");
    const password = String(body.password ?? "");
    if (password.length < 8) return json({ error: "weak_password" }, 400);

    const admin = createClient(url, service, { auth: { persistSession: false } });
    const { data: me } = await admin.from("shop_members").select("role, active")
      .eq("shop_id", shopId).eq("user_id", u.user.id).maybeSingle();
    if (!me || me.role !== "admin" || !me.active) return json({ error: "forbidden" }, 403);

    const { data: target } = await admin.from("shop_members").select("role, pos_id")
      .eq("shop_id", shopId).eq("user_id", userId).maybeSingle();
    if (!target || target.role !== "seller") return json({ error: "not_a_seller" }, 400);

    const { error } = await admin.auth.admin.updateUserById(userId, { password });
    if (error) return json({ error: "update_failed", detail: error.message }, 400);

    await admin.from("audit_log").insert({
      shop_id: shopId, user_id: u.user.id, pos_id: target.pos_id, action: "seller.password_reset",
      entity: "shop_members", entity_id: userId, details: {},
    });
    return json({ ok: true });
  } catch (e) {
    return json({ error: "server_error", detail: String(e) }, 500);
  }
});
