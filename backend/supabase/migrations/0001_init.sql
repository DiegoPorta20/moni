-- Moni: esquema inicial.
-- Ejecutar una sola vez en Supabase > SQL Editor.

-- ---------------------------------------------------------------------------
-- Tipos
-- ---------------------------------------------------------------------------
create type public.tx_type as enum ('income', 'expense');
create type public.tx_source as enum ('manual', 'email');
create type public.tx_status as enum ('confirmed', 'review');

-- ---------------------------------------------------------------------------
-- Categorías
-- ---------------------------------------------------------------------------
create table public.categories (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name        text not null check (char_length(name) between 1 and 40),
  type        public.tx_type not null,
  icon        text not null default 'label',
  color       bigint not null default 4284513675, -- ARGB, 0xFF607D8B
  created_at  timestamptz not null default now(),
  unique (user_id, type, name)
);

-- ---------------------------------------------------------------------------
-- Movimientos
-- ---------------------------------------------------------------------------
create table public.transactions (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null default auth.uid() references auth.users (id) on delete cascade,
  type          public.tx_type not null,
  amount        numeric(14, 2) not null check (amount > 0),
  currency      text not null default 'PEN' check (currency in ('PEN', 'USD')),
  occurred_at   timestamptz not null default now(),
  description   text not null default '' check (char_length(description) <= 200),
  counterparty  text check (char_length(counterparty) <= 120),
  category_id   uuid references public.categories (id) on delete set null,
  source        public.tx_source not null default 'manual',
  status        public.tx_status not null default 'confirmed',
  -- Para correos: id del mensaje de Gmail. Evita duplicados si el script reenvía.
  external_id   text,
  raw_subject   text,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (user_id, source, external_id)
);

create index transactions_user_date_idx on public.transactions (user_id, occurred_at desc);

create function public.touch_updated_at() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end $$;

create trigger transactions_touch before update on public.transactions
for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------------
-- Reglas de categorización automática.
-- Si la descripción o contraparte contiene `pattern` (sin distinguir mayúsculas),
-- se asigna `category_id`. Gana el patrón más largo.
-- ---------------------------------------------------------------------------
create table public.category_rules (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null default auth.uid() references auth.users (id) on delete cascade,
  pattern      text not null check (char_length(pattern) between 2 and 80),
  category_id  uuid not null references public.categories (id) on delete cascade,
  created_at   timestamptz not null default now(),
  unique (user_id, pattern)
);

-- ---------------------------------------------------------------------------
-- Tokens de ingesta (para el script de Gmail). Solo se guarda el hash.
-- La app no tiene acceso a esta tabla.
-- ---------------------------------------------------------------------------
create table public.ingest_tokens (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references auth.users (id) on delete cascade,
  token_hash    text not null unique,
  label         text not null,
  created_at    timestamptz not null default now(),
  last_used_at  timestamptz
);

-- ---------------------------------------------------------------------------
-- Row Level Security: cada usuario solo ve y modifica lo suyo.
-- ---------------------------------------------------------------------------
alter table public.categories      enable row level security;
alter table public.transactions    enable row level security;
alter table public.category_rules  enable row level security;
alter table public.ingest_tokens   enable row level security; -- sin políticas = sin acceso

-- Permisos explícitos (RLS sigue filtrando por usuario).
grant select, insert, update, delete
  on public.categories, public.transactions, public.category_rules to authenticated;
revoke all on public.ingest_tokens from anon, authenticated;

create policy "own categories" on public.categories
  for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy "own transactions" on public.transactions
  for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy "own rules" on public.category_rules
  for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- La categoría asignada debe ser del mismo usuario.
create function public.check_category_owner() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.category_id is not null and not exists (
    select 1 from public.categories c
    where c.id = new.category_id and c.user_id = new.user_id
  ) then
    raise exception 'category does not belong to user';
  end if;
  return new;
end $$;

create trigger transactions_category_owner before insert or update of category_id, user_id
on public.transactions for each row execute function public.check_category_owner();

create trigger rules_category_owner before insert or update of category_id, user_id
on public.category_rules for each row execute function public.check_category_owner();

-- ---------------------------------------------------------------------------
-- Categorías por defecto (idempotente). La app la llama al iniciar sesión.
-- ---------------------------------------------------------------------------
create function public.ensure_default_categories() returns void
language sql security invoker set search_path = '' as $$
  insert into public.categories (name, type, icon, color) values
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
  on conflict (user_id, type, name) do nothing;
$$;

grant execute on function public.ensure_default_categories() to authenticated;

-- ---------------------------------------------------------------------------
-- Ingesta desde el script de Gmail.
-- Se llama con la anon key + un token propio. Solo puede INSERTAR movimientos
-- del dueño del token; no puede leer nada.
-- ---------------------------------------------------------------------------
create function public.ingest_email_transaction(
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
  v_text      text;
begin
  select t.user_id into v_user
  from public.ingest_tokens t
  where t.token_hash = encode(sha256(convert_to(p_token, 'UTF8')), 'hex');

  if v_user is null then
    raise exception 'invalid token' using errcode = '28000';
  end if;

  update public.ingest_tokens set last_used_at = now()
  where token_hash = encode(sha256(convert_to(p_token, 'UTF8')), 'hex');

  v_text := lower(coalesce(p_description, '') || ' ' || coalesce(p_counterparty, ''));

  select r.category_id into v_category
  from public.category_rules r
  join public.categories c on c.id = r.category_id
  where r.user_id = v_user
    and c.type = p_type
    and v_text like '%' || lower(r.pattern) || '%'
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

revoke all on function public.ingest_email_transaction(
  text, text, public.tx_type, numeric, text, timestamptz, text, text, public.tx_status, text
) from public;
grant execute on function public.ingest_email_transaction(
  text, text, public.tx_type, numeric, text, timestamptz, text, text, public.tx_status, text
) to anon;

-- Ping diario del script para que el proyecto gratuito no se pause por inactividad.
create function public.moni_ping() returns timestamptz
language sql security invoker set search_path = '' as $$ select now() $$;
grant execute on function public.moni_ping() to anon;

-- ---------------------------------------------------------------------------
-- Crear un token de ingesta. Solo se puede ejecutar desde el SQL Editor.
-- Devuelve el token en texto plano UNA vez; guárdalo en el script.
--   select public.admin_create_ingest_token('tu@correo.com', 'apps-script');
-- ---------------------------------------------------------------------------
create function public.admin_create_ingest_token(p_email text, p_label text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  v_user   uuid;
  v_token  text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
begin
  select id into v_user from auth.users where email = p_email;
  if v_user is null then
    raise exception 'user % not found', p_email;
  end if;
  insert into public.ingest_tokens (user_id, token_hash, label)
  values (v_user, encode(sha256(convert_to(v_token, 'UTF8')), 'hex'), p_label);
  return v_token;
end $$;

revoke all on function public.admin_create_ingest_token(text, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Realtime: la app se actualiza sola cuando entra un movimiento por correo.
-- ---------------------------------------------------------------------------
alter publication supabase_realtime add table public.transactions;
