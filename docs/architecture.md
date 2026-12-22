# Как проходит запрос

![Запросы и события](services.svg)

[Исходник Mermaid](services.mmd)

Локально клиент сразу обращается к Gateway. На ВМ с K3s внешний HTTP приходит на порт 80. ServiceLB направляет его в Traefik, а тот выбирает Gateway по правилам Ingress.
Внутри кластера по имени Service, например `profile-service:3002`, доступны только готовые поды.
Profile и Vacancy также обращаются к Auth через внутренний API с сервисным токеном.

| Владелец | Маршруты после /api/v1 | Переменные окружения |
| --- | --- | --- |
| Gateway | Все публичные | AUTH_SERVICE_URL, PROFILE_SERVICE_URL, VACANCY_SERVICE_URL, ALLOWED_ORIGINS, OPENAPI_PATH, RELEASE |
| Auth | /auth, GET /me | REFRESH_TOKEN_SECRET, ACCESS_TOKEN_TTL, REFRESH_TOKEN_TTL, COOKIE_SECURE |
| Profile | /me/profile, /me/resumes | AUTH_SERVICE_URL |
| Vacancy | /vacancies, /employer | AUTH_SERVICE_URL |

Все процессы читают PORT и NODE_ENV. Для трёх прикладных сервисов нужны DATABASE_URL,
RABBITMQ_URL, ACCESS_TOKEN_SECRET и SERVICE_TOKEN. Строка подключения к базе у каждого своя.

## Таблицы PostgreSQL

![Связи таблиц](data.svg)

[Исходник Mermaid](data.mmd)

**auth_db** хранит пользователей и сессии обновления, **profile_db** хранит профили, резюме,
описания и навыки, **vacancy_db** хранит компании и вакансии. Пунктир показывает связь между базами
по UUID пользователя. PostgreSQL не проверяет её внешним ключом между базами.

## События RabbitMQ

1. Auth публикует `user.registered` в topic exchange `vacancies.events`. Сообщение содержит event, timestamp и payload с user_id, role, full_name и email.
2. Брокер направляет сообщение в очередь `profile.user-registered`. Profile для роли candidate вызывает ensureProfile и подтверждает обработку через ack. При исключении выполняется nack без повтора. Поэтому после ошибки стоит сверить наличие профиля.
3. Vacancy отправляет `vacancy.published` с идентификаторами вакансии и компании, названием, отраслью и статусом. Подписчика в текущем проекте нет. Без связанной очереди сообщение не сохраняется для будущих подписчиков.
