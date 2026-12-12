-- Campeones Barber Shop
-- When no barber-specific schedule exists, future appointments are checked
-- against the new business hours instead of being blocked automatically.
create or replace function private.bd_validar_cambio_horario_general()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_day smallint;
  v_today date := (now() at time zone 'America/Mexico_City')::date;
begin
  if tg_op='DELETE' then
    v_day:=old.dia_semana;
    if exists(
      select 1 from public.bd_citas c
      where extract(dow from c.fecha)::smallint=v_day
        and c.fecha>=v_today
        and c.estado in ('pendiente','confirmada')
    ) then
      raise exception 'No puedes eliminar este horario: hay reservaciones futuras pendientes o confirmadas para ese día.';
    end if;
    return old;
  end if;

  if tg_op='UPDATE' then
    if new.dia_semana is distinct from old.dia_semana and exists(
      select 1 from public.bd_citas c
      where extract(dow from c.fecha)::smallint=old.dia_semana
        and c.fecha>=v_today
        and c.estado in ('pendiente','confirmada')
    ) then
      raise exception 'No puedes cambiar el día: existen reservaciones futuras en el día anterior.';
    end if;

    if new.dia_semana is not distinct from old.dia_semana
      and new.hora_inicio is not distinct from old.hora_inicio
      and new.hora_fin is not distinct from old.hora_fin
      and new.cerrado is not distinct from old.cerrado then
      return new;
    end if;
  end if;

  if exists(
    select 1
    from public.bd_citas c
    left join public.bd_barbero_horarios bh
      on bh.barbero_id=c.barbero_id
     and bh.dia_semana=new.dia_semana
    where extract(dow from c.fecha)::smallint=new.dia_semana
      and c.fecha>=v_today
      and c.estado in ('pendiente','confirmada')
      and (
        coalesce(bh.cerrado,false)
        or new.cerrado
        or new.hora_inicio is null
        or new.hora_fin is null
        or c.hora_inicio<greatest(new.hora_inicio,coalesce(bh.hora_inicio,new.hora_inicio))
        or c.hora_fin>least(new.hora_fin,coalesce(bh.hora_fin,new.hora_fin))
      )
  ) then
    raise exception 'No puedes reducir o cerrar este horario: afectaría reservaciones futuras. Reasigna o cancela primero esas citas.';
  end if;

  return new;
end;
$function$;
