-- Moni: borra los movimientos de prueba creados por demo_data.sql.
-- No toca tus movimientos reales, ni categorías, ni reglas.
-- Si quieres quitar las reglas de ejemplo (NETFLIX, UBER, PLAZA VEA), bórralas
-- desde la app en Categorías y reglas > Reglas.

delete from public.transactions where external_id like 'demo-%';
