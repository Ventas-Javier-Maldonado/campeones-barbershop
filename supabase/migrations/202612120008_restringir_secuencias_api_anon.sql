-- Campeones Barber Shop: los visitantes anónimos no deben consumir secuencias internas.
REVOKE USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public FROM anon;
