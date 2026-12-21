#!/bin/bash
# Ключ Actions вызывает только этот файл. Принимаем полный SHA коммита.
set -euo pipefail
version=$SSH_ORIGINAL_COMMAND
[[ $version =~ ^[0-9a-f]{40}$ ]]
repo=https://raw.githubusercontent.com/Ev0lu/ITMO-ACS-Backend-2026-A

curl -fsS "$repo/$version/k8s/apps.yaml" |
  sed "s/IMAGE_TAG/$version/g" |
  kubectl -n vacancies apply -f -

for service in auth-service profile-service vacancy-service gateway; do
  kubectl -n vacancies rollout status deployment/$service --timeout=180s
done
curl -fsS http://127.0.0.1:3080/health | grep "$version"
curl -fsS http://127.0.0.1:3080/api/v1/vacancies
