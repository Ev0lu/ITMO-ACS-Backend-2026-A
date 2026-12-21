# Как проходит запрос

```mermaid
flowchart TD
  C[Клиент] --> N[nginx на ВМ] --> T[Traefik Ingress] --> G[Gateway · 3000]
  G --> A[Auth · 3001]
  G --> P[Profile · 3002]
  G --> V[Vacancy · 3003]
  A --> AD[(auth_db)]
  P --> PD[(profile_db)]
  V --> VD[(vacancy_db)]
  A -. user.registered .-> Q[RabbitMQ]
  Q -. profile.user-registered .-> P
  V -. vacancy.published .-> Q
```

Локально клиент сразу обращается к Gateway. В облаке только nginx принимает внешние запросы на порт 80.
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

```mermaid
erDiagram
  users ||--o{ refresh_sessions : sessions
  users ||..o| candidate_profiles : user_id
  users ||..o{ resumes : user_id
  resumes ||--o| resume_summaries : summary
  resumes ||--o{ resume_skills : skills
  skills ||--o{ resume_skills : resumes
  companies ||--o{ vacancies : company_id
```

**auth_db** хранит пользователей и сессии обновления, **profile_db** хранит профили, резюме,
описания и навыки, **vacancy_db** хранит компании и вакансии. Пунктир показывает связь между базами
по UUID пользователя. PostgreSQL не проверяет её внешним ключом между базами.

## События RabbitMQ

1. Auth публикует `user.registered` в topic exchange `vacancies.events`. Сообщение содержит event, timestamp и payload с user_id, role, full_name и email.
2. Брокер направляет сообщение в очередь `profile.user-registered`. Profile для роли candidate вызывает ensureProfile и подтверждает обработку через ack. При исключении выполняется nack без повтора. Поэтому после ошибки стоит сверить наличие профиля.
3. Vacancy отправляет `vacancy.published` с идентификаторами вакансии и компании, названием, отраслью и статусом. Подписчика в текущем проекте нет. Без связанной очереди сообщение не сохраняется для будущих подписчиков.
