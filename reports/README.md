# Отчёты по курсу

**Вариант:** сайт поиска работы  
**Стек:** Express, TypeORM, PostgreSQL, JWT, OpenAPI, Postman, RabbitMQ, Docker

## Блок 1. Монолит (отчёты по первому этапу)

| Работа | Файл | Статус |
|--------|------|--------|
| ДЗ1 — проектирование БД | [hw01-database-design.md](hw01-database-design.md) | реализовано |
| ДЗ2 — проектирование API | [hw02-api-design.md](hw02-api-design.md) | реализовано |
| ДЗ3 — тестирование Postman | [hw03-postman-testing.md](hw03-postman-testing.md) | реализовано |
| ЛР1 — REST API | [lab01-rest-api.md](lab01-rest-api.md) | реализовано |

Код первого этапа был в одном приложении; при ЛР2 перенесён в `services/`.

## Блок 2. Микросервисы и инфраструктура

| Работа | Файл | Статус |
|--------|------|--------|
| ДЗ4 — дизайн микросервисов | [hw04-microservices-design.md](hw04-microservices-design.md) | реализовано |
| ЛР2 — реализация микросервисов | [lab02-microservices.md](lab02-microservices.md) | реализовано |
| ДЗ5 — очереди сообщений | [hw05-message-queues.md](hw05-message-queues.md) | реализовано |
| ЛР3 — Docker | [lab03-docker.md](lab03-docker.md) | реализовано |

## Блок 4. Облако, документация и производительность

[Справочник проекта](https://ev0lu.github.io/ITMO-ACS-Backend-2026-A/) · [Postman](https://www.postman.com/satellite-technologist-83056780-s-team/bd-lab-vacancies/documentation/36693889-2f057083-1323-466e-a2de-6d40fc975c0c) · [Обновление через Helm](https://github.com/Ev0lu/ITMO-ACS-Backend-2026-A/actions/runs/50932071082)

После замеров и подготовки отчётов я перевёл ЛР7 и ДЗ8 на Helm и Yandex Container Registry. Актуальные пути к чартам, схема выпуска и команды для защиты собраны в [инструкции](../docs/cloud.md).

| Работа | Исходники | Отчёт |
| --- | --- | --- |
| ЛР7 | [Kubernetes](../k8s/) | [DOCX](ЛР7_Никифоров%20Максим_БР1.1.docx) · [PDF](../БР1.1/Никифоров%20Максим/labs/lab7/ЛР7_Никифоров%20Максим_БР1.1.pdf) |
| ДЗ8 | [GitHub Actions](../.github/workflows/cloud.yml) | [DOCX](ДЗ8_Никифоров%20Максим_БР1.1.docx) · [PDF](../БР1.1/Никифоров%20Максим/homeworks/hw8/ДЗ8_Никифоров%20Максим_БР1.1.pdf) |
| ДЗ9 | [Документация](../docs/) | [DOCX](ДЗ9_Никифоров%20Максим_БР1.1.docx) · [PDF](../БР1.1/Никифоров%20Максим/homeworks/hw9/ДЗ9_Никифоров%20Максим_БР1.1.pdf) |
| ДЗ10 | [Профили k6](../load-tests/) | [DOCX](ДЗ10_Никифоров%20Максим_БР1.1.docx) · [PDF](../БР1.1/Никифоров%20Максим/homeworks/hw10/ДЗ10_Никифоров%20Максим_БР1.1.pdf) |
| ЛР8 | [Grafana и HPA](../k8s/hpa.yaml) | [DOCX](ЛР8_Никифоров%20Максим_БР1.1.docx) · [PDF](../БР1.1/Никифоров%20Максим/labs/lab8/ЛР8_Никифоров%20Максим_БР1.1.pdf) |

### Какие файлы открыть на защите

| Работа | С чего начать | Что показать дальше |
| --- | --- | --- |
| ЛР7 | [Первый запуск](../k8s/init.sh) и [настройки приложения](../k8s/chart/values.yaml) | [Шаблоны Helm](../k8s/chart/templates/) создают Deployment, Service, Ingress, ConfigMap и задания миграций. [Отдельный чарт](../k8s/storage/) хранит настройки PostgreSQL и RabbitMQ. [Доступ к реестру](../k8s/registry/) нужен для скачивания образов. |
| ДЗ8 | [GitHub Actions](../.github/workflows/cloud.yml) | [Выпуск на ВМ](../k8s/release.sh) обновляет чарт ЛР7. Папка E2E из [Postman](../postman/) проверяет сценарий пользователя до публикации образов. |
| ДЗ9 | [Публичный OpenAPI](../api/openapi.yaml), [внутренний API](../docs/internal-openapi.yaml) и [Postman](../postman/) | [Настройки MkDocs](../mkdocs.yml), [зависимости](../requirements.txt), [страницы и схемы](../docs/). |
| ДЗ10 | [Сценарии, профили и пороги k6](../load-tests/test.js) | [Compose для k6](../load-tests/compose.yml) и [запуск на ВМ](../load-tests/run.sh). |
| ЛР8 | [Автомасштабирование](../k8s/hpa.yaml), [дашборд](../k8s/monitoring/dashboard.json) | [Мониторинг K3s](../k8s/monitoring/), [сравнение лимитов Auth](../load-tests/auth.sh), [результаты](load-results.csv). Для демонстрации используется сценарий ДЗ10. |

### Как показать ЛР8

На Mac откройте [demo.command](../load-tests/demo.command) в Finder или выполните `./load-tests/demo.command` из корня проекта. [Инструкция для защиты](../load-tests/README.md).

На одной ВМ с K3s я сравнил три режима при 50 итерациях/с. Время p95 отражает задержку со стороны k6.

| Режим Auth | Фактические запросы/с | p95 | HTTP-ошибки | Пропуски k6 |
| --- | ---: | ---: | ---: | ---: |
| 1 под, лимит 100m | 14,49 | 40,26 с | 81 | 2 727 |
| 1 под, лимит 700m | 49,44 | 1,00 с | 0 | 32 |
| HPA, 3 пода по 700m | 49,23 | 1,30 с | 0 | 48 |

Повышение лимита CPU устранило ошибки входа и записи. Все поды делили два ядра с генератором нагрузки. При 50 итерациях/с ни один режим не выполнил все пороги ДЗ10.

При всплеске HPA изменил число копий Auth по схеме 1 → 3 → 2 → 1. В дополнительном тесте на 20 итерациях/с с тремя уже готовыми подами я получил 1 802 запроса без ошибок и пропусков. p95 составил 145 мс, p99 — 172 мс. Это один 90-секундный прогон.

[Все девять замеров k6 за 21 декабря 2026 года](load-results.csv). Время указано по Москве. Код 0 означает выполнение всех порогов, 99 — нарушение хотя бы одного.

## Артефакты

| Артефакт | Путь |
|----------|------|
| Код | [`services/`](../services/) |
| OpenAPI (публичный) | [`api/openapi.yaml`](../api/openapi.yaml) |
| OpenAPI (internal) | [`docs/internal-openapi.yaml`](../docs/internal-openapi.yaml) |
| Postman | [`postman/`](../postman/) |
| Docker | [`docker-compose.yml`](../docker-compose.yml) |

## Функции варианта

| Функция | Эндпоинт |
|---------|----------|
| Вход | `POST /api/v1/auth/login` |
| Регистрация | `POST /api/v1/auth/register` |
| ЛК пользователя (резюме) | `/api/v1/me/*` |
| Поиск вакансий | `GET /api/v1/vacancies` |
| Детали вакансии | `GET /api/v1/vacancies/:id` |
| ЛК работодателя | `/api/v1/employer/*` |
