#!/bin/bash
# Запуск на Mac из Finder или терминала. На ВМ уже установлен стенд ЛР8.
set -eu
vm=bdlab@89.169.155.53
grafana=http://127.0.0.1:3300

# Пробрасываем только на свой компьютер. Существующий туннель оставляем открытым.
if ! curl -fsS --max-time 2 "$grafana/api/health" 2>/dev/null | grep -q '"database"'; then
  ip=$(ssh "$vm" "sudo k3s kubectl -n vacancies get svc grafana -o jsonpath='{.spec.clusterIP}'")
  ssh -N -o ExitOnForwardFailure=yes -L "127.0.0.1:3300:$ip:3000" "$vm" &
  tunnel=$!
  trap 'kill "$tunnel" 2>/dev/null || true' EXIT
  curl -fsS --retry 10 --retry-connrefused --retry-delay 1 --max-time 3 "$grafana/api/health" >/dev/null 2>&1 || {
    echo "Grafana недоступна. Проверьте SSH и порт 3300."
    exit 1
  }
fi

open "http://localhost:3300/d/bd-cloud/vacancies?from=now-5m&to=now&refresh=10s"
read -rp "Откройте дашборд Grafana. Нажмите Enter для запуска на 90 секунд. "
result=0
ssh "$vm" 'cd ~/load-tests && bash run.sh demo' || result=$?
case "$result" in
  0) echo "Пороги выполнены. Следите за панелью «Отвечающие реплики» ещё пару минут." ;;
  99) echo "k6 завершил тест с нарушением порогов. См. THRESHOLDS выше." ;;
  *) echo "Показ прерван. Код $result. Причина указана выше." ;;
esac
read -rp "Нажмите Enter, когда закончите показ Grafana. "
exit "$result"
