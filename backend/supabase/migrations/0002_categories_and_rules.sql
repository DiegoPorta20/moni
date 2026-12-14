-- Moni: gestión de categorías y reglas desde la app.
-- Ejecutar en Supabase > SQL Editor después de 0001_init.sql.

-- ---------------------------------------------------------------------------
-- ¿El texto de un movimiento coincide con el patrón de una regla?
-- Sin distinguir mayúsculas. Usa strpos para que %, _ no actúen como comodines.
-- ---------------------------------------------------------------------------
create or replace function public.rule_matches(p_description text, p_counterparty text, p_pattern text)
returns boolean
language sql immutable set search_path = '' as $$
  select strpos(
    lower(coalesce(p_description, '') || ' ' || coalesce(p_counterparty, '')),
    lower(p_pattern)
  ) > 0
$$;

-- ---------------------------------------------------------------------------
-- Las categorías por defecto solo se crean si el usuario no tiene ninguna.
-- Antes se recreaban al borrarlas o renombrarlas.
-- ---------------------------------------------------------------------------
create or replace function public.ensure_default_categories() returns void
language sql security invoker set search_path = '' as $$
  insert into public.categories (name, type, icon, color)
  select v.name, v.type::public.tx_type, v.icon, v.color
  from (values
    ('Comida',          'expense', 'restaurant',      4294940672),
    ('Supermercado',    'expense', 'shopping_cart',   4283215696),
    ('Transporte',      'expense', 'directions_car',  4280391411),
    ('Servicios',       'expense', 'bolt',            4294951175),
    ('Vivienda',        'expense', 'home',            4286141768),
    ('Salud',           'expense', 'favorite',        4294198070),
    ('Entretenimiento', 'expense', 'movie',           4288423856),
    ('Suscripciones',   'expense', 'subscriptions',   4282339765),
    ('Compras',         'expense', 'shopping_bag',    4294924066),
    ('Transferencias',  'expense', 'swap_horiz',      4284513675),
    ('Otros gastos',    'expense', 'more_horiz',      4288585374),
    ('Sueldo',          'income',  'work',            4283215696),
    ('Transferencias',  'income',  'swap_horiz',      4280391411),
    ('Otros ingresos',  'income',  'more_horiz',      4288585374)
  ) as v(name, type, icon, color)
  where not exists (
    select 1 from public.categories c where c.user_id = (select auth.uid())
  )
  on conflict (user_id, type, name) do nothing;
$$;

-- ---------------------------------------------------------------------------
-- Aplicar una regla a los movimientos ya registrados.
-- Con p_dry_run = true solo cuenta cuántos cambiarían.
-- Solo toca movimientos del mismo tipo que la categoría de la regla.
-- security invoker: RLS garantiza que regla y movimientos sean del usuario.
-- ---------------------------------------------------------------------------
create or replace function public.apply_category_rule(p_rule_id uuid, p_dry_run boolean default false)
returns integer
language plpgsql security invoker set search_path = '' as $$
declare
  v_count integer;
begin
  if p_dry_run then
    select count(*) into v_count
    from public.transactions t
    join public.category_rules r on r.id = p_rule_id
    join public.categories c on c.id = r.category_id
    where t.type = c.type
      and t.category_id is distinct from r.category_id
      and public.rule_matches(t.description, t.counterparty, r.pattern);
    return v_count;
  end if;

  update public.transactions t
  set category_id = r.category_id
  from public.category_rules r
  join public.categories c on c.id = r.category_id
  where r.id = p_rule_id
    and t.type = c.type
    and t.category_id is distinct from r.category_id
    and public.rule_matches(t.description, t.counterparty, r.pattern);
  get diagnostics v_count = row_count;
  return v_count;
end $$;

revoke all on function public.apply_category_rule(uuid, boolean) from public, anon;
grant execute on function public.apply_category_rule(uuid, boolean) to authenticated;

-- ---------------------------------------------------------------------------
-- La ingesta por correo usa la misma lógica de coincidencia.
-- ---------------------------------------------------------------------------
create or replace function public.ingest_email_transaction(
  p_token         text,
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
language plpgsql security definer set search_path = '' as $$
declare
  v_user      uuid;
  v_category  uuid;
  v_id        uuid;
  v_hash      text := encode(sha256(convert_to(p_token, 'UTF8')), 'hex');
begin
  update public.ingest_tokens set last_used_at = now()
  where token_hash = v_hash
  returning user_id into v_user;

  if v_user is null then
    raise exception 'invalid token' using errcode = '28000';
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
    v_category, 'email', p_status, p_external_id, left(p_raw_subject, 300)
  )
  on conflict (user_id, source, external_id) do nothing
  returning id into v_id;

  return jsonb_build_object('inserted', v_id is not null, 'id', v_id);
end $$;
