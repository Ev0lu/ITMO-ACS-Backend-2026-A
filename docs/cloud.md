# ЛР7 и ДЗ8. K3s и Helm на одной ВМ

Я выбрал одну ВМ `bd-lab` в Yandex Cloud. K3s устанавливается прямо в Ubuntu.
Одна машина управляет кластером и запускает поды. На ВМ уже установлен Docker. Флаг [--docker](https://docs.k3s.io/advanced#using-docker-as-the-container-runtime) позволяет K3s использовать его через cri-dockerd. Так образы PostgreSQL, RabbitMQ и мониторинга занимают место на диске один раз.

Я установил два релиза Helm в K3s v1.37.4+k3s1. Релиз `vacancies` обновляется через [GitHub Actions](https://github.com/Ev0lu/ITMO-ACS-Backend-2026-A/actions/runs/50932071082). Релиз `vacancies-storage` сохраняет PostgreSQL и RabbitMQ между обновлениями приложения.

**Для защиты** откройте [команды проверки](#5). Запускать установку заново не нужно.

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
Порты Kubernetes API и Grafana из интернета открывать не нужно. Для скачивания образов ВМ нужен исходящий HTTPS к cr.yandex.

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

На чистой Ubuntu этот блок пропустите. Для следующих шагов нужны Docker, curl, jq, Git, OpenSSL и пользователь `bdlab` с sudo.
Перед установкой убедитесь, что свободны порты 80, 443 и 6443. Не запускайте одновременно старый стенд и K3s.

## 2. Установить K3s и Helm один раз

### Где хранятся образы

В Yandex Cloud я создал приватный Container Registry `bd-lab`. Все четыре приложения используют один и тот же реестр. Для сборки и запуска я указал его адрес в `k8s/chart/values.yaml`.

```text
GitHub Actions → cr.yandex/crpb55g5jfgf6rs4rmr7/gateway:<SHA> ← узел K3s
GitHub Actions → SSH на ВМ → release.sh → Helm → Kubernetes
```

Первая строка показывает путь образа. По SSH я передаю только идентификатор коммита, чтобы Helm выбрал нужную версию. PostgreSQL, RabbitMQ и мониторинг продолжают использовать свои прежние образы.

| Кто | Сервисный аккаунт | Роль на реестре | Как получает доступ |
| --- | --- | --- | --- |
| GitHub Actions | `bd-lab-ci` | `container-registry.images.pusher` | Обменивает OIDC-токен GitHub на временный IAM-токен |
| Узел K3s | `bd-lab-k3s` | `container-registry.images.puller` | Получает временный IAM-токен привязанного к ВМ аккаунта через метаданные Yandex Cloud |

Для нового стенда создайте в консоли реестр и эти два сервисных аккаунта. Назначьте роли на конкретный реестр. В настройках ВМ привяжите `bd-lab-k3s`. Если поменялся ID реестра, обновите его в `k8s/chart/values.yaml` и `k8s/registry/config.yaml`. Первый файл задаёт путь образа, второй ограничивает область применения токена. Хранение образов оплачивается отдельно от работы ВМ.

### Как K3s скачивает приватные образы

На каждом узле из корня проекта я установил [поставщика учётных данных kubelet](https://kubernetes.io/docs/tasks/administer-cluster/kubelet-credential-provider/). На чистом сервере сделайте это перед установкой K3s. Для этого нужны файлы из ветки `bd_lab_7_8` и утилита `jq`. На новой ВМ я сначала скачиваю репозиторий.

```bash
git clone -b bd_lab_7_8 https://github.com/Ev0lu/ITMO-ACS-Backend-2026-A.git
cd ITMO-ACS-Backend-2026-A
```

```bash
dir=/var/lib/rancher/credentialprovider
sudo install -D -m 755 k8s/registry/yc-pull "$dir/bin/yc-pull"
sudo install -D -m 644 k8s/registry/config.yaml "$dir/config.yaml"
```

Когда нужен образ из моего реестра, kubelet вызывает `yc-pull`. Этот файл запрашивает [временный токен ВМ](https://yandex.cloud/ru/docs/compute/operations/vm-connect/auth-inside-vm) и передаёт его kubelet. Kubelet кэширует ответ на пять минут. Не запускайте файл вручную, его вывод содержит токен. Для уже работающего K3s я один раз выполнил `sudo systemctl restart k3s`, чтобы служба прочитала настройки. При обычном деплое перезапуск не нужен.

### Установка на новой машине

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

На Ubuntu x86_64 я установил [Helm 4.3.3](https://github.com/helm/helm/releases/tag/v4.3.3). В терминале ВМ проверил контрольную сумму из релиза и указал Helm, где K3s хранит настройки подключения.

```bash
curl -fsSLO https://get.helm.sh/helm-v4.3.3-linux-amd64.tar.gz
echo '6cdf79e68da335e67f615c89c9ff090ff4733dbfef5ee8fd5f93ffbdd7460656  helm-v4.3.3-linux-amd64.tar.gz' | sha256sum -c -
```

Если проверка вернула `OK`, установите бинарный файл.

```bash
tar -xzf helm-v4.3.3-linux-amd64.tar.gz linux-amd64/helm
sudo install -m 755 linux-amd64/helm /usr/local/bin/helm
helm version --short
sudo helm --kubeconfig /etc/rancher/k3s/k3s.yaml list -n vacancies
```

## 3. Создать базы и очередь на пустом стенде

На bd-lab рабочая папка для этой лабы — `~/k8s`. Команды с путём `k8s/...` выполняйте из домашней папки. Прежняя рабочая копия ЛР6 осталась в отдельном каталоге.

Выполните этот блок из корня проекта только на пустой ВМ после установки K3s и Helm.

```bash
bash k8s/init.sh
sudo k3s kubectl -n vacancies get pods,pvc
```

`init.sh` создаёт namespace vacancies, генерирует пароли, устанавливает релиз `vacancies-storage` и ждёт готовности PostgreSQL и RabbitMQ. Затем он создаёт три базы и отдельных пользователей.
Запускайте его один раз. Если namespace уже есть, скрипт остановится до генерации новых паролей.
После перезагрузки ВМ проверьте состояние подов и томов. Повторять установку не нужно.

### Как устроены два релиза Helm

Чарт содержит шаблоны и значения. Релиз — установленный экземпляр чарта с историей изменений. Приложение я обновляю при каждом выпуске. Базу и очередь обновляю отдельно.

| Релиз | Где лежит чарт | Что он устанавливает |
| --- | --- | --- |
| `vacancies-storage` | `k8s/storage` | PostgreSQL, RabbitMQ, их Service и два PVC. Устанавливаю при подготовке стенда |
| `vacancies` | `k8s/chart` | Миграции, ConfigMap, четыре Deployment, четыре Service и Ingress. Обновляю через Actions |

В каждом каталоге `Chart.yaml` задаёт имя и версию чарта, `values.yaml` хранит его параметры, а в `templates/` лежат шаблоны Kubernetes. Пароли остаются в Secret на ВМ. HPA и мониторинг относятся к [ЛР8](monitoring.md) и настраиваются отдельно.

| Файл в `k8s/chart/templates/` | Как работает |
| --- | --- |
| `deployment.yaml` | Цикл `range` берёт четыре записи из `services` и создаёт Deployment для каждой. Для Auth число копий задаёт HPA |
| `service.yaml` | Из того же списка берёт имена и порты. Метка `app` связывает каждый Service с подами |
| `configmap.yaml` | Из `settings` создаёт ConfigMap с адресами сервисов и режимом запуска |
| `migration.yaml` | Перед установкой и обновлением Helm последовательно выполняет Job для Auth, Profile и Vacancy. На первом запуске ConfigMap ещё нет, поэтому Job получает нужные настройки непосредственно из значений чарта |
| `ingress.yaml` | Передаёт Traefik правила для /api, /api-docs и /health |

На Mac из корня проекта я могу посмотреть готовые манифесты без подключения к кластеру. Значение `demo` использую только для просмотра.

```bash
helm lint k8s/storage
helm lint k8s/chart --set-string imageTag=demo
helm template vacancies k8s/chart --set-string imageTag=demo --show-only templates/service.yaml
```

Последняя команда выводит четыре готовых Service. В шаблоне `range .Values.services` перебирает список из `values.yaml`. Для каждой записи Helm подставляет её имя в `{{ .name }}` и номер порта в `{{ .port }}`. Чтобы увидеть весь релиз, уберите `--show-only templates/service.yaml`.

На работающем стенде я один раз передал существующие ресурсы под управление Helm с флагом `--take-ownership`. Перед этим я сравнил манифесты и проверил их через Kubernetes в режиме dry-run. После перехода сверил идентификаторы подов PostgreSQL и RabbitMQ, их томов и адреса Service. Все они сохранились. В обычных выпусках этот флаг не нужен.

В `k8s/storage/templates/` я описал два StatefulSet в `postgres.yaml` и `rabbitmq.yaml`. Для обоих PVC указал `helm.sh/resource-policy: keep`, чтобы Helm сохранял данные при удалении релиза. Отказ диска по-прежнему требует резервной копии.

При замене пода `postgres-0` получает прежний PVC `postgres`, а `rabbitmq-0` — PVC `rabbitmq`.
У брокера я сохранил имя узла `rabbit@rabbitmq`, с которым он записал данные на диск. Имя `rabbitmq` внутри самого брокера ведёт на него же.
Из микросервисов адреса остаются `postgres:5432` и `rabbitmq:5672`. Отдельные сервисы с `clusterIP: None` дают подам собственные DNS-имена.

Каждый StatefulSet использует один заранее созданный PVC. Оставьте `replicas: 1`. Для нескольких копий нужны отдельные тома и репликация данных.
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
restrict,command="bash ~/k8s/release.sh"
```

В Yandex Cloud я настроил [федерацию сервисных аккаунтов для GitHub](https://yandex.cloud/ru/docs/iam/tutorials/wlif-github-integration). Для воспроизведения укажите следующие значения и привяжите внешний субъект к аккаунту `bd-lab-ci`.

| Параметр | Значение для этого проекта |
| --- | --- |
| Issuer | `https://token.actions.githubusercontent.com` |
| JWKS | `https://token.actions.githubusercontent.com/.well-known/jwks` |
| Audience | `https://github.com/Ev0lu` |
| Subject | `repo:Ev0lu/ITMO-ACS-Backend-2026-A:ref:refs/heads/bd_lab_7_8` |

В GitHub → Settings → Secrets and variables → Actions добавьте в **Variables** идентификатор `bd-lab-ci` под именем `YC_CI_SA_ID`. В workflow разрешение `id-token: write` даёт задаче возможность запросить OIDC-токен. Право публикации в реестр задаётся отдельно в Yandex Cloud.

В **Secrets** проверьте `SSH_HOST`, `SSH_KNOWN_HOSTS` и `K8S_SSH_KEY`.
Если IP изменился, сверьте ключ сервера через доверенный доступ и обновите адрес и запись known_hosts.
Когда ВМ готова, задайте **переменную** `YC_DEPLOY` со значением `on`.

1. Push с изменениями приложения, API, Compose, манифеста приложения, миграций, обработчика или workflow в `bd_lab_7_8` запускает [Actions](https://github.com/Ev0lu/ITMO-ACS-Backend-2026-A/actions/workflows/cloud.yml).
2. Runner проверяет оба чарта, собирает четыре образа, запускает тестовый Compose и выполняет E2E через Newman. При выключенной переменной выпуск на этом заканчивается.
3. При включённой переменной runner входит в Yandex Container Registry через OIDC, отправляет четыре образа с тегом SHA и передаёт тот же SHA обработчику по SSH.
4. Обработчик `release.sh` забирает каталог `k8s/chart` из Git по переданному SHA. Для запуска используется временная копия. Параметр `--set-string imageTag` задаёт тег для всех контейнеров приложения и миграций.
5. Helm запускает миграции перед обновлением. Если Job завершается ошибкой, новые Deployment не применяются. После готовности подов обработчик проверяет версию Gateway и чтение вакансий через Traefik. При смене подов старый Gateway ещё может ответить кодом 200. Поэтому до 15 раз сверяю SHA с интервалом две секунды. Если нужная версия так и не ответила, Actions покажет ошибку.

Главная команда в `release.sh` запускается автоматически. `upgrade --install` создаёт первый релиз или обновляет уже установленный. `--wait` включает ожидание готовности ресурсов. Переменная `version` содержит SHA, присланный GitHub Actions.

```bash
sudo helm --kubeconfig /etc/rancher/k3s/k3s.yaml upgrade --install vacancies k8s/chart \
  -n vacancies --set-string imageTag="$version" --wait
```

При изменении `k8s/storage` проверка чарта входит в CI, но обновление хранилищ выполняю отдельно после проверки данных и резервных копий.

Если сборка нужного коммита уже прошла при выключенном деплое, после настройки ВМ повторите её через **Re-run all jobs**.
Успешная сборка с пропущенными шагами SSH подтверждает только CI.

## 5. Показать на защите

В консоли Yandex Cloud откройте Container Registry → `bd-lab`. У каждого из четырёх репозиториев тег соответствует коммиту из Actions. На ВМ я смотрю адреса образов у запущенных подов.

```bash
sudo k3s kubectl -n vacancies get pods -o 'custom-columns=NAME:.metadata.name,IMAGES:.spec.containers[*].image'
```


На ВМ я сначала показываю версии релизов. Команды запускаю по SSH от пользователя `bdlab`. В `list` у обоих статус `deployed`. В `history` видно каждое обновление приложения. По `get values` можно сверить тег с коммитом в Actions.

```bash
config=/etc/rancher/k3s/k3s.yaml
sudo helm --kubeconfig "$config" list -n vacancies
sudo helm --kubeconfig "$config" history vacancies -n vacancies
sudo helm --kubeconfig "$config" get values vacancies -n vacancies
```

Миграции видны в списке Job ещё 10 минут после завершения. Затем Kubernetes удаляет их по TTL. Проверка подов, очереди и томов доступна в любое время.

```bash
sudo k3s kubectl -n vacancies get deploy,sts,pvc,job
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

Если потребуется откат на тестовом стенде, сначала проверьте совместимость предыдущей версии приложения с текущей схемой БД. Номер нужной ревизии берите из `helm history`. На моей ВМ первые три ревизии приложения ссылаются на старый локальный реестр. Перед откатом к ним нужно запустить сохранённый контейнер `sudo docker start k3d-bd-registry`. Для ревизий из Yandex Container Registry это не требуется. Пример возврата к третьей ревизии меняет работающие поды.

```bash
sudo helm --kubeconfig /etc/rancher/k3s/k3s.yaml rollback vacancies 3 -n vacancies --wait
```

Откат приложения сохраняет релиз хранилищ и уже выполненные миграции БД.

## 6. Остановить стенд

Установите `YC_DEPLOY` в `off`. В Yandex Cloud → Compute Cloud → Виртуальные машины выберите `bd-lab` → Остановить.
Проверьте статус STOPPED. Диски сохраняются и продолжают тарифицироваться. При следующем запуске проверьте IP, реестр, K3s и готовность подов.
