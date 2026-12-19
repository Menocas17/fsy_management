# Enlaces legibles

Plan acordado el 2026-12-19, rama `claude/enlaces-legibles`. Hecho en esa misma rama.

Hoy una compañía se abre como `/companies/3f9c…-uuid?return_to=%2Fparticipants%2F8a1e…-uuid`. La idea es que
se lea como `/companias/12-los-halcones?volver=/companias`.

## Qué se hace

### 1. Compañías y compañías auxiliares con nombre

- **Compañía:** `/companias/12-los-halcones`, con el número y el nombre elegido (o el nombre) en minúsculas y con
  guiones (`Company#to_param`). Se busca solo por el número, que es único (`companies.number`, índice único), y el
  texto se ignora.
  - Como el nombre elegido cambia durante la semana, un enlace con el nombre viejo sigue funcionando y redirige a
    la dirección actual.
- **Compañía auxiliar:** `/companias-auxiliares/alfa`, por su nombre.
- **Direcciones viejas:** un enlace viejo con UUID (notificaciones ya enviadas, favoritos) redirige a la dirección
  nueva.
- **Precedente:** `Room` y `InventoryItem` ya usan su número o código en vez del ID.

### 2. No destapar lo que dirección tiene cerrado

Mientras las compañías están cerradas (`CompanyReveal`), el staff sin acceso total ve «Ya asignada» en vez del
número (`ParticipantsHelper#company_label_for`).

- **El riesgo:** un enlace `/companias/12-…` dibujado para esa persona mostraría el número al pasar el mouse.
- **Lo que hay que hacer:** revisar cada lugar que arma un enlace a una compañía y que solo se dibuje para quien
  puede ver el número.
- **Cómo se asegura:** un test lo verifica.

### 3. `return_to` → `volver`

- **El parámetro:** se renombra a `?volver=`.
- **Su contenido:** lo que lleva dentro también se ve mejor, porque las direcciones de las compañías ya son legibles.
- **Dónde:** `UiHelper#safe_return_to`, `return_here` y los enlaces de las vistas que lo usan.
- **Enlaces viejos:** un enlace con `?return_to=` sigue funcionando.

## Qué no se hace (y por qué)

- **Nombres de personas en la URL** (`/participantes/juan-perez`):
  - Son menores, y la dirección queda en los logs del servidor, en el historial de teléfonos compartidos y en los
    enlaces que se reenvían.
  - Además los nombres se repiten y cambian.
  - Las fichas siguen con su ID.
- **Traducir todas las rutas al español** (`/participants` → `/participantes`):
  - Hay direcciones guardadas en notificaciones ya enviadas (`alerts.link_path`), en el tutorial
    (`config/tutorial.yml`) y en los tests, y habría que mantener redirecciones para todas.
  - Queda para otro cambio, aparte.
