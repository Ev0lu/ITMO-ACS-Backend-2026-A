# Запуск на компьютере

Нужны Git, Docker с Compose v2 и OpenSSL. Для Newman дополнительно нужен Node.js с npm.
Команды выполняются в терминале macOS или Linux.

```bash
git clone -b bd_lab_7_8 https://github.com/Ev0lu/ITMO-ACS-Backend-2026-A.git
cd ITMO-ACS-Backend-2026-A
```

## Первый запуск

Создайте файл .env **только для пустого стенда**. Если файл уже есть, пропустите этот блок.
Пользователи и пароли PostgreSQL сохраняются на диске при первой инициализации.

```bash
touch .env
chmod 600 .env
echo POSTGRES_USER=app >> .env
echo RABBITMQ_USER=app >> .env
for key in POSTGRES_PASSWORD RABBITMQ_PASSWORD ACCESS_TOKEN_SECRET REFRESH_TOKEN_SECRET SERVICE_TOKEN; do
  echo "$key=$(openssl rand -hex 32)" >> .env
done
echo ACCESS_TOKEN_TTL=15m >> .env
echo REFRESH_TOKEN_TTL=30d >> .env
echo COOKIE_SECURE=false >> .env
echo ALLOWED_ORIGINS=http://localhost:3000 >> .env
```

## Проверка

```bash
docker compose up -d --build
docker compose ps
curl http://localhost:3000/health
npx newman@6 run postman/vacancies.postman_collection.json -e postman/local.postman_environment.json
```

Откройте [Swagger UI](http://localhost:3000/api-docs/). Если шлюз возвращает 502, проверьте готовность приложений через `docker compose logs auth-service`.
Для остановки с сохранением баз выполните `docker compose down`.

## Сборка этого справочника

```bash
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
.venv/bin/mkdocs build --strict
.venv/bin/mkdocs serve
```

Локальный адрес справочника — [127.0.0.1:8000](http://127.0.0.1:8000/). После проверки сборки владелец репозитория может опубликовать её командой `.venv/bin/mkdocs gh-deploy --strict`.
