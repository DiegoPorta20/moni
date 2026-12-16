# Moni

App personal para registrar ingresos y gastos. Los movimientos de Interbank (Plin
enviado y recibido, compras con tarjeta, transferencias y retiros) se registran solos
leyendo las notificaciones del celular, y también puedes agregarlos a mano.

## Cómo funciona

```
 App Interbank            Moni (Android)                      Supabase (Postgres)          App Flutter
 ─────────────            ──────────────                      ───────────────────          ───────────
 Notificación  ──────►  MoniNotificationListener                                           Inicio, Movimientos
 "Enviaste S/ 20          guarda solo las de Interbank                                     Análisis, Ajustes
  a Juan con Plin"        en una cola del teléfono                                              ▲
                               │                                                                 │
                               ▼  al abrir la app o tocar Sincronizar                           │
                          interbank_notification_parser ──RPC──► ingest_notification_  ──realtime┘
                          (gasto o ingreso, monto,                transaction
                           persona o comercio)                    - evita duplicados
                                                                  - aplica reglas de categoría
```

1. Interbank manda una notificación cada vez que envías o recibes un Plin (desde
   S/ 1), pagas con tarjeta o haces una transferencia.
2. Con el permiso **Acceso a notificaciones**, Android mantiene vivo el servicio de
   Moni aunque la app esté cerrada. El servicio guarda en el teléfono las
   notificaciones de Interbank y descarta las de otras apps.
3. Cuando abres Moni o tocas **Sincronizar**, la app convierte cada notificación en
   un movimiento (tipo, monto, moneda, persona o comercio) y lo sube a Supabase. El
   id de la notificación evita duplicados y tus reglas asignan la categoría.
4. Lo que el parser no entendió con seguridad (sin nombre, o con frases de gasto e
   ingreso a la vez) aparece en **Por revisar**. Los avisos que no son movimientos
   (códigos, promociones, operaciones rechazadas) se ignoran.
5. Cuando corriges la categoría de un movimiento que llegó solo, puedes marcar
   **Usar siempre esta categoría** y la app crea una regla para los siguientes.

Sin internet no se pierde nada: lo que no se pudo subir queda en la cola del
teléfono hasta la próxima vez.

Antes Moni leía los correos de BCP y Yape con Google Apps Script. Esa ruta ya no se
usa en la app, pero el código sigue en el repo (ver [Correos (desactivado)](#correos-desactivado)).

## Costos (uso personal)

| Pieza | Plan | Costo | Límites relevantes |
|---|---|---|---|
| Supabase | Free | $0 | 500 MB de base de datos (cientos de miles de movimientos). Se pausa tras 7 días sin actividad: abrir la app cuenta como actividad. Sin backups automáticos |
| App en Android | APK instalado directo | $0 | Google Play cuesta $25 una vez, pero no es necesario |

**Total: $0 al mes.** Leer notificaciones solo es posible en Android: en iPhone la app
funciona, pero los movimientos se agregan a mano.

## Estructura

```
Moni/
├── backend/supabase/migrations/
│   ├── 0001_init.sql                  Tablas, seguridad (RLS) y funciones
│   ├── 0002_categories_and_rules.sql  Aplicar reglas a movimientos anteriores
│   └── 0003_notification_source.sql   Función para subir movimientos desde notificaciones
├── ingestion/gmail-apps-script/       Lectura de correos (desactivada, se conserva)
└── moni_mobile/                       App Flutter
    ├── android/.../moni_mobile/
    │   ├── MoniNotificationListener.kt  Captura las notificaciones de Interbank
    │   └── NotificationQueue.kt         Cola local y últimas capturadas
    └── lib/
        ├── core/          Configuración, tema, formato de dinero
        └── features/
            ├── auth/          Inicio de sesión
            ├── categories/    Administrar categorías y reglas
            ├── notifications/ Parser de Interbank, subida a Supabase, pantalla de capturadas
            ├── settings/      Pestaña Ajustes
            ├── shell/         Barra de navegación inferior
            ├── stats/         Pestaña Análisis (gráficos)
            ├── sync/          Botón y tarjeta "Sincronizar"
            └── transactions/  Modelos, repositorio, providers (Riverpod), Inicio y Movimientos
```

## Instalación

### 1. Supabase

1. Crea una cuenta en [supabase.com](https://supabase.com) y un proyecto nuevo.
   Región: **South America (São Paulo)**, la más cercana a Lima.
2. Abre **SQL Editor** y ejecuta, en este orden, el contenido de cada archivo de
   `backend/supabase/migrations/`: `0001_init.sql`, `0002_categories_and_rules.sql` y
   `0003_notification_source.sql`. Si ya habías ejecutado alguno, sigue desde el siguiente.
3. En **Authentication > Users > Add user**, crea tu usuario con correo y contraseña
   y marca *Auto Confirm User*.
4. En **Authentication > Sign In / Providers**, desactiva *Allow new users to sign up*.
   Así nadie más puede crear cuenta en tu proyecto.
5. En **Project Settings > API Keys**, copia la *Project URL* y la *publishable key*.

### 2. App

```powershell
cd moni_mobile
copy config.example.json config.json   # completa SUPABASE_URL y SUPABASE_KEY
flutter run --dart-define-from-file=config.json
```

Para instalarla en tu Android sin la PC:

```powershell
flutter build apk --release --dart-define-from-file=config.json
# El APK queda en build\app\outputs\flutter-apk\app-release.apk
```

`config.json` está en `.gitignore`. La publishable key se puede incluir en la app
porque la protección real la dan las políticas RLS: sin iniciar sesión no se puede
leer nada.

### 3. Notificaciones de Interbank

1. En la app de Interbank, revisa que tengas activas las notificaciones de Plin y las
   alertas de consumo.
2. En Moni: **Ajustes > Interbank > Leer notificaciones** y activa Moni.
   Si Android lo muestra como "Ajuste restringido" (APK instalado fuera de Play Store):
   **Ajustes > Apps > Moni > ⋮ > Permitir ajustes restringidos** y vuelve a intentarlo.
3. Algunos celulares (Xiaomi, Huawei, Samsung con ahorro de batería) cierran servicios en
   segundo plano. Si dejan de llegar movimientos, en **Ajustes > Apps > Moni > Batería**
   elige *Sin restricciones*.

La app tiene cuatro secciones en la barra inferior:

- **Inicio:** balance del mes, aviso de pendientes, estado de Interbank, top gastos y recientes.
- **Movimientos:** lista completa del mes por día, con búsqueda y filtro gastos/ingresos.
- **Análisis:** gráfico por categoría (gastos o ingresos), gasto por día, mayor gasto
  y comparación de los últimos 6 meses.
- **Ajustes:** leer notificaciones, sincronizar, por revisar, notificaciones capturadas,
  categorías y reglas, cerrar sesión.

## Ajustar el parser con notificaciones reales

Las frases de `interbank_notification_parser.dart` se basan en formatos típicos de
alertas bancarias peruanas, **no en notificaciones reales de Interbank**. Para afinarlas:

1. Haz o recibe un Plin, y abre **Ajustes > Notificaciones capturadas**. Ahí ves las
   últimas 40 notificaciones de Interbank y cómo las entendió Moni.
2. Toca una para copiar su texto (tapa números de cuenta) y agrégala como caso en
   `moni_mobile/test/interbank_notification_parser_test.dart`.
3. Ajusta `_incomeRe`, `_expenseRe` o `_ignoreRe` hasta que pase `flutter test`.

Si una notificación no se entendió, no se subió, pero sigue en esa lista. Cuando
corrijas el parser, regístrala a mano.

## Datos de prueba

Para ver la app con contenido antes de recibir notificaciones:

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
  Se aplican solas a los movimientos nuevos. Gana la regla con el texto más largo, y una
  regla solo aplica a movimientos del mismo tipo que su categoría.
- **Aplicar a anteriores:** al crear una regla, o desde el menú de cada regla, la app
  te dice cuántos movimientos ya registrados cambiarían y te pide confirmar.

También puedes crear una regla al corregir un movimiento que llegó solo,
marcando **Usar siempre esta categoría**.

## Seguridad

- **RLS** en todas las tablas: cada usuario solo ve sus datos.
- Moni solo guarda notificaciones de la app de Interbank; las de otras apps se descartan
  sin guardarse. Las capturadas quedan en el teléfono y a Supabase solo se sube el
  movimiento (monto, persona o comercio y el texto de la notificación).
- Ninguna clave está en el código: la app las recibe con `--dart-define`.

## Backups

El plan gratuito no hace backups automáticos. Una vez al mes, en Supabase entra a
**Table Editor > transactions > Export to CSV**.

## Pendiente

- Probar el parser con notificaciones reales de Interbank.
- Presupuestos por categoría y alertas.

## Correos (desactivado)

La app ya no usa esta ruta, pero el código sigue en `ingestion/gmail-apps-script/` y
`moni_mobile/lib/features/sync/email_sync.dart`. Los movimientos que ya llegaron por
correo se conservan. Si tenías el script configurado, puedes borrar sus triggers en
Apps Script (**Activadores**) y revocar su token:
`delete from public.ingest_tokens where label = 'apps-script';`

Para volver a usarla hay que conectar otra vez `email_sync.dart` al botón Sincronizar
(`sync_ui.dart` en el commit `76d924d`) y configurar el script:

1. Genera el token del script en **SQL Editor** (cámbialo por tu correo):
   ```sql
   select public.admin_create_ingest_token('tu@correo.com', 'apps-script');
   ```
   Guarda el resultado. Solo se muestra esta vez, y en la base solo queda su hash.

### Filtro de Gmail

1. Abre un correo real de BCP (una constancia o alerta de consumo) y uno de Yape, y
   anota la dirección del remitente.
2. En Gmail: **Configuración > Filtros > Crear filtro**, en *De* pon los remitentes
   separados por `OR` (por ejemplo `remitente1@... OR remitente2@...`).
3. Acción: **Aplicar la etiqueta** `moni` (créala) y marca **Aplicar también a las
   conversaciones que coinciden** para etiquetar los correos anteriores.

### Google Apps Script

1. Entra a [script.google.com](https://script.google.com) con la misma cuenta de Gmail
   y crea un proyecto llamado *Moni*.
2. Crea dos archivos de script, `Code` y `Parsers`, y pega el contenido de `Code.js` y
   `Parsers.js`.
3. En **Configuración del proyecto**, activa *Mostrar el archivo de manifiesto* y pega
   `appsscript.json`. En **Propiedades del script** agrega:
   - `SUPABASE_URL`: la Project URL
   - `SUPABASE_KEY`: la publishable key
   - `MONI_INGEST_TOKEN`: el token del paso anterior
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

### Parser de correos

Las reglas de `Parsers.js` se basan en formatos típicos de correos bancarios peruanos,
**no en tus correos reales**. Para afinarlas:

1. Copia el asunto y el texto de un correo real (tapa números de cuenta).
2. Agrégalo como caso en `ingestion/gmail-apps-script/test/parsers.test.js`.
3. Ajusta `INCOME_KEYWORDS`, `EXPENSE_KEYWORDS` o `FIELD_LABELS` hasta que pase
   `node --test`, y vuelve a pegar `Parsers.js` en Apps Script.

Los correos con la etiqueta `moni/error` son los primeros que hay que revisar.