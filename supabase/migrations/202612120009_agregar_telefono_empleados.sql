-- Agrega teléfono de contacto al expediente de cada empleado.
ALTER TABLE public.bd_usuarios
ADD COLUMN IF NOT EXISTS telefono text;
