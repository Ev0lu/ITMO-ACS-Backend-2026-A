# Kubernetes и CI/CD

На учебной ВМ bd-lab работают Docker, k3d, kubectl и nginx. Кластер называется bd-lab, namespace — vacancies.
Базы и очередь размещены в Kubernetes с локальными томами. Такая схема позволяет восстановить отдельный под, но не переживёт потерю диска или зоны.

## Уже созданный стенд

Включите ВМ в Yandex Cloud. Со своего компьютера откройте туннель. Окно терминала оставьте открытым.

```bash
ssh -L 3080:127.0.0.1:3080 -L 3300:127.0.0.1:3300 bdlab@89.169.155.53
```

На ВМ проверьте состояние. Когда кластер уже запущен, команды start пропустите.

```bash
k3d cluster list
docker start k3d-bd-registry
k3d cluster start bd-lab
kubectl get all -n vacancies
curl http://127.0.0.1:3080/health
```

[Swagger через SSH](http://localhost:3080/api-docs/) подходит и для входа с тестовым паролем.
[Публичный Swagger](http://89.169.155.53/api-docs/) доступен по HTTP. Используйте публичный адрес только для чтения без авторизации.

## Новый пустой стенд

На Ubuntu с Docker, k3d и kubectl выполните команды из корня проекта от пользователя bdlab.

```bash
k3d registry create bd-registry -p 127.0.0.1:5000
k3d cluster create bd-lab --api-port 127.0.0.1:6443 --registry-use k3d-bd-registry:5000 -p '127.0.0.1:3080:80@loadbalancer' -p '127.0.0.1:3300:30300@server:0' --wait
bash k8s/init.sh
```

Скрипт один раз создаёт пароли и отдельного владельца для каждой из трёх баз. Повторный запуск остановится на существующем namespace.
В конфигурации сайта nginx из ЛР4 укажите `proxy_pass http://127.0.0.1:3080;` внутри location /, затем проверьте и примените изменения.

```bash
sudo nginx -t
sudo systemctl reload nginx
```

## Релиз

В [GitHub Actions](https://github.com/Ev0lu/ITMO-ACS-Backend-2026-A/actions/workflows/cloud.yml) настроены SSH_HOST, SSH_KNOWN_HOSTS и отдельный закрытый K8S_SSH_KEY. Новый сервер требует собственной пары ключей и проверенной записи known_hosts.
Скопируйте k8s/release.sh в ~/k8s/ на ВМ. Публичный ключ в ~/.ssh/authorized_keys имеет префикс
`restrict,port-forwarding,permitopen="127.0.0.1:5000",command="bash ~/k8s/release.sh"`.

1. Push в bd_lab_7_8 с изменением сервисов, API, apps.yaml, Compose или workflow запускает сборку.
2. Newman выполняет E2E с временными БД на runner. После успеха четыре образа с тегом SHA попадают в реестр по SSH.
3. release.sh получает apps.yaml по SHA, заменяет IMAGE_TAG и ждёт готовности каждого Deployment до 180 секунд. Затем проверяет версию /health и чтение вакансий.

На работающем стенде для ручного отката одного сервиса сначала посмотрите историю. При предыдущей рабочей ревизии выполните undo и проверьте ответ. При первом деплое откатываться ещё некуда.

```bash
kubectl rollout history deployment/gateway
kubectl rollout undo deployment/gateway
kubectl rollout status deployment/gateway
curl http://127.0.0.1:3080/health
```

Откат Deployment не отменяет изменения в PostgreSQL. [Настройка мониторинга и HPA](monitoring.md) выполняется после первого успешного релиза.
