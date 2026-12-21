#!/bin/bash
# Запуск на ВМ с K3s. Нагрузка идёт через тот же Traefik, что и внешний HTTP.
set -eu
cd "$(dirname "$0")"

export PROFILE=${1:-smoke}
export RATE=${2:-50}
case "$PROFILE" in
  smoke|load|spike) ;;
  *) echo "Пример: bash run.sh load 50"; exit 1 ;;
esac

ip=$(sudo k3s kubectl -n kube-system get service traefik -o jsonpath='{.spec.clusterIP}')
export BASE_URL="http://$ip"
curl -fsS "$BASE_URL/health"
echo
docker compose run --rm -T k6
