import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info, x-campeones-hook",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function reply(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return reply({ error: "Método no permitido." }, 405);

  try {
    const url = Deno.env.get("SUPABASE_URL");
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    const waToken = Deno.env.get("META_WA_ACCESS_TOKEN");
    const phoneNumberId = Deno.env.get("META_WA_PHONE_NUMBER_ID");
    const templateName = Deno.env.get("META_WA_TEMPLATE_NAME") ?? "campeones_new_booking";
    const templateLanguage = Deno.env.get("META_WA_TEMPLATE_LANGUAGE") ?? "es_MX";
    const apiVersion = Deno.env.get("META_WA_API_VERSION") ?? "v22.0";

    if (!url || !serviceKey || !anonKey) return reply({ error: "Falta configuración segura de Supabase." }, 503);
    const adminClient = createClient(url, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    let authorized = false;
    const hookSecret = req.headers.get("x-campeones-hook");
    if (hookSecret) {
      const { data: validHook, error: hookError } = await adminClient
        .rpc("bd_validar_hook_whatsapp", { p_secret: hookSecret });
      authorized = !hookError && validHook === true;
    }

    if (!authorized) {
      const authHeader = req.headers.get("Authorization");
      if (authHeader?.startsWith("Bearer ")) {
        const userClient = createClient(url, anonKey, {
          global: { headers: { Authorization: authHeader } },
          auth: { persistSession: false, autoRefreshToken: false },
        });
        const { data: authData, error: authError } = await userClient.auth.getUser(authHeader.slice(7));
        if (!authError && authData.user) {
          const { data: profile } = await userClient
            .from("bd_usuarios").select("rol,activo").eq("id", authData.user.id).maybeSingle();
          authorized = !!profile?.activo &&
            ["propietario", "administrador", "encargado", "recepcionista"].includes(profile.rol);
        }
      }
    }
    if (!authorized) return reply({ error: "Solicitud no autorizada." }, 401);
    if (!waToken || !phoneNumberId) {
      return reply({ error: "Faltan las credenciales de WhatsApp Business Cloud API. Los avisos quedan en cola hasta configurarlas." }, 503);
    }


    const staleAt = new Date(Date.now() - 5 * 60 * 1000).toISOString();
    await adminClient.from("bd_notificaciones_whatsapp")
      .update({ estado: "pendiente" })
      .eq("estado", "enviando")
      .lt("updated_at", staleAt);

    const { data: pending, error: queueError } = await adminClient
      .from("bd_notificaciones_whatsapp")
      .select("id,cita_id,numero,mensaje,foto_url,intentos")
      .eq("estado", "pendiente")
      .order("created_at", { ascending: true })
      .limit(50);

    if (queueError) return reply({ error: queueError.message }, 500);
    if (!pending?.length) return reply({ ok: true, sent: 0, failed: 0, message: "No hay avisos pendientes." });

    let sent = 0;
    let failed = 0;

    for (const item of pending) {
      const { data: claimed, error: claimError } = await adminClient
        .from("bd_notificaciones_whatsapp")
        .update({ estado: "enviando", intentos: Number(item.intentos || 0) + 1 })
        .eq("id", item.id)
        .eq("estado", "pendiente")
        .select("id")
        .maybeSingle();

      if (claimError || !claimed) continue;

      const { data: appointment } = await adminClient
        .from("bd_citas").select("estado").eq("id", item.cita_id).maybeSingle();
      if (!appointment || !["pendiente", "confirmada"].includes(appointment.estado)) {
        await adminClient.from("bd_notificaciones_whatsapp")
          .update({ estado: "error", respuesta_proveedor: "No enviado: la reservación ya fue cancelada o cerrada." })
          .eq("id", item.id);
        failed++;
        continue;
      }

      const digits = String(item.numero).replace(/\D/g, "");
      const recipient = digits.length === 10 ? "52" + digits : digits;
      if (recipient.length < 10 || recipient.length > 15 || !item.foto_url) {
        await adminClient.from("bd_notificaciones_whatsapp")
          .update({ estado: "error", respuesta_proveedor: "Número o fotografía del barbero no válidos." })
          .eq("id", item.id);
        failed++;
        continue;
      }

      const response = await fetch("https://graph.facebook.com/" + apiVersion + "/" + phoneNumberId + "/messages", {
        method: "POST",
        headers: { "Authorization": "Bearer " + waToken, "Content-Type": "application/json" },
        body: JSON.stringify({
          messaging_product: "whatsapp",
          to: recipient,
          type: "template",
          template: {
            name: templateName,
            language: { code: templateLanguage },
            components: [
              { type: "header", parameters: [{ type: "image", image: { link: item.foto_url } }] },
              { type: "body", parameters: [{ type: "text", text: String(item.mensaje).slice(0, 1024) }] },
            ],
          },
        }),
      });

      const payload = await response.json().catch(() => ({}));
      if (response.ok && payload?.messages?.[0]?.id) {
        await adminClient.from("bd_notificaciones_whatsapp")
          .update({ estado: "enviada", respuesta_proveedor: payload.messages[0].id, enviada_at: new Date().toISOString() })
          .eq("id", item.id);
        sent++;
      } else {
        await adminClient.from("bd_notificaciones_whatsapp")
          .update({ estado: "error", respuesta_proveedor: JSON.stringify(payload).slice(0, 2000) })
          .eq("id", item.id);
        failed++;
      }
    }

    return reply({ ok: failed === 0, sent, failed });
  } catch (error) {
    return reply({ error: error instanceof Error ? error.message : "Error interno." }, 500);
  }
});