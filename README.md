# Moni

App personal para registrar ingresos y gastos. Los movimientos de BCP y Yape se
registran solos leyendo tus correos, y también puedes agregarlos a mano.

## Cómo funciona

```
 Gmail                       Google Apps Script               Supabase (Postgres)            App Flutter
 ─────                       ──────────────────               ───────────────────            ───────────
 Correo BCP / Yape  ──►  Filtro pone etiqueta "moni"
                         Al sincronizar: lee lo     ──RPC──►  ingest_email_transaction  ◄──realtime──  Inicio, Movimientos
                         nuevo y lo convierte en              - valida token                          Análisis, Ajustes
                         movimiento (Parsers.js)              - evita duplicados                      Botón "Sincronizar"
                              ▲                               - aplica reglas de categoría                  │
                              └──────────────────── aplicación web (doPost) ◄───────────────────────────────┘
```

1. **Un filtro de Gmail** marca con la etiqueta `moni` los correos de BCP y Yape.
2. Cuando presionas **Sincronizar** en la app y confirmas, la app llama al **script de
   Google Apps Script** (publicado como aplicación web). El script lee los correos
   nuevos con esa etiqueta desde la última sincronización y extrae tipo (ingreso o
   gasto), monto, moneda y contraparte. Ya no corre solo cada 5 minutos.
3. El script llama a una función de **Supabase** que guarda el movimiento. El id del
   correo evita duplicados, y tus reglas asignan la categoría automáticamente.
4. **La app** muestra el movimiento al instante (Supabase Realtime). Lo que el parser
   no entendió con seguridad aparece en **Por revisar**.
5. Cuando corriges la categoría de un movimiento que llegó por correo, puedes marcar
   **Usar siempre esta categoría** y la app crea una regla para los siguientes.

Los correos que el parser no entiende quedan con la etiqueta `moni/error` en Gmail
para que los veas y ajustes el parser.

## Por qué esta arquitectura

| Opción | Costo | Problema |
|---|---|---|
| **Apps Script + Supabase (elegida)** | $0 | Ninguno relevante para uso personal |
| La app lee Gmail directamente | $0 | Solo sincroniza con la app abierta. Gmail es un permiso "restringido" y Google exige verificación o renovar el acceso seguido |
| Firebase + Cloud Functions | $0–1 | Las funciones programadas requieren el plan Blaze con tarjeta |
| Servidor propio (VPS) | ~$5/mes | Tienes que mantenerlo, actualizarlo y asegurarlo |

Apps Script corre dentro de tu propia cuenta de Google. No hace falta registrar una
app OAuth ni pasar verificación, y tus correos no salen de Google: solo se envían a
Supabase los datos del movimiento (monto, contraparte, asunto), no el cuerpo del correo.

## Costos (uso personal)

| Pieza | Plan | Costo | Límites relevantes |
|---|---|---|---|
| Supabase | Free | $0 | 500 MB de base de datos (cientos de miles de movimientos). Se pausa tras 7 días sin actividad: el script hace un ping diario para evitarlo. Sin backups automáticos |
| Google Apps Script | Cuenta gmail.com | $0 | 90 min/día de triggers. Cada ejecución tarda unos segundos, así que se usa una fracción mínima |
| App en Android | APK instalado directo | $0 | Google Play cuesta $25 una vez, pero no es necesario |
| App en iPhone | Cuenta Apple gratuita | $0 | Hay que reinstalar desde Xcode cada 7 días. Para evitarlo: Apple Developer, $99/año |

**Total: $0 al mes en Android.**

## Estructura

```
Moni/
├── backend/supabase/migrations/
│   ├── 0001_init.sql                  Tablas, seguridad (RLS) y funciones
│   └── 0002_categories_and_rules.sql  Aplicar reglas a movimientos anteriores
├── ingestion/gmail-apps-script/
│   ├── Code.js            Aplicación web (sincronizar), lectura de Gmail y envío a Supabase
│   ├── Parsers.js         Correo → movimiento (sin dependencias de Google)
│   ├── appsscript.json    Manifiesto (zona horaria Lima)
│   └── test/              Tests del parser: node --test
└── moni_mobile/           App Flutter
    └── lib/
        ├── core/          Configuración, tema, formato de dinero
        └── features/
            ├── auth/          Inicio de sesión
            ├── categories/    Administrar categorías y reglas
            ├── settings/      Pestaña Ajustes
            ├── shell/         Barra de navegación inferior
            ├── stats/         Pestaña Análisis (gráficos)
            ├── sync/          Botón "Sincronizar" y llamada al script
            └── transactions/  Modelos, repositorio, providers (Riverpod), Inicio y Movimientos
```

## Instalación

### 1. Supabase

1. Crea una cuenta en [supabase.com](https://supabase.com) y un proyecto nuevo.
   Región: **South America (São Paulo)**, la más cercana a Lima.
2. Abre **SQL Editor** y ejecuta, en este orden, el contenido de cada archivo de
   `backend/supabase/migrations/`: primero `0001_init.sql` y luego
   `0002_categories_and_rules.sql`. Si ya habías ejecutado `0001`, ejecuta solo `0002`.
3. En **Authentication > Users > Add user**, crea tu usuario con correo y contraseña
   y marca *Auto Confirm User*.
4. En **Authentication > Sign In / Providers**, desactiva *Allow new users to sign up*.
   Así nadie más puede crear cuenta en tu proyecto.
5. En **Project Settings > API Keys**, copia la *Project URL* y la *publishable key*.
6. En **SQL Editor**, genera el token del script (cámbialo por tu correo):
   ```sql
   select public.admin_create_ingest_token('tu@correo.com', 'apps-script');
   ```
   Guarda el resultado. Solo se muestra esta vez, y en la base solo queda su hash.

### 2. Filtro de Gmail

1. Abre un correo real de BCP (una constancia o alerta de consumo) y uno de Yape, y
   anota la dirección del remitente.
2. En Gmail: **Configuración > Filtros > Crear filtro**, en *De* pon los remitentes
   separados por `OR` (por ejemplo `remitente1@... OR remitente2@...`).
3. Acción: **Aplicar la etiqueta** `moni` (créala) y marca **Aplicar también a las
   conversaciones que coinciden** para etiquetar los correos anteriores.

### 3. Google Apps Script

1. Entra a [script.google.com](https://script.google.com) con la misma cuenta de Gmail
   y crea un proyecto llamado *Moni*.
2. Crea dos archivos de script, `Code` y `Parsers`, y pega el contenido de `Code.js` y
   `Parsers.js`.
3. En **Configuración del proyecto**, activa *Mostrar el archivo de manifiesto* y pega
   `appsscript.json`. En **Propiedades del script** agrega:
   - `SUPABASE_URL`: la Project URL
   - `SUPABASE_KEY`: la publishable key
   - `MONI_INGEST_TOKEN`: el token del paso 1.6
   - `MONI_ALLOWED_EMAIL`: el correo de tu usuario de Supabase (con el que entras a la app)
4. Elige la función `setup` y presiona **Ejecutar**. Google te pedirá permisos: como
   el script es tuyo, verás "Google no verificó esta app"; entra a *Configuración
   avanzada > Ir a Moni*. `setup` deja solo el ping diario a Supabase y borra el
   trigger de cada 5 minutos si lo tenías.
5. Publica el script para que la app pueda llamarlo: **Implementar > Nueva
   implementación > Tipo: Aplicación web**, *Ejecutar como: Yo* y *Quién tiene
   acceso: Cualquier persona*. Copia la URL que termina en `/exec`.
   La URL sola no basta para sincronizar: el script exige la sesión de Supabase de
   tu usuario (`MONI_ALLOWED_EMAIL`) y rechaza cualquier otra.
6. Opcional: ejecuta `backfill` para importar los últimos 90 días.
7. Revisa **Ejecuciones** para ver cuántos correos se insertaron, duplicaron o fallaron.

Si cambias `Code.js` después, actualiza la implementación existente (**Implementar >
Gestionar implementaciones > Editar > Versión nueva**) para que la URL no cambie.
Si prefieres volver a la lectura automática cada 5 minutos, ejecuta `enableAutoSync`.

Alternativa para editar desde tu PC: [clasp](https://github.com/google/clasp)
(`npm i -g @google/clasp`, `clasp login`, `clasp create`, `clasp push`).

### 4. App

```powershell
cd moni_mobile
copy config.example.json config.json   # completa URL, publishable key y MONI_SYNC_URL
flutter run --dart-define-from-file=config.json
```

`MONI_SYNC_URL` es la URL `/exec` del paso 3.5. Sin ella la app funciona igual, pero
el botón **Sincronizar** te avisará que falta configurarla.

La app tiene cuatro secciones en la barra inferior:

- **Inicio:** balance del mes, aviso de pendientes, sincronización, top gastos y recientes.
- **Movimientos:** lista completa del mes por día, con búsqueda y filtro gastos/ingresos.
- **Análisis:** gráfico por categoría (gastos o ingresos), gasto por día, mayor gasto
  y comparación de los últimos 6 meses.
- **Ajustes:** sincronizar correos, por revisar, categorías y reglas, cerrar sesión.

Para instalarla en tu Android sin la PC:

```powershell
flutter build apk --release --dart-define-from-file=config.json
# El APK queda en build\app\outputs\flutter-apk\app-release.apk
```

`config.json` está en `.gitignore`. La publishable key se puede incluir en la app
porque la protección real la dan las políticas RLS: sin iniciar sesión no se puede
leer nada.

## Yapeos recibidos (notificaciones de Android)

Yape solo manda correo cuando tú yapeas. Los yapeos que recibes llegan como
notificación, así que Moni los lee del celular:

1. En Supabase, ejecuta `backend/supabase/migrations/0003_notification_source.sql`.
2. En la app: **Ajustes > Yapeos recibidos > Leer notificaciones de Yape** y activa Moni.
   Si Android lo muestra como "Ajuste restringido" (APK instalado fuera de Play Store):
   **Ajustes > Apps > Moni > ⋮ > Permitir ajustes restringidos** y vuelve a intentarlo.
3. Desde ahí, cada yapeo recibido se guarda en el teléfono y se sube al abrir la app
   o al sincronizar, como **ingreso**, sin duplicarse.

Solo se guardan las notificaciones de Yape, y solo se suben las de dinero recibido.
El parser está en `moni_mobile/lib/features/notifications/yape_notification_parser.dart`
y sus tests en `moni_mobile/test/yape_notification_parser_test.dart`.

## Ajustar el parser con tus correos reales

Las reglas de `Parsers.js` se basan en formatos típicos de correos bancarios peruanos,
**no en tus correos reales**. Para afinarlas:

1. Copia el asunto y el texto de un correo real (tapa números de cuenta).
2. Agrégalo como caso en `ingestion/gmail-apps-script/test/parsers.test.js`.
3. Ajusta `INCOME_KEYWORDS`, `EXPENSE_KEYWORDS` o `FIELD_LABELS` hasta que pase
   `node --test`, y vuelve a pegar `Parsers.js` en Apps Script.

Los correos con la etiqueta `moni/error` son los primeros que hay que revisar.

## Datos de prueba

Para ver la app con contenido antes de conectar tus correos:

1. Abre `backend/supabase/seed/demo_data.sql` y cambia `tu@correo.com` por el correo
   de tu usuario de Supabase.
2. Ejecútalo en **SQL Editor**. Crea unos 135 movimientos de los últimos 3 meses,
   3 pendientes de revisar y 3 reglas de ejemplo.
3. Para borrarlos, ejecuta `backend/supabase/seed/demo_cleanup.sql`. Solo borra los
   movimientos de prueba; los tuyos no se tocan.

## Categorías y reglas

Desde **Ajustes > Categorías y reglas**:

- **Gastos / Ingresos:** crea, renombra, cambia ícono y color, o elimina categorías.
  Al eliminar una, sus movimientos quedan sin categoría y sus reglas se borran.
- **Reglas:** "si el comercio o la descripción contiene X, usar la categoría Y".
  Se aplican solas a los correos nuevos. Gana la regla con el texto más largo, y una
  regla solo aplica a movimientos del mismo tipo que su categoría.
- **Aplicar a anteriores:** al crear una regla, o desde el menú de cada regla, la app
  te dice cuántos movimientos ya registrados cambiarían y te pide confirmar.

También puedes crear una regla al corregir un movimiento que llegó por correo,
marcando **Usar siempre esta categoría**.

## Seguridad

- **RLS** en todas las tablas: cada usuario solo ve sus datos.
- El script **solo puede insertar** movimientos, no leer. Usa un token propio cuyo
  hash está en `ingest_tokens`, una tabla a la que la app no tiene acceso.
- Para revocar el token del script: `delete from public.ingest_tokens where label = 'apps-script';`
- Ninguna clave está en el código: la app las recibe con `--dart-define` y el script
  las lee de las propiedades del script.

## Backups

El plan gratuito no hace backups automáticos. Una vez al mes, en Supabase entra a
**Table Editor > transactions > Export to CSV**.

## Pendiente

- Probar el parser con correos reales de BCP y Yape.
- Importar el estado de cuenta mensual de BCP para conciliar.
- Presupuestos por categoría y alertas.
