#!/usr/bin/env bash
# Uso:
#   script/vps/descargar_base.sh                 → tmp/respaldos/prod-AAAA-MM-DD-HHMM.dump
#   script/vps/descargar_base.sh --restaurar     → además borra tu base de desarrollo y la reemplaza por esa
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
