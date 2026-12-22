#!/bin/bash
# GitHub Actions передаёт по SSH только SHA проверенного коммита.
set -euo pipefail
version=$SSH_ORIGINAL_COMMAND
[[ $version =~ ^[0-9a-f]{40}$ ]]

# Скачиваем только чарт приложения из того же коммита, что и образы.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
git init -q
git remote add origin https://github.com/Ev0lu/ITMO-ACS-Backend-2026-A.git
git fetch -q --depth=1 --filter=blob:none origin "$version"
git checkout -q FETCH_HEAD -- k8s/chart

# Перед обновлением Helm запускает три миграции из templates/migration.yaml.
sudo -n helm --kubeconfig /etc/rancher/k3s/k3s.yaml upgrade --install vacancies k8s/chart \
  -n vacancies --set-string imageTag="$version" --wait

# Проверяем путь через встроенный Traefik и версию Gateway.
ip=$(sudo -n k3s kubectl -n kube-system get service traefik -o jsonpath='{.spec.clusterIP}')
# Во время переключения Traefik ещё может вернуть HTTP 200 от старого Gateway.
for attempt in {1..15}; do
  if curl -fsS --max-time 3 "http://$ip/health" | grep -F "$version"; then
    break
  fi
  if [ "$attempt" = 15 ]; then
    echo "Gateway не подтвердил версию $version" >&2
    exit 1
  fi
  sleep 2
done
curl -fsS --retry 6 "http://$ip/api/v1/vacancies?limit=1"
