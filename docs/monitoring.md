# Нагрузка и мониторинг

## Сбор метрик

Prometheus находит поды по Kubernetes API и опрашивает /metrics у контейнеров api раз в 10 секунд.
Kubelet отдаёт нагрузку CPU и память через cAdvisor. Alloy читает логи из /var/log/pods для namespace vacancies и отправляет их в Loki.
Четыре контейнера мониторинга делят сетевое пространство пода, поэтому в источниках Grafana указан localhost.
Данные Prometheus лежат на PVC и хранятся сутки. Логи Loki на этом стенде временные.

На новом кластере из корня проекта в namespace vacancies выполните один раз:

```bash
kubectl create secret generic grafana --from-literal=GF_SECURITY_ADMIN_PASSWORD="$(openssl rand -hex 18)"
kubectl create configmap monitoring --from-file=k8s/monitoring/
kubectl apply -f k8s/monitoring/stack.yaml
kubectl apply -f k8s/hpa.yaml
```

Откройте [Grafana](http://localhost:3300/) через [SSH-туннель](cloud.md). Логин admin.
Пароль находится в Secret grafana, поле GF_SECURITY_ADMIN_PASSWORD. Для входа получите его на ВМ в приватном терминале, вне демонстрации экрана.

```bash
kubectl get secret grafana -o jsonpath='{.data.GF_SECURITY_ADMIN_PASSWORD}' | base64 -d
```

## Как проверить автоскейлинг

На ВМ в каталоге load-tests задайте профиль. Используйте только тестовый стенд.
Отдельный пользователь создаётся для каждого запуска. Запись меняет город одного тестового профиля.

```bash
docker compose run --rm k6
PROFILE=load docker compose run --rm k6
PROFILE=spike docker compose run --rm k6
```

| Профиль | Итерации в секунду | Время |
| --- | --- | --- |
| smoke | 5 | 10 с |
| load | 50 | 90 с |
| spike | 10 → 100 → 10 | 90 с, на пике 30 с |

На 50 итераций в секунду приходятся 40 поисков, 5 обновлений профиля и 5 входов.
Цели p95/p99 в миллисекундах — 300/600 для поиска, 400/800 для записи и 500/1000 для входа.
Доля HTTP-ошибок каждого пути меньше 1%. Пропущенных итераций быть не должно.

Во втором терминале на ВМ запустите `kubectl get hpa -w`. HPA сравнивает средний расход CPU подов Auth с 65% от запроса 150m.
Если нагрузка держится выше цели, число реплик может вырасти с одной до трёх. Окно стабилизации при снижении — 45 секунд.
Сопоставьте в Grafana ограничения CPU Auth с задержкой Gateway. Панель реплик показывает отвечающие на /metrics экземпляры.
Нужное HPA число реплик видно в `kubectl describe hpa auth-service`.

## Сравнение двух запусков

Для одинаковой базовой нагрузки используйте `PROFILE=load docker compose run --rm k6` до и после настройки Auth. В исходной конфигурации без HPA установите в тестовом namespace лимит и запрос CPU по 100m. Верните рабочие значения перед включением HPA.

```bash
kubectl set resources deployment/auth-service --requests=cpu=100m --limits=cpu=100m
kubectl rollout status deployment/auth-service
# Здесь выполните первый запуск k6
kubectl set resources deployment/auth-service --requests=cpu=150m --limits=cpu=700m
kubectl rollout status deployment/auth-service
kubectl apply -f k8s/hpa.yaml
# Здесь повторите тот же запуск
```

HPA уже включён на сохранённой ВМ. Для демонстрации достаточно повторного запуска.
Для дополнительной проверки укажите `VUS=50 RATE=40 PROFILE=load docker compose run --rm k6`. RATE меняет только профиль load.
VUS задаёт начальный запас виртуальных пользователей. По умолчанию их 20, максимум 80.
