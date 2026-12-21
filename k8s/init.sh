#!/bin/bash
# Только при создании пустого стенда. Секреты остаются в Kubernetes.
set -eu
kubectl create namespace vacancies
kubectl config set-context --current --namespace=vacancies

queue=$(openssl rand -hex 24)
access=$(openssl rand -hex 32)
token=$(openssl rand -hex 32)
kubectl create secret generic rabbitmq --from-literal=RABBITMQ_DEFAULT_PASS="$queue"
kubectl create secret generic postgres --from-literal=POSTGRES_PASSWORD="$(openssl rand -hex 32)"
kubectl create secret generic auth-refresh --from-literal=REFRESH_TOKEN_SECRET="$(openssl rand -hex 32)"
kubectl create secret generic backend \
  --from-literal=ACCESS_TOKEN_SECRET="$access" \
  --from-literal=SERVICE_TOKEN="$token" \
  --from-literal=RABBITMQ_URL="amqp://app:$queue@rabbitmq:5672"

kubectl apply -f k8s/storage.yaml
kubectl rollout status deployment/postgres --timeout=180s
for service in auth profile vacancy; do
  password=$(openssl rand -hex 24)
  kubectl exec -i deployment/postgres -- psql -U postgres -v ON_ERROR_STOP=1 <<SQL
CREATE ROLE $service LOGIN PASSWORD '$password';
CREATE DATABASE ${service}_db OWNER $service;
REVOKE CONNECT ON DATABASE ${service}_db FROM PUBLIC;
GRANT CONNECT ON DATABASE ${service}_db TO $service;
SQL
  kubectl create secret generic "$service-db" \
    --from-literal=DATABASE_URL="postgres://$service:$password@postgres:5432/${service}_db"
done
kubectl rollout status deployment/rabbitmq --timeout=180s
