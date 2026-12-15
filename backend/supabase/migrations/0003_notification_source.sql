-- Moni 0003: yapeos recibidos leídos de las notificaciones de Android.
--
-- Yape solo manda correo cuando TÚ yapeas. Los yapeos que recibes llegan como
-- notificación al celular: la app Android las lee y las sube con esta función.
-- Ejecutar una vez en SQL Editor, después de 0001 y 0002.

alter type public.tx_source add value if not exists 'notification';

-- Igual que ingest_email_transaction, pero la llama la app con la sesión del
-- usuario (no con el token del script). Aplica las reglas de categoría y evita
-- duplicados con el id de la notificación.
create or replace function public.ingest_notification_transaction(
  p_external_id   text,
  p_type          public.tx_type,
  p_amount        numeric,
  p_currency      text,
  p_occurred_at   timestamptz,
  p_description   text,
  p_counterparty  text,
  p_status        public.tx_status,
  p_raw_subject   text
) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare
  v_user      uuid := auth.uid();
  v_category  uuid;
  v_id        uuid;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_external_id is null or char_length(p_external_id) = 0 then
    raise exception 'missing external id';
  end if;

  select r.category_id into v_category
  from public.category_rules r
  join public.categories c on c.id = r.category_id
  where r.user_id = v_user
    and c.type = p_type
    and public.rule_matches(p_description, p_counterparty, r.pattern)
  order by char_length(r.pattern) desc
  limit 1;

  insert into public.transactions (
    user_id, type, amount, currency, occurred_at, description, counterparty,
    category_id, source, status, external_id, raw_subject
  ) values (
    v_user, p_type, p_amount, upper(p_currency), p_occurred_at,
    left(coalesce(p_description, ''), 200), left(p_counterparty, 120),
    v_category, 'notification', p_status, left(p_external_id, 200), left(p_raw_subject, 300)
  )
  on conflict (user_id, source, external_id) do nothing
  returning id into v_id;

  return jsonb_build_object('inserted', v_id is not null, 'id', v_id);
end $$;

revoke all on function public.ingest_notification_transaction(
  text, public.tx_type, numeric, text, timestamptz, text, text, public.tx_status, text
) from public, anon;
grant execute on function public.ingest_notification_transaction(
  text, public.tx_type, numeric, text, timestamptz, text, text, public.tx_status, text
) to authenticated;
