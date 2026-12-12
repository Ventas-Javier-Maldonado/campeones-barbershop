-- Campeones Barber Shop
-- Public contact fields only. Never grant anon access to whatsapp_numeros.
grant select (telefono, movil, direccion, facebook_url)
on table public.bd_configuracion to anon;
