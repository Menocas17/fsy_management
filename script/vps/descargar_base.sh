#!/usr/bin/env bash
# Saca un volcado fresco de la base de producción (el Postgres del droplet) y lo baja a tu máquina, y si se le
# pide lo monta en tu base de desarrollo para probar contra los datos reales. Se corre desde tu máquina, en la
# raíz del repo; en el servidor no deja nada (fsy-backup es el que guarda los respaldos allá y en R2).
#
# Uso:
#   script/vps/descargar_base.sh                 → tmp/respaldos/prod-AAAA-MM-DD-HHMM.dump
#   script/vps/descargar_base.sh --restaurar     → además borra tu base de desarrollo y la reemplaza por esa
#
# Entra con el alias de SSH «fsy» (tu ~/.ssh/config); otro con FSY_SSH=deploy@<IP>. El usuario tiene que poder
# usar docker en el droplet (deploy o root). El pg_dump es el del propio contenedor (Postgres 18), así que no
# importa qué versión tengas tú; para restaurar usa tu pg_restore si es 18 o más nuevo, si no el de Docker.
#
# Ojo: el volcado no va cifrado y trae datos médicos y de contacto de menores. Bórralo cuando termines.
set -euo pipefail

host="${FSY_SSH:-fsy}"
restore=false
case "${1:-}" in
  "") ;;
  --restaurar) restore=true ;;
  *) echo "Uso: $0 [--restaurar]" >&2; exit 1 ;;
esac

cd "$(dirname "$0")/../.."
dir=tmp/respaldos
mkdir -p "$dir"
file="$dir/prod-$(date +%Y-%m-%d-%H%M).dump"

echo "==> Volcando la base de producción por ssh $host…"
# A un .tmp primero: si se corta a medias no queda un archivo que parezca bueno (y el .tmp se borra).
trap 'rm -f "$file.tmp"' EXIT
ssh "$host" 'docker exec fsy_management-db pg_dump -U fsy_management --format=custom fsy_management_production' > "$file.tmp"
mv "$file.tmp" "$file"
echo "    Listo: $file ($(du -h "$file" | cut -f1))"

$restore || exit 0

database=fsy_management_development
echo "==> Esto BORRA tu base local $database y la reemplaza por la de producción. Escribe RESTAURAR para seguir:"
read -r answer
[[ "$answer" == "RESTAURAR" ]] || { echo "Cancelado: tu base no se tocó. El volcado quedó en $file."; exit 0; }

bin/rails db:drop db:create
version=$(pg_restore --version 2>/dev/null | grep -oE '[0-9]+' | head -1 || true)
if [[ -n "$version" && "$version" -ge 18 ]]; then
  pg_restore --no-owner --no-acl -d "$database" "$file" || echo "    (avisos de pg_restore: si son de extensiones o permisos, se pueden ignorar)"
else
  echo "    Tu pg_restore es ${version:-inexistente}: uso el de Docker (postgres:18)."
  docker run --rm -i --network host -e PGPASSWORD postgres:18 \
    pg_restore --no-owner --no-acl -h "${PGHOST:-localhost}" -U "${PGUSER:-$USER}" -d "$database" < "$file" ||
    echo "    (avisos de pg_restore: si son de extensiones o permisos, se pueden ignorar)"
fi
echo "==> Tu base local ya tiene los datos de producción. Bórrala o vuelve a db:seed cuando termines."
