// إنشاء حساب بائع (أدمن فقط). يعمل بمفتاح الخدمة على الخادم، ولا يوجد هذا المفتاح في التطبيق.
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
    const posId = String(body.pos_id ?? "");
    const username = String(body.username ?? "").trim().toLowerCase();
    const password = String(body.password ?? "");
    const displayName = String(body.display_name ?? "").trim() || username;

    if (!/^[a-z0-9._-]{3,30}$/.test(username)) return json({ error: "invalid_username" }, 400);
    if (password.length < 8) return json({ error: "weak_password" }, 400);

    const admin = createClient(url, service, { auth: { persistSession: false } });

    const { data: m } = await admin.from("shop_members").select("role, active")
      .eq("shop_id", shopId).eq("user_id", u.user.id).maybeSingle();
    if (!m || m.role !== "admin" || !m.active) return json({ error: "forbidden" }, 403);

    const { data: pos } = await admin.from("pos_points").select("id, active")
      .eq("id", posId).eq("shop_id", shopId).maybeSingle();
    if (!pos || !pos.active) return json({ error: "pos_not_found" }, 400);

    const { data: shop } = await admin.from("shops").select("login_code").eq("id", shopId).single();
    if (!shop) return json({ error: "shop_not_found" }, 400);

    const { data: dup } = await admin.from("shop_members").select("user_id")
      .eq("shop_id", shopId).eq("username", username).maybeSingle();
    if (dup) return json({ error: "username_taken" }, 409);

    // البريد داخلي فقط: يُركَّب من اسم المستخدم ورمز المحل ولا يُستعمل للمراسلة
    const email = `${username}.${shop.login_code}@sellers.matjari.invalid`;
    const { data: created, error: cErr } = await admin.auth.admin.createUser({
      email, password, email_confirm: true,
      user_metadata: { role: "seller", display_name: displayName },
    });
    if (cErr || !created?.user) return json({ error: "create_failed", detail: cErr?.message }, 400);

    const { error: mErr } = await admin.from("shop_members").insert({
      shop_id: shopId, user_id: created.user.id, role: "seller",
      pos_id: posId, username, display_name: displayName,
    });
    if (mErr) {
      await admin.auth.admin.deleteUser(created.user.id);
      return json({ error: "member_failed", detail: mErr.message }, 400);
    }

    await admin.from("audit_log").insert({
      shop_id: shopId, user_id: u.user.id, pos_id: posId, action: "seller.create",
      entity: "shop_members", entity_id: created.user.id,
      details: { username, display_name: displayName },
    });
    return json({ user_id: created.user.id, username, login_code: shop.login_code });
  } catch (e) {
    return json({ error: "server_error", detail: String(e) }, 500);
  }
});
