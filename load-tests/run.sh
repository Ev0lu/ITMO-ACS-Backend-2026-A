#!/bin/bash
# Запуск на ВМ с K3s. Нагрузка идёт через тот же Traefik, что и внешний HTTP.
set -eu
cd "$(dirname "$0")"

export PROFILE=${1:-smoke}
export RATE=${2:-50}
case "$PROFILE" in
  demo)
    sudo k3s kubectl -n vacancies get hpa auth-service
    cpu=$(sudo k3s kubectl top node bd-lab --no-headers | awk '{print int($3)}')
    ram=$(awk '/MemAvailable/ {print $2}' /proc/meminfo)
    disk=$(df -Pk / | awk 'NR==2 {print $4}')
    if [ "${cpu:-100}" -ge 75 ] || [ "$ram" -lt 1048576 ] || [ "$disk" -lt 1572864 ]; then
      echo "Тест отменён. Нужны CPU ниже 75%, свободные 1 ГиБ памяти и 1,5 ГиБ диска."
      exit 1
    fi
    ;;
  smoke|load|spike) ;;
  *) echo "Выберите demo, smoke, load или spike"; exit 1 ;;
esac

ip=$(sudo k3s kubectl -n kube-system get service traefik -o jsonpath='{.spec.clusterIP}')
export BASE_URL="http://$ip"
curl -fsS --max-time 5 "$BASE_URL/health"
echo
# Фиксированное имя защищает от двух одновременных запусков.
docker compose run --rm -T --name vacancies-k6 k6
