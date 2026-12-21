# ЛР8. Мониторинг и нагрузка на K3s

## 1. Подключить мониторинг на ВМ

На bd-lab выполняйте команды из домашней папки, где лежит каталог `k8s`. При установке из Git используйте корень проекта. После первого выпуска выполните один раз на ВМ.

```bash
sudo k3s kubectl -n vacancies create secret generic grafana --from-literal=GF_SECURITY_ADMIN_PASSWORD="$(openssl rand -hex 18)"
sudo k3s kubectl -n vacancies create configmap monitoring --from-file=k8s/monitoring/
sudo k3s kubectl -n vacancies apply -f k8s/monitoring/stack.yaml
sudo k3s kubectl -n vacancies rollout status deployment/monitoring
sudo k3s kubectl -n vacancies apply -f k8s/hpa.yaml
sudo k3s kubectl top nodes
```

В одном поде работают четыре контейнера. Prometheus каждые 10 секунд получает метрики API и cAdvisor.
Alloy получает логи контейнеров через API Kubernetes и отправляет их в Loki с метками pod и container. Grafana запрашивает данные у Prometheus и Loki через localhost.
Метрики хранятся на томе сутки, логи Loki временные. Показатель HPA берётся отдельно из metrics-server.
В метриках cAdvisor на этой ВМ строки с именем пода и пустой меткой `container` содержат расход ресурсов всего пода. Поэтому на графиках CPU и памяти я указал `container=""`.

## 2. Открыть Grafana и API с Mac

На ВМ посмотрите внутренние адреса сервисов в колонке CLUSTER-IP.

```bash
sudo k3s kubectl -n kube-system get svc traefik
sudo k3s kubectl -n vacancies get svc grafana
```

На Mac подставьте эти два IP и публичный адрес ВМ. Оставьте терминал открытым.

```bash
ssh -N -L 3080:IP_TRAEFIK:80 -L 3300:IP_GRAFANA:3000 bdlab@IP_ВМ
```

[Swagger](http://localhost:3080/api-docs/) и [Grafana](http://localhost:3300/) доступны через SSH.
Логин Grafana — admin. Получите пароль в приватном терминале на ВМ до демонстрации экрана.

```bash
sudo k3s kubectl -n vacancies get secret grafana -o jsonpath='{.data.GF_SECURITY_ADMIN_PASSWORD}' | base64 -d
```

## 3. Дать нагрузку

На Mac с Docker Desktop при открытом туннеле выполните из корня проекта короткую проверку.

```bash
docker run --rm -i -e BASE_URL=http://host.docker.internal:3080 -e PROFILE=smoke grafana/k6:1.6.1 run --quiet - <load-tests/test.js
```

Я получил 51 HTTP-запрос с учётом регистрации, 0 ошибок, p95 203 мс и p99 275 мс. Это проверка доступности стенда под небольшой нагрузкой. Полный эксперимент с изменением ресурсов описан ниже.

Если k6 установлен непосредственно на Mac, выполните команды по очереди.
Запросы идут с компьютера через SSH, Traefik и Gateway. Время ответа k6 включает сеть и туннель.

```bash
export BASE_URL=http://127.0.0.1:3080
PROFILE=smoke k6 run load-tests/test.js
PROFILE=load k6 run load-tests/test.js
PROFILE=spike k6 run load-tests/test.js
```

| Профиль | Итерации в секунду | Время |
| --- | --- | --- |
| smoke | 5 | 10 с |
| load | 50 | 90 с |
| spike | 10 → 100 → 10 | 90 с, на пике 30 с |

Каждый запуск регистрирует отдельного тестового пользователя. На 50 итераций приходятся 40 поисков, 5 обновлений профиля и 5 входов.
Цели p95/p99 в миллисекундах — 300/600 для поиска, 400/800 для записи и 500/1000 для входа.
Доля HTTP-ошибок каждого пути меньше 1%. Пропущенных итераций быть не должно.

На ВМ наблюдайте за числом подов. Для выхода нажмите Ctrl+C.

```bash
sudo k3s kubectl -n vacancies get hpa -w
```

HPA сравнивает средний расход CPU подов Auth с 65% от запроса 150m. Это 97,5m на под.
Допускается от одной до трёх копий. Окно стабилизации при снижении — 45 секунд.
В Grafana сопоставьте CPU отдельных подов, ограничения CPU, число отвечающих реплик, задержку и ошибки Gateway.
Для просмотра логов выберите Loki и запрос `{container=~".+"}`.

## 4. Сравнить лимиты

В учебном кластере на ВМ временно оставьте одну копию Auth и задайте исходный лимит.

```bash
sudo k3s kubectl -n vacancies delete hpa auth-service --ignore-not-found
sudo k3s kubectl -n vacancies scale deployment/auth-service --replicas=1
sudo k3s kubectl -n vacancies set resources deployment/auth-service --requests=cpu=100m,memory=96Mi --limits=cpu=100m,memory=256Mi
sudo k3s kubectl -n vacancies rollout status deployment/auth-service
```

Выполните load на Mac. Сохраните показатели. На ВМ верните рабочие ресурсы и повторите тот же load с одной репликой.

```bash
sudo k3s kubectl -n vacancies set resources deployment/auth-service --requests=cpu=150m,memory=96Mi --limits=cpu=700m,memory=256Mi
sudo k3s kubectl -n vacancies rollout status deployment/auth-service
```

Включите HPA снова, дождитесь метрик CPU и запустите spike. Сравните результаты с предыдущими прогонами.

```bash
sudo k3s kubectl -n vacancies apply -f k8s/hpa.yaml
sudo k3s kubectl -n vacancies describe hpa auth-service
```
