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

## 3. Демонстрация за несколько минут

Я запускал k6 в отдельном контейнере Docker на самой ВМ. Скрипт `run.sh` узнаёт внутренний IP Traefik через kubectl.
Трафик проходит через Ingress, Gateway и микросервисы. Во время замера сервер и генератор делят два ядра.
Время отклика не включает путь от ноутбука до облака. Для других лабораторных эти параметры не нужны.

**Первый терминал на ВМ.** Проверьте стенд и запустите наблюдение. Если HPA уже включён, повторять команду hpa не обязательно.

```bash
cd ~/load-tests
bash auth.sh hpa
bash auth.sh status
bash auth.sh watch
```

**Второй терминал на ВМ.** Сначала проверьте три маршрута, затем подайте нагрузку.

```bash
cd ~/load-tests
bash run.sh smoke
bash run.sh load 50
bash run.sh spike
```

Подождите до двух минут после пика. В первом терминале следите за TARGETS и REPLICAS.
Остановите наблюдение сочетанием Ctrl+C. История событий доступна на ВМ.

```bash
sudo k3s kubectl -n vacancies describe hpa auth-service
```

В Grafana выберите последние 15 минут. Сравните «Запросы через Gateway», «Время ответа Gateway», «CPU по подам»,
«Ограничение CPU · Auth» и «Отвечающие реплики». Последняя панель считает отвечающие на /metrics экземпляры.
Обновление занимает несколько секунд. Желаемое число копий видно в HPA.

## 4. Повторить сравнение

Запускайте команды по одной. На слабом лимите k6 может вернуть код 99. Он означает нарушение заданного порога.
Сохраните вывод и переходите к следующему шагу. Для возврата к рабочим настройкам в любой момент выполните `bash auth.sh hpa`.

```bash
cd ~/load-tests
bash auth.sh baseline
bash run.sh load 10
bash run.sh load 50

bash auth.sh tuned
bash run.sh load 50

bash auth.sh hpa
bash run.sh load 50
```

| Режим | Копии Auth | Запрос CPU | Лимит CPU |
| --- | --- | --- | --- |
| baseline | 1 | 100m | 100m |
| tuned | 1 | 150m | 700m |
| hpa | от 1 до 3 | 150m на под | 700m на под |

Метрика HPA — среднее использование CPU относительно запроса. Цель 65% от 150m равна 97,5m на под.
Окно стабилизации при уменьшении числа копий составляет 45 секунд. Метрики и готовность новых подов обновляются с задержкой.

## 5. Как читать k6

| Профиль | Итерации в секунду | Время |
| --- | --- | --- |
| smoke | 5 | 10 с |
| load | 50 по умолчанию | 90 с |
| spike | 10 → 100 → 10 | 90 с, на пике 30 с |

Каждый запуск создаёт тестового кандидата. Из 50 итераций 40 выполняют поиск, 5 обновляют профиль и 5 проверяют вход.
Цели p95/p99 в миллисекундах — 300/600 для поиска, 400/800 для записи и 500/1000 для входа.
Доля HTTP-ошибок каждого пути меньше 1%. Счётчик dropped_iterations показывает, сколько запланированных итераций k6 не начал.
