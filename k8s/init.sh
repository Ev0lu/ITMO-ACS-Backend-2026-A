#!/bin/bash
# Только при создании пустого стенда. Секреты остаются в Kubernetes.
set -eu
# Указываем K3s явно, чтобы случайно не изменить старый кластер k3d.
kube() {
  sudo k3s kubectl -n vacancies "$@"
}
sudo k3s kubectl create namespace vacancies

queue=$(openssl rand -hex 24)
access=$(openssl rand -hex 32)
token=$(openssl rand -hex 32)
kube create secret generic rabbitmq --from-literal=RABBITMQ_DEFAULT_PASS="$queue"
kube create secret generic postgres --from-literal=POSTGRES_PASSWORD="$(openssl rand -hex 32)"
kube create secret generic auth-refresh --from-literal=REFRESH_TOKEN_SECRET="$(openssl rand -hex 32)"
kube create secret generic backend \
  --from-literal=ACCESS_TOKEN_SECRET="$access" \
  --from-literal=SERVICE_TOKEN="$token" \
  --from-literal=RABBITMQ_URL="amqp://app:$queue@rabbitmq:5672"

kube apply -f k8s/chart/values.yaml
kube apply -f k8s/chart/templates/postgres.yaml
kube apply -f k8s/chart/templates/rabbitmq.yaml
kube rollout status statefulset/postgres --timeout=180s
for service in auth profile vacancy; do
  password=$(openssl rand -hex 24)
  kube exec -i statefulset/postgres -- psql -U postgres -v ON_ERROR_STOP=1 <<SQL
CREATE ROLE $service LOGIN PASSWORD '$password';
CREATE DATABASE ${service}_db OWNER $service;
REVOKE CONNECT ON DATABASE ${service}_db FROM PUBLIC;
GRANT CONNECT ON DATABASE ${service}_db TO $service;
SQL
  kube create secret generic "$service-db" \
    --from-literal=DATABASE_URL="postgres://$service:$password@postgres:5432/${service}_db"
done
kube rollout status statefulset/rabbitmq --timeout=180s
