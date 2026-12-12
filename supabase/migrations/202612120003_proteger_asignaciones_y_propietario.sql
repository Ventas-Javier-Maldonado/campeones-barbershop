-- Campeones Barber Shop
-- Prevent duplicate live chair assignments, even under concurrent requests.
create unique index if not exists bd_asignaciones_un_sillon_activo_uidx
on public.bd_asignaciones_sillones (sillon_id)
where liberado_at is null;

create unique index if not exists bd_asignaciones_un_barbero_activo_uidx
on public.bd_asignaciones_sillones (barbero_id)
where liberado_at is null;

-- Owner activation requires the authorized, email-confirmed Auth identity.
create or replace function private.bd_registrar_propietario()
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_id uuid := auth.uid();
  v_email text := lower(coalesce(auth.jwt() ->> 'email',''));
begin
  if v_id is null then
    raise exception 'Debes iniciar sesión.';
  end if;

  if v_email <> 'ventas.rodrigomaldonado@gmail.com' then
    raise exception 'Este correo no está autorizado para activar la cuenta maestra.';
  end if;

  if not exists (
    select 1
    from auth.users au
    where au.id = v_id
      and lower(au.email) = v_email
      and au.email_confirmed_at is not null
  ) then
    raise exception 'Confirma el correo autorizado antes de activar la cuenta propietaria.';
  end if;

  perform pg_advisory_xact_lock(71290012);

  if exists (
    select 1 from public.bd_usuarios where rol = 'propietario'
  ) then
    raise exception 'La cuenta propietaria ya fue configurada.';
  end if;

  insert into public.bd_usuarios(id,email,nombre,rol,activo)
  values (
    v_id,
    v_email,
    coalesce(nullif(auth.jwt() -> 'user_metadata' ->> 'full_name',''),'Campeones Administrador'),
    'propietario',
    true
  );

  return jsonb_build_object('ok',true,'email',v_email,'rol','propietario');
end;
$function$;
