-- Campeones Barber Shop: usar el horario general cuando el barbero no tenga horario individual.
-- Si existe horario individual, se aplica la intersección con el horario general.

CREATE OR REPLACE FUNCTION private.bd_disponibilidad_barberos(p_fecha date, p_servicio_id uuid, p_barbero_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(barbero_id uuid, barbero_nombre text, foto_url text, hora_inicio time without time zone, hora_fin time without time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_duracion integer;
begin
  if p_fecha is null or p_fecha < (now() at time zone 'America/Mexico_City')::date then
    return;
  end if;

  select s.duracion_minutos
    into v_duracion
  from public.bd_servicios s
  where s.id = p_servicio_id
    and s.activo = true;

  if v_duracion is null then
    return;
  end if;

  return query
  select
    b.id,
    b.nombre,
    b.foto_url,
    gs.inicio::time,
    (gs.inicio + make_interval(mins => v_duracion))::time
  from public.bd_barberos b
  join public.bd_usuarios u
    on u.id = b.usuario_id
   and u.activo = true
   and u.rol = 'barbero'
  join auth.users au
    on au.id = u.id
   and au.email_confirmed_at is not null
  join lateral (
    select
      greatest(h.hora_inicio, coalesce(bh.hora_inicio, h.hora_inicio)) as apertura,
      least(h.hora_fin, coalesce(bh.hora_fin, h.hora_fin)) as cierre
    from public.bd_horarios h
    left join public.bd_barbero_horarios bh
      on bh.barbero_id = b.id
     and bh.dia_semana = h.dia_semana
    where h.dia_semana = extract(dow from p_fecha)::smallint
      and h.cerrado = false
      and coalesce(bh.cerrado, false) = false
  ) horario on horario.apertura < horario.cierre
  cross join lateral generate_series(
    (p_fecha + horario.apertura)::timestamp,
    (p_fecha + horario.cierre - make_interval(mins => v_duracion))::timestamp,
    interval '30 minutes'
  ) as gs(inicio)
  where b.activo = true
    and b.foto_url is not null
    and (p_barbero_id is null or b.id = p_barbero_id)
    and (
      p_fecha > (now() at time zone 'America/Mexico_City')::date
      or gs.inicio > (now() at time zone 'America/Mexico_City')
    )
    and not exists (
      select 1
      from public.bd_citas c
      where c.fecha = p_fecha
        and c.estado in ('pendiente', 'confirmada')
        and c.hora_inicio < (gs.inicio + make_interval(mins => v_duracion))::time
        and c.hora_fin > gs.inicio::time
        and c.barbero_id = b.id
    )
  order by b.orden, b.nombre, gs.inicio;
end;
$function$


CREATE OR REPLACE FUNCTION private.bd_crear_cita_publica(p_cliente_nombre text, p_cliente_telefono text, p_cliente_email text, p_servicio_id uuid, p_fecha date, p_hora time without time zone, p_notas text, p_barbero_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_duracion integer;
  v_fin time;
  v_barbero uuid;
  v_nombre_barbero text;
  v_foto text;
  v_inicio_horario time;
  v_fin_horario time;
  v_cerrado boolean;
  v_id uuid;
  v_numero text;
  v_mensaje text;
  v_local_now timestamp := now() at time zone 'America/Mexico_City';
begin
  if length(trim(coalesce(p_cliente_nombre, ''))) < 2
     or length(trim(coalesce(p_cliente_nombre, ''))) > 100 then
    raise exception 'Escribe tu nombre completo.';
  end if;

  if length(trim(coalesce(p_cliente_telefono, ''))) > 25
     or length(regexp_replace(coalesce(p_cliente_telefono, ''), '[^0-9]', '', 'g')) not between 10 and 15 then
    raise exception 'Escribe un teléfono válido de 10 a 15 dígitos.';
  end if;

  if coalesce(p_cliente_email, '') <> ''
     and (length(p_cliente_email) > 254
       or p_cliente_email !~* '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$') then
    raise exception 'Escribe un correo válido.';
  end if;

  if length(coalesce(p_notas, '')) > 300 then
    raise exception 'Las notas no pueden superar 300 caracteres.';
  end if;

  if p_fecha is null or p_fecha < v_local_now::date then
    raise exception 'Selecciona una fecha válida.';
  end if;

  if p_hora is null then
    raise exception 'Selecciona una hora.';
  end if;

  select s.duracion_minutos
    into v_duracion
  from public.bd_servicios s
  where s.id = p_servicio_id
    and s.activo = true;

  if v_duracion is null then
    raise exception 'El servicio seleccionado ya no está disponible.';
  end if;

  v_fin := p_hora + make_interval(mins => v_duracion);

  if exists (
    select 1
    from public.bd_citas c
    where regexp_replace(c.cliente_telefono, '[^0-9]', '', 'g') =
          regexp_replace(p_cliente_telefono, '[^0-9]', '', 'g')
      and c.fecha = p_fecha
      and c.estado in ('pendiente', 'confirmada')
      and c.hora_inicio < v_fin
      and c.hora_fin > p_hora
  ) then
    raise exception 'Ya tienes una reservación en ese horario.';
  end if;

  if p_fecha = v_local_now::date and p_hora <= v_local_now::time then
    raise exception 'Ese horario ya pasó.';
  end if;

  if p_barbero_id is not null then
    v_barbero := p_barbero_id;

    if not exists (
      select 1
      from public.bd_barberos b
      join public.bd_usuarios u
        on u.id = b.usuario_id
       and u.activo = true
       and u.rol = 'barbero'
      join auth.users au
        on au.id = u.id
       and au.email_confirmed_at is not null
      where b.id = v_barbero
        and b.activo = true
        and b.foto_url is not null
    ) then
      raise exception 'El barbero seleccionado ya no está disponible.';
    end if;

    perform pg_advisory_xact_lock(hashtext(p_fecha::text || ':' || v_barbero::text));

    select
      greatest(h.hora_inicio, coalesce(bh.hora_inicio, h.hora_inicio)),
      least(h.hora_fin, coalesce(bh.hora_fin, h.hora_fin)),
      (h.cerrado or coalesce(bh.cerrado, false))
    into v_inicio_horario, v_fin_horario, v_cerrado
    from public.bd_horarios h
    left join public.bd_barbero_horarios bh
      on bh.barbero_id = v_barbero
     and bh.dia_semana = h.dia_semana
    where h.dia_semana = extract(dow from p_fecha)::smallint;

    if not found
       or v_cerrado
       or v_inicio_horario is null
       or v_fin_horario is null
       or v_inicio_horario >= v_fin_horario
       or p_hora < v_inicio_horario
       or v_fin > v_fin_horario then
      raise exception 'El barbero no trabaja en ese horario.';
    end if;

    if mod(extract(epoch from (p_hora - v_inicio_horario))::integer, 1800) <> 0 then
      raise exception 'Selecciona uno de los horarios disponibles.';
    end if;

    if exists (
      select 1
      from public.bd_citas c
      where c.fecha = p_fecha
        and c.estado in ('pendiente', 'confirmada')
        and c.hora_inicio < v_fin
        and c.hora_fin > p_hora
        and c.barbero_id = v_barbero
    ) then
      raise exception 'Ese horario ya fue ocupado para el barbero elegido. Selecciona otro.';
    end if;
  else
    for v_barbero in
      select b.id
      from public.bd_barberos b
      join public.bd_usuarios u
        on u.id = b.usuario_id
       and u.activo = true
       and u.rol = 'barbero'
      join auth.users au
        on au.id = u.id
       and au.email_confirmed_at is not null
      where b.activo = true
        and b.foto_url is not null
      order by b.orden, b.nombre
    loop
      perform pg_advisory_xact_lock(hashtext(p_fecha::text || ':' || v_barbero::text));

      select
        greatest(h.hora_inicio, coalesce(bh.hora_inicio, h.hora_inicio)),
        least(h.hora_fin, coalesce(bh.hora_fin, h.hora_fin)),
        (h.cerrado or coalesce(bh.cerrado, false))
      into v_inicio_horario, v_fin_horario, v_cerrado
      from public.bd_horarios h
      left join public.bd_barbero_horarios bh
        on bh.barbero_id = v_barbero
       and bh.dia_semana = h.dia_semana
      where h.dia_semana = extract(dow from p_fecha)::smallint;

      if found
         and not v_cerrado
         and v_inicio_horario is not null
         and v_fin_horario is not null
         and v_inicio_horario < v_fin_horario
         and p_hora >= v_inicio_horario
         and v_fin <= v_fin_horario
         and mod(extract(epoch from (p_hora - v_inicio_horario))::integer, 1800) = 0
         and not exists (
           select 1
           from public.bd_citas c
           where c.fecha = p_fecha
             and c.estado in ('pendiente', 'confirmada')
             and c.hora_inicio < v_fin
             and c.hora_fin > p_hora
             and c.barbero_id = v_barbero
         ) then
        exit;
      end if;

      v_barbero := null;
    end loop;

    if v_barbero is null then
      raise exception 'No hay barberos disponibles en ese horario. Elige otra hora.';
    end if;
  end if;

  select b.nombre, b.foto_url
    into v_nombre_barbero, v_foto
  from public.bd_barberos b
  where b.id = v_barbero;

  insert into public.bd_citas(
    cliente_nombre, cliente_telefono, cliente_email, servicio_id,
    barbero_id, fecha, hora_inicio, hora_fin, notas, estado
  )
  values (
    trim(p_cliente_nombre), trim(p_cliente_telefono),
    nullif(trim(coalesce(p_cliente_email, '')), ''),
    p_servicio_id, v_barbero, p_fecha, p_hora, v_fin,
    nullif(trim(coalesce(p_notas, '')), ''), 'pendiente'
  )
  returning id into v_id;

  v_mensaje := format(
    'Cliente: %s%%0ATeléfono: %s%%0ACorreo: %s%%0AServicio: %s%%0AFecha: %s%%0AHora: %s%%0ABarbero: %s',
    trim(p_cliente_nombre), trim(p_cliente_telefono),
    coalesce(nullif(trim(p_cliente_email), ''), 'No proporcionado'),
    (select s.nombre from public.bd_servicios s where s.id = p_servicio_id),
    p_fecha::text, to_char(p_hora, 'HH24:MI'), v_nombre_barbero
  );
  v_mensaje := replace(v_mensaje, '%0A', chr(10));

  for v_numero in
    select unnest(c.whatsapp_numeros)
    from public.bd_configuracion c
    where c.id = true
  loop
    v_numero := regexp_replace(coalesce(v_numero, ''), '[^0-9]', '', 'g');
    if length(v_numero) = 10 then
      v_numero := '52' || v_numero;
    end if;

    if length(v_numero) between 12 and 15 then
      insert into public.bd_notificaciones_whatsapp(cita_id, numero, mensaje, foto_url)
      values (v_id, v_numero, v_mensaje, v_foto)
      on conflict (cita_id, numero) do nothing;
    end if;
  end loop;

  return v_id;
end;
$function$

