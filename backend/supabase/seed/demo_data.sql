-- Moni: datos de prueba para ver la app con contenido.
--
-- Uso: en Supabase > SQL Editor, cambia el correo de abajo por el de tu usuario
-- y ejecuta todo el archivo. Se puede ejecutar varias veces: cada vez reemplaza
-- los datos de prueba anteriores (los tuyos no se tocan).
--
-- Genera unos 3 meses de movimientos (el actual y los 2 anteriores), con fechas
-- relativas a hoy. Todos quedan marcados con external_id 'demo-...'.
-- Para borrarlos: demo_cleanup.sql.

do $$
declare
  v_email  text := 'diegportanana20@gmail.com';   -- <-- CAMBIA ESTO
  v_user   uuid;
  v_start  timestamptz;
  v_day    timestamptz;
  v_count  integer;
  people   text[] := array['Juan Pérez', 'María López', 'Luis Ramos', 'Ana Gutiérrez', 'Mamá'];
  food     text[] := array['TAMBO', 'KFC', 'BEMBOS', 'STARBUCKS', 'PARDOS CHICKEN', 'Menú Doña Juana'];
  markets  text[] := array['PLAZA VEA', 'TOTTUS', 'METRO', 'WONG'];
  rides    text[] := array['UBER *TRIP', 'CABIFY', 'DIDI'];
begin
  select id into v_user from auth.users where email = v_email;
  if v_user is null then
    raise exception 'No existe el usuario %. Cambia v_email al inicio del archivo.', v_email;
  end if;

  -- Actuar como ese usuario para crear sus categorías por defecto si no las tiene.
  perform set_config('request.jwt.claim.sub', v_user::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
  perform public.ensure_default_categories();

  -- Mismos datos en cada ejecución.
  perform setseed(0.42);

  delete from public.transactions where user_id = v_user and external_id like 'demo-%';

  create temp table demo_tx (
    type text, amount numeric, currency text, at timestamptz,
    description text, counterparty text, category text, source text, status text
  ) on commit drop;

  for m in 0..2 loop
    v_start := date_trunc('month', now()) - make_interval(months => m);

    -- Movimientos fijos de cada mes: (día, hora, tipo, monto, moneda, descripción, contraparte, categoría, fuente)
    insert into demo_tx
    select f.type, f.amount, f.currency,
           v_start + make_interval(days => f.day - 1, hours => f.hour, mins => (random() * 59)::int),
           f.description, f.counterparty, f.category, f.source, 'confirmed'
    from (values
      ( 1,  9, 'income',  4500.00, 'PEN', 'Sueldo',           'EMPRESA SAC',  'Sueldo',          'email'),
      ( 2, 10, 'expense', 1200.00, 'PEN', 'Alquiler',         'Sra. Rosa',    'Vivienda',        'manual'),
      ( 5,  8, 'expense',   99.90, 'PEN', 'Internet y móvil', 'MOVISTAR',     'Servicios',       'email'),
      ( 8, 12, 'expense',    9.99, 'USD', 'NETFLIX.COM',      'NETFLIX.COM',  'Suscripciones',   'email'),
      (10, 20, 'expense',   19.90, 'PEN', 'Spotify',          'SPOTIFY',      'Suscripciones',   'email'),
      (12,  9, 'expense',   95.40, 'PEN', 'Luz',              'LUZ DEL SUR',  'Servicios',       'email'),
      (14,  9, 'expense',   42.10, 'PEN', 'Agua',             'SEDAPAL',      'Servicios',       'email'),
      (15,  7, 'expense',  119.00, 'PEN', 'Gimnasio',         'SMART FIT',    'Salud',           'email'),
      (20, 18, 'income',   350.00, 'PEN', 'Freelance diseño', 'Carlos Mendoza', 'Otros ingresos', 'email'),
      (22, 21, 'expense',   64.00, 'PEN', 'Cine',             'CINEPLANET',   'Entretenimiento', 'email'),
      (25, 13, 'expense',  189.90, 'PEN', 'Zapatillas',       'FALABELLA',    'Compras',         'email')
    ) as f(day, hour, type, amount, currency, description, counterparty, category, source);

    -- Movimientos variables, día por día.
    for d in 0..27 loop
      v_day := v_start + make_interval(days => d);

      if random() < 0.7 then  -- comida
        insert into demo_tx values ('expense', round((12 + random() * 33)::numeric, 1), 'PEN',
          v_day + make_interval(hours => 12 + (random() * 9)::int, mins => (random() * 59)::int),
          '', food[1 + floor(random() * array_length(food, 1))::int], 'Comida',
          case when random() < 0.85 then 'email' else 'manual' end, 'confirmed');
      end if;

      if d % 7 = 2 then  -- supermercado semanal
        insert into demo_tx values ('expense', round((120 + random() * 160)::numeric, 2), 'PEN',
          v_day + make_interval(hours => 17, mins => (random() * 59)::int),
          '', markets[1 + floor(random() * array_length(markets, 1))::int], 'Supermercado', 'email', 'confirmed');
      end if;

      if random() < 0.4 then  -- taxi
        insert into demo_tx values ('expense', round((8 + random() * 17)::numeric, 1), 'PEN',
          v_day + make_interval(hours => 7 + (random() * 14)::int, mins => (random() * 59)::int),
          '', rides[1 + floor(random() * array_length(rides, 1))::int], 'Transporte', 'email', 'confirmed');
      end if;

      if random() < 0.12 then  -- yapeo recibido
        insert into demo_tx values ('income', (10 * (2 + floor(random() * 14)))::numeric, 'PEN',
          v_day + make_interval(hours => 10 + (random() * 11)::int, mins => (random() * 59)::int),
          '', people[1 + floor(random() * array_length(people, 1))::int], 'Transferencias', 'email', 'confirmed');
      end if;

      if random() < 0.15 then  -- yapeo enviado
        insert into demo_tx values ('expense', (5 * (2 + floor(random() * 15)))::numeric, 'PEN',
          v_day + make_interval(hours => 10 + (random() * 11)::int, mins => (random() * 59)::int),
          '', people[1 + floor(random() * array_length(people, 1))::int], 'Transferencias', 'email', 'confirmed');
      end if;
    end loop;
  end loop;

  -- Pendientes de revisar (sin categoría), en los últimos días.
  insert into demo_tx values
    ('income',  500.00, 'PEN', now() - interval '1 day 3 hours', 'Transferencia recibida', null, null, 'email', 'review'),
    ('expense',  73.50, 'PEN', now() - interval '2 days 5 hours', 'Constancia de pago', null, null, 'email', 'review'),
    ('expense',  28.00, 'PEN', now() - interval '4 hours', 'IZI*COMERCIO', 'IZI*COMERCIO', null, 'email', 'review');

  insert into public.transactions (
    user_id, type, amount, currency, occurred_at, description, counterparty,
    category_id, source, status, external_id, raw_subject
  )
  select
    v_user, t.type::public.tx_type, t.amount, t.currency, t.at,
    t.description, t.counterparty, c.id, t.source::public.tx_source,
    t.status::public.tx_status, 'demo-' || gen_random_uuid(),
    case
      when t.source <> 'email' then null
      when t.status = 'review' then t.description
      when t.category = 'Transferencias' and t.type = 'income'
        then t.counterparty || ' te yapeó S/ ' || to_char(t.amount, 'FM999990.00')
      when t.category = 'Transferencias' then 'Constancia de Yapeo'
      when t.type = 'income' then 'Transferencia recibida'
      else 'Realizaste un consumo con tu Tarjeta BCP'
    end
  from demo_tx t
  left join public.categories c
    on c.user_id = v_user and c.name = t.category and c.type = t.type::public.tx_type
  where t.at <= now();

  get diagnostics v_count = row_count;

  -- Reglas de ejemplo (no reemplaza las que ya tengas con el mismo texto).
  insert into public.category_rules (user_id, pattern, category_id)
  select v_user, r.pattern, c.id
  from (values ('NETFLIX', 'Suscripciones'), ('UBER', 'Transporte'), ('PLAZA VEA', 'Supermercado')) r(pattern, category)
  join public.categories c on c.user_id = v_user and c.name = r.category and c.type = 'expense'
  on conflict (user_id, pattern) do nothing;

  raise notice 'Listo: % movimientos de prueba para %', v_count, v_email;
end $$;
