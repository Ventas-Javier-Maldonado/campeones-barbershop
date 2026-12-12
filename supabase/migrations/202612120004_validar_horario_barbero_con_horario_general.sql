-- Campeones Barber Shop
-- A missing barber-specific schedule inherits the business opening hours.
create or replace function private.bd_validar_horario_barbero()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_duration integer;
  v_open time;
  v_close time;
  v_closed boolean;
  v_changed boolean := true;
begin
  if tg_op='UPDATE' then
    v_changed := new.barbero_id is distinct from old.barbero_id
      or new.fecha is distinct from old.fecha
      or new.hora_inicio is distinct from old.hora_inicio
      or new.hora_fin is distinct from old.hora_fin
      or new.servicio_id is distinct from old.servicio_id;
  end if;

  if not v_changed or new.barbero_id is null then
    return new;
  end if;

  if tg_op='INSERT'
    or new.servicio_id is distinct from old.servicio_id
    or new.hora_inicio is distinct from old.hora_inicio
    or new.hora_fin is distinct from old.hora_fin then
    select s.duracion_minutos into v_duration
    from public.bd_servicios s where s.id=new.servicio_id;

    if v_duration is null
      or new.hora_fin<>(new.hora_inicio+make_interval(mins=>v_duration))::time then
      raise exception 'La duración de la cita no coincide con el servicio.';
    end if;
  end if;

  if not exists(
    select 1 from public.bd_barberos b
    join public.bd_usuarios u on u.id=b.usuario_id and u.activo=true and u.rol='barbero'
    join auth.users au on au.id=u.id and au.email_confirmed_at is not null
    where b.id=new.barbero_id and b.activo=true and b.foto_url is not null
  ) then
    raise exception 'El barbero debe tener cuenta de empleado activa y fotografía.';
  end if;

  select
    greatest(h.hora_inicio,coalesce(bh.hora_inicio,h.hora_inicio)),
    least(h.hora_fin,coalesce(bh.hora_fin,h.hora_fin)),
    (h.cerrado or coalesce(bh.cerrado,false))
  into v_open,v_close,v_closed
  from public.bd_horarios h
  left join public.bd_barbero_horarios bh
    on bh.barbero_id=new.barbero_id
   and bh.dia_semana=extract(dow from new.fecha)::smallint
  where h.dia_semana=extract(dow from new.fecha)::smallint;

  if not found or v_closed or v_open is null or v_close is null
    or v_open>=v_close or new.hora_inicio<v_open or new.hora_fin>v_close then
    raise exception 'El barbero no trabaja en el horario seleccionado.';
  end if;

  if mod(extract(epoch from (new.hora_inicio-v_open))::integer,1800)<>0 then
    raise exception 'Selecciona un horario que inicie en intervalos de 30 minutos.';
  end if;

  return new;
end;
$function$;
