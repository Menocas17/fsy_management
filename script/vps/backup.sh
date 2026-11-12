#!/usr/bin/env bash
# Respaldo de la base del VPS: pg_dump dentro del propio contenedor de Postgres (así la versión siempre
# coincide) y copia al bucket privado de respaldos en R2. Guarda 7 días en el disco y 30 en R2.
# setup_server.sh lo instala como /usr/local/bin/fsy-backup; se puede correr a mano (sin argumentos: respalda ya).
#
# El cron lo llama cada hora con --programado, y ahí decide si toca: siempre el de las 3:00 de Nicaragua (9:00
# UTC) y, entre BACKUP_HOURLY_FROM y BACKUP_HOURLY_UNTIL (/etc/fsy-backup.env, fechas UTC AAAA-MM-DD, las dos
# incluidas), uno cada hora. En la semana del evento un respaldo diario dejaba perder hasta un día entero de
# llegadas, conteos y notas de enfermería.
set -euo pipefail

source /etc/fsy-backup.env

if [[ "${1:-}" == "--programado" ]]; then
  today=$(date -u +%F)
  hourly=false
  if [[ -n "${BACKUP_HOURLY_FROM:-}" && -n "${BACKUP_HOURLY_UNTIL:-}" &&
        ! "$today" < "$BACKUP_HOURLY_FROM" && ! "$today" > "$BACKUP_HOURLY_UNTIL" ]]; then
    hourly=true
  fi
  [[ "$(date -u +%H)" == "09" || "$hourly" == true ]] || exit 0
fi

if [[ -z "${RCLONE_CONFIG_R2_ACCESS_KEY_ID:-}" ]]; then
  echo "Falta llenar /etc/fsy-backup.env" >&2
  exit 1
fi

dir=/var/backups/fsy
mkdir -p "$dir"
file="$dir/fsy-$(date -u +%Y-%m-%d-%H%M).dump"
# Si pg_dump falla a medias no queda un archivo cortado que parezca un respaldo.
trap 'rm -f "$file.tmp"' EXIT

docker exec fsy_management-db pg_dump -U fsy_management --format=custom fsy_management_production > "$file.tmp"
mv "$file.tmp" "$file"

rclone copy "$file" "r2:$BACKUP_BUCKET/"
find "$dir" -name '*.dump' -mtime +7 -delete
rclone delete "r2:$BACKUP_BUCKET/" --min-age 30d

echo "$(date -u +%FT%TZ) respaldo listo: $(basename "$file") ($(du -h "$file" | cut -f1))"
