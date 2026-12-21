#!/bin/bash
# GitHub Actions передаёт по SSH только SHA проверенного коммита.
set -euo pipefail
version=$SSH_ORIGINAL_COMMAND
[[ $version =~ ^[0-9a-f]{40}$ ]]
repo="https://raw.githubusercontent.com/Ev0lu/ITMO-ACS-Backend-2026-A/$version/k8s"

kube() {
  sudo -n k3s kubectl -n vacancies "$@"
}

# Job и приложение используют один ConfigMap.
kube apply -f "$repo/chart/values.yaml"

# Выполняем миграции один раз до запуска новых копий сервисов.
migration=$(curl -fsS "$repo/migration.yaml")
for db in auth profile vacancy; do
  job=$(echo "$migration" | sed "s/DB_NAME/$db/g; s/IMAGE_TAG/$version/g" | kube create -f - -o name)
  kube wait --for=condition=complete "$job" --timeout=200s
done

# Тома и StatefulSet живут отдельно от выпуска приложения.
templates="$repo/chart/templates"
kube apply -f "$templates/service.yaml"
curl -fsS "$templates/deployment.yaml" | sed "s/IMAGE_TAG/$version/g" | kube apply -f -
kube apply -f "$templates/ingress.yaml"
for service in auth-service profile-service vacancy-service gateway; do
  kube rollout status deployment/$service --timeout=180s
done

# Проверяем путь через встроенный Traefik и версию Gateway.
ip=$(sudo -n k3s kubectl -n kube-system get service traefik -o jsonpath='{.spec.clusterIP}')
curl -fsS --retry 6 "http://$ip/health" | grep "$version"
curl -fsS --retry 6 "http://$ip/api/v1/vacancies?limit=1"
