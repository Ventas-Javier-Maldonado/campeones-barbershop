import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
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
    const authHeader = req.headers.get("Authorization");
    if (!authHeader?.startsWith("Bearer ")) return reply({ error: "Inicia sesión." }, 401);

    const url = Deno.env.get("SUPABASE_URL");
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !anonKey || !serviceKey) return reply({ error: "Falta configuración segura del servidor." }, 503);

    const token = authHeader.slice(7);
    const userClient = createClient(url, anonKey, {
      global: { headers: { Authorization: authHeader } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const adminClient = createClient(url, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const { data: authData, error: authError } = await userClient.auth.getUser(token);
    if (authError || !authData.user) return reply({ error: "La sesión no es válida." }, 401);

    const { data: owner, error: ownerError } = await userClient
      .from("bd_usuarios")
      .select("rol,activo")
      .eq("id", authData.user.id)
      .maybeSingle();

    if (ownerError || !owner || !owner.activo || !["propietario", "administrador"].includes(owner.rol)) {
      return reply({ error: "No tienes permiso para administrar usuarios." }, 403);
    }

    const body = await req.json();
    const email = String(body.email ?? "").trim().toLowerCase();
    const nombre = String(body.nombre ?? "").trim();
    const telefono = String(body.telefono ?? "").trim();
    const rol = String(body.rol ?? "").trim();

    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return reply({ error: "Correo no válido." }, 400);
    if (nombre.length < 2 || nombre.length > 100) return reply({ error: "Escribe un nombre válido." }, 400);
    if (telefono.length > 30 || (telefono && !/^[+0-9() .-]{7,30}$/.test(telefono))) return reply({ error: "Escribe un teléfono válido." }, 400);
    const allowedRoles = owner.rol === "propietario" ? ["administrador", "encargado", "barbero", "recepcionista"] : ["encargado", "barbero", "recepcionista"];
    if (!allowedRoles.includes(rol)) return reply({ error: "Solo el propietario puede invitar a otro administrador." }, 403);

    const { data: invitation, error: inviteError } = await adminClient.auth.admin.inviteUserByEmail(email, {
      data: { full_name: nombre },
      redirectTo: "https://ventas-javier-maldonado.github.io/campeones-barbershop/admin.html",
    });
    if (inviteError || !invitation.user) return reply({ error: inviteError?.message ?? "No se pudo enviar la invitación." }, 400);

    const { error: insertError } = await adminClient.from("bd_usuarios").insert({
      id: invitation.user.id,
      email,
      nombre,
      telefono: telefono || null,
      rol,
      activo: true,
    });

    if (insertError) {
      await adminClient.auth.admin.deleteUser(invitation.user.id);
      return reply({ error: "No se pudo registrar el usuario. Se canceló la invitación." }, 409);
    }

    return reply({ ok: true, email, rol });
  } catch (error) {
    return reply({ error: error instanceof Error ? error.message : "Error interno." }, 500);
  }
});