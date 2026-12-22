#!/usr/bin/env bash
# Respaldo de la base del VPS a R2 (7 días en disco, 30 en R2). Sin argumentos respalda ya; el cron lo llama
# cada hora con --programado: siempre a las 3:00 de Nicaragua y, entre BACKUP_HOURLY_FROM y BACKUP_HOURLY_UNTIL, cada hora.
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
trap 'rm -f "$file.tmp"' EXIT

docker exec fsy_management-db pg_dump -U fsy_management --format=custom fsy_management_production > "$file.tmp"
mv "$file.tmp" "$file"

rclone copy "$file" "r2:$BACKUP_BUCKET/"
find "$dir" -name '*.dump' -mtime +7 -delete
rclone delete "r2:$BACKUP_BUCKET/" --min-age 30d

echo "$(date -u +%FT%TZ) respaldo listo: $(basename "$file") ($(du -h "$file" | cut -f1))"
