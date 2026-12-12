-- Remove duplicate indexes; the base schema already creates the canonical unique indexes.
drop index if exists public.bd_asignaciones_un_sillon_activo_uidx;
drop index if exists public.bd_asignaciones_un_barbero_activo_uidx;
