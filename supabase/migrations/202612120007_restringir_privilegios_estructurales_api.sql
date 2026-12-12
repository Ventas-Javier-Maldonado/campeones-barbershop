-- Campeones Barber Shop: los clientes de la API no deben tener privilegios estructurales sobre tablas.
-- TRUNCATE omite RLS; REFERENCES y TRIGGER tampoco son necesarios desde el cliente.
DO $$
DECLARE r record;
BEGIN
  FOR r IN
    SELECT schemaname, tablename
    FROM pg_tables
    WHERE schemaname = 'public'
  LOOP
    EXECUTE format(
      'REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLE %I.%I FROM anon, authenticated',
      r.schemaname,
      r.tablename
    );
  END LOOP;
END
$$;
