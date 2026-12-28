# Pendiente: archivos privados fuera del dominio público de R2

Estado: **aceptado por ahora**, decisión de diciembre de 2026. Atenderlo cuando la app crezca o se use
fuera del FSY.

## Qué pasa hoy

Todo Active Storage vive en un solo bucket de R2 con acceso público (`R2_PUBLIC_URL`, ver
`docs/deploy_render.md`, paso 2). Así las fotos de perfil salen directo de Cloudflare sin pasar por
Rails, que en el plan gratis era lo que más pesaba.

En ese mismo bucket están archivos que no deberían ser públicos:

- la foto del documento de identidad (`Participant#identity_document_photo`, `DocumentSubmission#document_photo`);
- los permisos firmados: formulario de inscripción y autorización (`signed_registration_form`,
  `signed_authorization` y los de `DocumentSubmission`);
- lo que mandan los obispos, aun antes de revisarse o después de descartarse.

La app solo los muestra con enlaces firmados que vencen en 5 minutos (`DocumentSubmissionsController#photo`,
`ParticipantPermitsController#show`, `ParticipantDocumentPhotosController`). Pero el enlace firmado lleva
la llave del archivo, y con esa llave el mismo archivo se abre **para siempre** en
`R2_PUBLIC_URL/<llave>`. Las llaves son aleatorias y no se pueden adivinar; el riesgo es que alguien
que vio un enlace una vez (historial del navegador, captura, enlace reenviado) lo siga abriendo
después, aunque ya no tenga acceso en la app.

## Cómo arreglarlo

1. Crear un segundo bucket **sin** acceso público (por ejemplo `fsy-management-privado`) y un servicio
   `:cloudflare_private` en `config/storage.yml` con las mismas credenciales.
2. Declarar esos adjuntos con `service: :cloudflare_private` (`has_one_attached :x, service: …`).
3. Mover los archivos que ya existen: copiar cada objeto al bucket privado y cambiar `service_name`
   de su blob, con una tarea `rake` que solo liste salvo `APLICAR=1`, como las demás.
4. Revisar que `DirectUploadsController` suba esos tipos al servicio privado si alguno llega por ahí.
5. Las fotos de perfil, manuales y videos pueden seguir en el bucket público.

Alternativa más simple, a costa de rendimiento: quitar el acceso público del bucket y servir todo
por Rails o por enlaces firmados.
