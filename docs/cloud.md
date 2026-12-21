# ЛР7 и ДЗ8. K3s на одной ВМ

Я выбрал одну ВМ `bd-lab` в Yandex Cloud. K3s устанавливается прямо в Ubuntu.
Одна машина управляет кластером и запускает поды. На ВМ уже установлен Docker. Флаг [--docker](https://docs.k3s.io/advanced#using-docker-as-the-container-runtime) позволяет K3s использовать его через cri-dockerd. Так образы PostgreSQL, RabbitMQ и мониторинга занимают место на диске один раз.

Я проверил [деплой через GitHub Actions](https://github.com/Ev0lu/ITMO-ACS-Backend-2026-A/actions/runs/50852005391) на K3s v1.37.4+k3s1. Swagger и список вакансий вернули HTTP 200. Перед выпуском Newman выполнил 8 проверок E2E. После выпуска я запустил полную коллекцию через SSH. Все 36 проверок прошли.

[Отчёты и команды для защиты](https://github.com/Ev0lu/ITMO-ACS-Backend-2026-A/tree/bd_lab_7_8/reports)

## Как проходит запрос

```text
Пользователь → публичный IP ВМ, порт 80 → Traefik → gateway:3000
                                                   ├── auth-service:3001    → auth_db
                                                   ├── profile-service:3002 → profile_db
                                                   └── vacancy-service:3003 → vacancy_db
```

[Встроенный ServiceLB](https://docs.k3s.io/networking/networking-services) открывает порты Traefik на узле.
Traefik читает правила Ingress из `k8s/chart/templates/ingress.yaml`. Для запроса `GET /api/v1/vacancies`
он выбирает Gateway. Gateway по имени `vacancy-service` обращается к сервису вакансий.
Kubernetes направляет соединение одной из готовых копий сервиса. Внутренние порты БД и очереди наружу не опубликованы.

### Что я упростил относительно ДЗ7

| Компонент | Проект ДЗ7 | Учебный стенд |
|---|---|---|
| Кластер и сеть | Managed Kubernetes, несколько зон VPC | K3s в существующей подсети одной ВМ |
| Вход | Облачный балансировщик | Публичный IP и встроенный Traefik |
| PostgreSQL | Управляемый кластер с репликами | Один PostgreSQL, три базы с отдельными владельцами |
| RabbitMQ | Кластер брокеров | Один брокер |
| Хранение | Отдельные облачные ресурсы | Том PostgreSQL и том RabbitMQ на диске ВМ |

Так я ограничил расходы на время лабораторной. Kubernetes заменяет упавший под.
Постоянные тома сохраняют данные после замены пода. При отказе ВМ недоступны и приложение, и данные.
Три копии Auth на одной машине делят её CPU. Они не обеспечивают доступность при отказе зоны.

## 1. Подготовить ВМ

Запуск ВМ платный. При развёртывании с нуля до подготовки сервера оставьте переменную GitHub Actions `YC_DEPLOY` выключенной.
Проверьте адрес ВМ в Compute Cloud. Во входящих правилах сети нужны HTTP на 80 и SSH на 22 для администратора и CI.
Порты Kubernetes API, реестра и Grafana из интернета открывать не нужно.

На старой ВМ сначала проверьте, что работает. Выполняйте следующие команды остановки только для компонентов предыдущего стенда.
Старые тома сохранятся. Новая установка K3s получит пустые базы, переноса данных из k3d здесь нет.

```bash
k3d cluster list
docker ps
df -h /
k3d cluster stop bd-lab
# В папке старого приложения остановите сервисы Compose, если они запущены.
docker compose stop
sudo systemctl disable --now nginx
```

На чистой Ubuntu этот блок пропустите. Для следующих шагов нужны Docker, curl, Git, OpenSSL и пользователь `bdlab` с sudo.
Перед установкой убедитесь, что свободны порты 80, 443 и 6443. Не запускайте одновременно старый стенд и K3s.

## 2. Установить K3s один раз

На bd-lab я оставил уже существующий контейнер реестра `k3d-bd-registry`. Он работает отдельно от остановленного кластера k3d.
Реестр слушает только 127.0.0.1:5000. GitHub Actions подключается к нему по SSH.
Проверьте его командой `curl http://127.0.0.1:5000/v2/`. Исправный реестр возвращает `{}`.

Только на новой ВМ без реестра выполните следующую команду.

```bash
docker run -d --name bd-registry --restart unless-stopped \
  -p 127.0.0.1:5000:5000 -v bd-registry:/var/lib/registry registry:2
```

Установите K3s с Docker. Если включён UFW, разрешите внутренний трафик подов и сервисов из подсетей K3s.
На bd-lab эти правила уже были настроены.

```bash
sudo ufw allow from 10.42.0.0/16
sudo ufw allow from 10.43.0.0/16
curl -fsSL https://get.k3s.io -o install-k3s.sh
sudo sh install-k3s.sh server --docker
sudo k3s kubectl get nodes
sudo k3s kubectl -n kube-system get pods
```

Дождитесь статуса Ready у единственного узла и готовности Traefik и metrics-server.
Во всех командах я указываю `k3s kubectl`, чтобы использовать клиент установленного K3s.

## 3. Создать базы и очередь

На bd-lab рабочая папка для этой лабы — `~/k8s`. Команды с путём `k8s/...` выполняйте из домашней папки. Прежняя рабочая копия ЛР6 осталась в отдельном каталоге.

При развёртывании с нуля на ВМ перейдите в репозиторий. Перед переключением ветки проверьте `git status`.
Если репозитория ещё нет, сначала выполните `git clone https://github.com/Ev0lu/ITMO-ACS-Backend-2026-A.git`.

```bash
cd ~/ITMO-ACS-Backend-2026-A
git checkout bd_lab_7_8
git pull --ff-only
bash k8s/init.sh
sudo k3s kubectl -n vacancies get pods,pvc
```

`init.sh` создаёт namespace vacancies, генерирует пароли, применяет ConfigMap и оба StatefulSet, затем создаёт три базы.
Запускайте его один раз. Если namespace уже есть, скрипт остановится до генерации новых паролей.
После перезагрузки ВМ проверьте состояние подов и томов. Повторять установку не нужно.

### Как устроены файлы

Я разложил манифесты по назначению в `k8s/chart/`. Установку выполняет kubectl. Helm не требуется.
`Chart.yaml` содержит только описание. В `values.yaml` я записал готовый ConfigMap, который применяют `init.sh` и `release.sh`.

| Файл в templates/ | Что в нём | Когда применяется |
| --- | --- | --- |
| `postgres.yaml` | Service postgres, внутренний DNS postgres-pods, том postgres и StatefulSet | При создании стенда |
| `rabbitmq.yaml` | Service rabbitmq, внутренний DNS rabbitmq-pods, том rabbitmq и StatefulSet | При создании стенда |
| `service.yaml` | Четыре Service для приложения | При выпуске |
| `deployment.yaml` | Четыре Deployment. Скрипт подставляет SHA в IMAGE_TAG | При выпуске |
| `ingress.yaml` | Правила Traefik для /api, /api-docs и /health | При выпуске |

При замене пода `postgres-0` получает прежний PVC `postgres`, а `rabbitmq-0` — PVC `rabbitmq`.
У брокера я сохранил имя узла `rabbit@rabbitmq`, с которым он записал данные на диск. Имя `rabbitmq` внутри самого брокера ведёт на него же.
Из микросервисов адреса остаются `postgres:5432` и `rabbitmq:5672`. Отдельные сервисы с `clusterIP: None` дают подам собственные DNS-имена.

Каждый StatefulSet использует один заранее созданный PVC. Оставьте `replicas: 1`. Для нескольких копий нужны отдельные тома и репликация данных.
На старой установке перед переходом сделайте резервную копию и дождитесь полной остановки старых подов базы и брокера. Одновременный запуск двух контроллеров с общим томом опасен для данных.
При обычном выпуске приложение обновляется отдельно от хранилищ.

## 4. Подключить GitHub Actions

При установке из репозитория запустите команды из его корня. На ВМ установите обработчик выпуска для отдельного SSH-ключа Actions. Если в `~/k8s` есть обработчик k3d, сохраните его копию перед заменой.

```bash
mkdir -p ~/k8s
cp -b k8s/release.sh ~/k8s/
sudo -n k3s kubectl get nodes
```

Последняя команда должна работать без запроса пароля. При изменении `release.sh` обновите копию на ВМ.
Для ключа CI в `~/.ssh/authorized_keys` оставьте ограничение перед его публичной частью.

```text
restrict,port-forwarding,permitopen="127.0.0.1:5000",command="bash ~/k8s/release.sh"
```

В GitHub → Settings → Secrets and variables → Actions проверьте `SSH_HOST`, `SSH_KNOWN_HOSTS` и `K8S_SSH_KEY`.
Если IP изменился, сверьте ключ сервера через доверенный доступ и обновите адрес и запись known_hosts.
Когда ВМ готова, задайте **переменную** `YC_DEPLOY` со значением `on`.

1. Push с изменениями приложения, API, Compose, манифеста приложения, миграций, обработчика или workflow в `bd_lab_7_8` запускает [Actions](https://github.com/Ev0lu/ITMO-ACS-Backend-2026-A/actions/workflows/cloud.yml).
2. Runner собирает четыре образа, запускает тестовый Compose и выполняет E2E через Newman. При выключенной переменной выпуск на этом заканчивается.
3. При включённой переменной runner отправляет образы с тегом SHA через SSH-туннель в реестр ВМ. Затем передаёт тот же SHA обработчику.
4. `release.sh` читает манифесты по SHA из публичного репозитория. Для каждой базы выполняется Job из `migration.yaml`. При ошибке миграции выпуск останавливается.
5. Скрипт применяет `service.yaml`, `deployment.yaml` и `ingress.yaml`, ждёт готовности четырёх Deployment и через Traefik проверяет версию Gateway и чтение вакансий.

Если сборка нужного коммита уже прошла при выключенном деплое, после настройки ВМ повторите её через **Re-run all jobs**.
Успешная сборка с пропущенными шагами SSH подтверждает только CI.

## 5. Показать на защите

На ВМ я проверил, что оба StatefulSet готовы, а постоянные тома подключены. Команды для проверки не изменяют данные.

```bash
sudo k3s kubectl -n vacancies get deploy,sts,pvc
sudo k3s kubectl -n vacancies get pods,svc
sudo k3s kubectl -n vacancies exec postgres-0 -- psql -U postgres -c "SELECT datname FROM pg_database WHERE datname LIKE '%_db'"
sudo k3s kubectl -n vacancies exec rabbitmq-0 -- rabbitmqctl list_queues name messages consumers
```

Отдельно можно проверить восстановление Gateway. Для этого удалите одну копию и дождитесь её замены.

```bash
sudo k3s kubectl -n vacancies get all
sudo k3s kubectl -n vacancies get pods -o wide
sudo k3s kubectl -n vacancies delete pod -l app=gateway
sudo k3s kubectl -n vacancies rollout status deployment/gateway
sudo k3s kubectl -n vacancies get pods -l app=gateway
```

При одной копии возможен перерыв в работе. Сравните имена подов. С компьютера проверьте `http://<IP>/health`,
`http://<IP>/api/v1/vacancies?limit=1` и `http://<IP>/api-docs/`. По открытому HTTP показывайте только чтение без авторизации.
Для Postman и входа используйте [SSH-туннель](monitoring.md).

После двух разных выпусков на тестовом стенде можно показать откат. Сравните поле version в /health до и после отката.

```bash
sudo k3s kubectl -n vacancies rollout history deployment/gateway
sudo k3s kubectl -n vacancies rollout undo deployment/gateway
sudo k3s kubectl -n vacancies rollout status deployment/gateway
```

Откат меняет только Gateway. Миграции БД остаются. Для возврата к текущей версии повторите успешный выпуск.

## 6. Остановить стенд

Установите `YC_DEPLOY` в `off`. В Yandex Cloud → Compute Cloud → Виртуальные машины выберите `bd-lab` → Остановить.
Проверьте статус STOPPED. Диски сохраняются и продолжают тарифицироваться. При следующем запуске проверьте IP, реестр, K3s и готовность подов.
