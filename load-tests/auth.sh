#!/bin/bash
# Запускайте на учебной ВМ. Меняем только Auth в namespace vacancies.
set -eu
cd "$(dirname "$0")"
kube() {
  sudo k3s kubectl -n vacancies "$@"
}

case "${1:-status}" in
  baseline|tuned)
    # Сначала сравниваем два лимита на одной копии, без влияния HPA.
    kube delete hpa auth-service --ignore-not-found
    kube scale deployment/auth-service --replicas=1
    if [ "$1" = baseline ]; then
      kube set resources deployment/auth-service --requests=cpu=100m,memory=96Mi --limits=cpu=100m,memory=256Mi
    else
      kube set resources deployment/auth-service --requests=cpu=150m,memory=96Mi --limits=cpu=700m,memory=256Mi
    fi
    kube rollout status deployment/auth-service --timeout=180s
    ;;
  hpa)
    # Восстанавливаем рабочие ресурсы и включаем автоскейлинг.
    kube set resources deployment/auth-service --requests=cpu=150m,memory=96Mi --limits=cpu=700m,memory=256Mi
    kube rollout status deployment/auth-service --timeout=180s
    kube apply -f ../k8s/hpa.yaml
    ;;
  watch)
    kube get hpa auth-service -w
    ;;
  status)
    kube get deployment auth-service
    kube get hpa
    kube top pods -l app=auth-service
    ;;
  *)
    echo "Использование: bash auth.sh baseline|tuned|hpa|watch|status"
    exit 1
    ;;
esac
