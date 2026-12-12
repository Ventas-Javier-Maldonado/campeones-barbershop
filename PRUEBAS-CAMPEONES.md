# Campeones Barber Shop — Plan de pruebas

**Estado actual:** pendiente de pruebas funcionales con usuarios y datos reales. La sintaxis del código y las reglas de base de datos ya fueron auditadas; todavía no se ha hecho una prueba integral desde navegador.

## Preparación necesaria

- [ ] Activar la cuenta propietaria autorizada.
- [ ] Confirmar que el enlace de autenticación regresa a `admin.html`.
- [ ] Invitar a los barberos y esperar que confirmen sus cuentas.
- [ ] Registrar nombre y fotografía real de cada barbero.
- [ ] Confirmar nombres, descripciones, duraciones y precios de los servicios; actualmente los precios están pendientes.
- [ ] Revisar que las fotografías de galería y promociones sean material autorizado de Campeones; reemplazar las imágenes de muestra si corresponde.
- [ ] Configurar horario general del negocio.
- [ ] Configurar horarios individuales solo para los barberos que tengan jornadas distintas; si no se configura uno, se utiliza el horario general del negocio.
- [ ] Registrar los sillones y asignarlos desde el encargado.
- [ ] Registrar productos, costos, precios y existencias iniciales.
- [ ] Configurar los números que recibirán avisos de WhatsApp.
- [ ] Configurar las credenciales de WhatsApp Business Cloud API y aprobar la plantilla `campeones_new_booking`.
- [ ] Publicar la rama de pruebas y verificar que cargue por HTTPS.

## Dispositivos de prueba

- **PC:** propietario o encargado; administración, calendario, inventario y reportes.
- **Celular 1:** empleado/barbero; QR de asistencia y consulta del sillón asignado.
- **Celular 2:** cliente; menú público y reservación.

## Pruebas funcionales

### 1. Acceso y empleados
- [ ] El propietario inicia sesión.
- [ ] El propietario invita a un empleado.
- [ ] El empleado confirma su correo y puede iniciar sesión.
- [ ] El código de empleado aparece correctamente.
- [ ] Solo el propietario puede invitar o desactivar administradores.
- [ ] La cuenta propietaria no se puede desactivar ni cambiar de rol.
- [ ] Un administrador no puede elevarse a propietario, invitar a otro administrador ni desactivar otra cuenta administradora.
- [ ] Un empleado inactivo no aparece como barbero reservable.
- [ ] El barbero solo ve sus propias citas y sus ventas; no ve teléfonos ni correos de clientes.
- [ ] Recepción ve el calendario completo, puede actualizar estado y reasignar barbero, pero no administra usuarios ni configuración.

### 2. QR de asistencia
- [ ] El QR impreso abre la pantalla de asistencia.
- [ ] El empleado inicia sesión y registra entrada.
- [ ] Se guardan empleado, código, fecha y hora local.
- [ ] Al salir, el empleado vuelve a escanear, inicia sesión y registra salida.
- [ ] Un escaneo repetido dentro del periodo de protección no duplica el movimiento.
- [ ] Una entrada abierta de un día anterior exige corrección del encargado.
- [ ] La corrección guarda hora real, motivo, usuario y fecha de corrección.

### 3. Sillones
- [ ] El encargado registra los sillones.
- [ ] Asigna un sillón a un barbero.
- [ ] El barbero ve su sillón al registrar entrada con el QR.
- [ ] Reasignar un sillón cierra la asignación anterior.
- [ ] El encargado libera el sillón al terminar el turno.
- [ ] El historial conserva quién asignó y quién liberó cada sillón.
- [ ] No se asigna un sillón inactivo ni un barbero sin cuenta confirmada.

### 4. Reservaciones
- [ ] El cliente selecciona un servicio y captura sus datos.
- [ ] Aparecen fotografías y nombres de barberos activos.
- [ ] Al elegir un barbero, solo aparecen sus horarios disponibles.
- [ ] Si el barbero no tiene horario individual, hereda el horario general del negocio.
- [ ] Si tiene horario individual, los horarios respetan la intersección del horario del negocio y el del barbero.
- [ ] «Cualquier barbero» asigna automáticamente uno que esté libre.
- [ ] Una cita pendiente o confirmada bloquea el horario.
- [ ] Dos solicitudes simultáneas no reservan el mismo horario del barbero.
- [ ] Un horario ocupado o pasado es rechazado por el servidor.
- [ ] Cancelar una cita libera el horario.
- [ ] La cita aparece en el calendario con cliente, servicio, fecha, hora y barbero.

### 5. Avisos de WhatsApp
- [ ] El aviso llega a cada número configurado.
- [ ] Incluye nombre, teléfono, correo, servicio, fecha, hora y barbero.
- [ ] Incluye la fotografía del barbero.
- [ ] Una cita cancelada no puede reenviar un aviso como si siguiera vigente.
- [ ] Un aviso con error puede reintentarse si la reservación sigue activa.

### 6. Inventario y ventas
- [ ] El encargado registra un producto y su existencia inicial.
- [ ] Se registran entradas, salidas, mermas y ajustes.
- [ ] Una venta descuenta existencias automáticamente.
- [ ] No se permite vender más unidades de las disponibles.
- [ ] Dos ventas simultáneas no generan existencias negativas.
- [ ] El historial identifica producto, movimiento, cantidad y empleado.
- [ ] El personal de venta ve precio y existencia, pero no costo ni stock mínimo.

### 7. Revisión final
- [ ] El diseño original se conserva en PC y móvil.
- [ ] Se prueban los flujos en PC y en ambos celulares.
- [ ] Se revisan permisos de propietario, encargado, barbero y recepcionista.
- [ ] Se verifica que los datos internos y las claves privadas no sean accesibles desde el menú público.
- [ ] Se confirma que anon y authenticated no tengan privilegios TRUNCATE, REFERENCES ni TRIGGER sobre tablas públicas.
- [ ] Se confirma que anon no pueda consumir secuencias internas.
