# Plan: mensajes de voz por grupos («Radio»)

Estado: **propuesta**, sin empezar. Escrito el 30/11/2026.

## 1. Qué es y qué no

Un walkie-talkie dentro de la PWA: se mantiene presionado un botón, se habla y, al soltarlo, el audio llega al
grupo elegido (todos, ciertos roles, personas sueltas o «mi rama» / «mi compañía»).

| | En la PWA |
|---|---|
| Grabar y enviar con un botón | Sí (`MediaRecorder`, iPhone desde iOS 14.3, Android sin problema) |
| Aviso push al recibirlo | Sí, el mismo push de las alertas (en iPhone solo con la app instalada en la pantalla de inicio) |
| Que suene solo **con la app abierta en pantalla** | Sí, con el «Modo radio» encendido (sección 5) |
| Que suene solo con el teléfono bloqueado o la app cerrada | **No.** Una página web no reproduce audio en segundo plano, y menos en iPhone. Se toca la notificación y se escucha, como un audio de WhatsApp |
| Voz en vivo (hablar y escuchar a la vez) | **No en esta etapa.** Pide WebRTC con un servidor de medios (SFU) y TURN, que no caben en el servidor actual |

Lo que no se puede en web es justo lo que daría una app nativa.

## 2. Cómo se usa

- **Botón «Radio»** en la barra inferior del teléfono (o dentro de «Más», según quién) y en el menú lateral, «Seguimiento › Radio».
- La página `/radio` muestra los mensajes recibidos, el más nuevo arriba: quién habló, a qué grupo, cuánto dura, y si ya lo escuchaste. Se reproducen ahí mismo.
- Abajo, un **botón grande para mantener presionado** (con toque y con mouse). Arriba de él, el grupo al que va, que recuerda el último elegido. Al soltar se envía; deslizar el dedo fuera del botón cancela (como WhatsApp).
- Límite de **60 s** por mensaje, con una cuenta regresiva visible en los últimos 10 s.
- El primer uso pide permiso del micrófono. Si se niega, la página explica cómo darlo en iPhone y en Android.

## 3. Quién habla con quién

Se sigue la cadena de mando que ya usan las asignaciones (`Authorization#can_assign_to?`):

| Quien envía | Puede mandar a |
|---|---|
| Acceso total (superadmin, director, coordinador y quien lo tenga a mano) | Todos, cualquier rol, cualquier persona |
| Director de logística | Su comité, la dirección, los coordinadores y personas sueltas del staff |
| Coordinador auxiliar / consejero asistente | Su rama (sus consejeros), los coordinadores y la dirección |
| Consejero | Su compañero(a), su coordinador auxiliar y los coordinadores |
| Logística | Su área y el director de logística |
| Joven | **Nadie.** Tampoco los reciben (decisión abierta, sección 9) |

Los grupos se calculan con los scopes que ya existen (`Participant.auxiliar_scope`, `counselor_scope`, el área de logística) y se validan **en el servidor**, nunca solo en el formulario.

## 4. Datos

Se reutiliza `Alert` para todo lo que ya resuelve (público, campanita, push, recuento de no leídos) y se agrega
solo lo que es del audio:

- **`VoiceMessage`**: `sender` (Participant), `alert_id` (la alerta que la anuncia), `duration_ms`, `has_one_attached :audio`, `group_label` (lo que se mostró al elegir, p. ej. «Rama de Ana López»), timestamps.
- **`Alert` con `source: :radio`** (nuevo valor del enum, sin cambiar los existentes): lleva el público (`audience`, `target_roles`, `recipient_ids`, el mismo mecanismo de «Personas específicas») y `link_path` a `/radio#mensaje-<id>`. Así el push, la campanita, «Limpiar todo» y los permisos de lectura (`Alert.visible_to`) salen gratis. Título: «🎙️ Ana López · 0:12».
- **`VoiceMessageListen`** (`voice_message_id`, `user_id`, `listened_at`, índice único): «escuchado» por persona, y para quien envió, «lo escucharon 5 de 8».
- **Historial:** no se registra cada mensaje (sería ruido de cientos al día); sí borrarlos a mano y el borrado automático.

## 5. Grabar, subir, avisar, reproducir

1. **Grabar** (`radio_recorder_controller.js`): `getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true } })` y `MediaRecorder`. Formato preferido **`audio/mp4` (AAC)**: Safari solo graba ese, y Chrome lo graba desde la versión 126. Si el navegador no puede, `audio/webm;codecs=opus`. A 32 kbps, 60 s pesan ~240 KB.
2. **Subir** directo a R2 como las fotos y los manuales: `DirectUploadsController` acepta además `audio/mp4`, `audio/webm` y `audio/mpeg` hasta **2 MB**, solo de quien puede mandar al menos a un grupo. Después un POST a `/radio` con el `signed_id`, el grupo y la duración.
3. **Avisar**: `RadioMessagesController#create` crea `VoiceMessage` + su `Alert` en una transacción. El `after_create_commit` de `Alert` ya manda el push (`PushNotificationJob`) y la señal compartida `alerts` a las campanitas abiertas, **una sola transmisión para todos**, como manda la regla de Notificaciones.
4. **Reproducir**:
   - Página abierta: la señal compartida le avisa; pide sus mensajes nuevos con un fetch (no se transmite el audio por Action Cable).
   - **Modo radio** (interruptor en `/radio`): al encenderlo, con un toque del usuario, se desbloquea el audio (`AudioContext`/primer `play()`), se pide `navigator.wakeLock` para que la pantalla no se apague, y cada mensaje nuevo **suena solo** en orden, uno tras otro, con un tono corto antes. Al salir de la página o bloquear el teléfono se apaga, y la página lo dice.
   - `MediaSession` para que los controles de audio del teléfono muestren quién habla.
   - Con R2 público, el audio sale directo del bucket (`ApplicationHelper#storage_url`); hay que agregar `audio/*` a la regla CORS del bucket si se reproduce con Web Audio.
5. **Compatibilidad de reproducción:** un `.webm` grabado en Android **no** se reproduce en iPhone viejos. Opciones, en orden de preferencia:
   a. Grabar en `audio/mp4` en todos los que puedan (la gran mayoría hoy) y, si uno graba en webm, avisarle que actualice Chrome.
   b. Pasar los webm a AAC en un job con `ffmpeg` en la cola `images` (limitado como las fotos). Solo si (a) no alcanza: en Render (0.1 CPU) cuesta; en el droplet no.

## 6. Retención y privacidad

- Los audios se **borran solos a los 7 días** (job diario `RadioCleanupJob`, configurable en `AppSetting`), y todos al cerrar el evento.
- Quien envió puede borrar el suyo en los primeros 2 minutos; acceso total, cualquiera.
- El audio se pide con URL firmada de corta duración si el bucket no es público; con `R2_PUBLIC_URL`, la clave del blob no se adivina, pero queda accesible a quien tenga el enlace. Decidir si eso basta (sección 9).

## 7. Fases

| Fase | Contenido | Tamaño |
|---|---|---|
| 1 | Grabar, subir, enviar a grupos, lista en `/radio`, push, «escuchado». Pruebas de modelo, controlador y sistema (con un audio de prueba inyectado, porque Chrome sin pantalla no tiene micrófono: `--use-fake-device-for-media-stream`) | Mediana |
| 2 | Modo radio: reproducción automática en cola, wake lock, MediaSession, tono | Chica |
| 3 | «Lo escucharon N de M», borrado automático, botón en la barra inferior según el rol, paso del tutorial | Chica |
| 4 | Solo con app nativa: sonar en segundo plano y con el teléfono bloqueado | Fuera de la PWA |

## 8. Cosas que hay que probar en teléfonos reales

Lo que las pruebas automáticas no cubren y conviene revisar en un iPhone y un Android antes del evento:
el permiso del micrófono dentro de la app instalada, grabar con la pantalla bloqueándose a la mitad, el
audio de Android que se escucha en iPhone y al revés, y el push que abre el mensaje correcto.

## 9. Decisiones abiertas

1. ¿Los jóvenes reciben mensajes de voz (por ejemplo, un aviso general de dirección) o la Radio es solo del staff?
2. ¿Siete días de retención está bien, o se borran al terminar cada día?
3. ¿Basta con que el audio esté en R2 con una clave que no se adivina, o se sirve solo con URL firmada?
4. ¿Dónde va el botón en la barra inferior de cada rol, o solo dentro de «Más»?
