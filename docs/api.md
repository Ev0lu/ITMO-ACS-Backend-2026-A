# API и Postman

[Открыть справочник Postman](https://www.postman.com/satellite-technologist-83056780-s-team/bd-lab-vacancies/documentation/36693889-2f057083-1323-466e-a2de-6d40fc975c0c) · [Скачать коллекцию и окружения](https://github.com/Ev0lu/ITMO-ACS-Backend-2026-A/tree/bd_lab_7_8/postman)

Импортируйте три JSON-файла из папки postman. Выберите **local** для localhost:3000 или **cloud** для [туннеля](monitoring.md) на localhost:3080.
Запускайте **E2E** целиком. Коллекция создаёт случайные email и пароль, сохраняет accessToken из ответа, передаёт Bearer JWT и подставляет resumeId.
Проверка удаляет тестовое резюме и завершает сессию. Тестовые учётные записи остаются в БД.

Папка **Ошибки** идёт после **Vacancy**. Она использует токен работодателя для проверки ответа 403.
Отсутствие токена даёт 401, обращение к удалённому резюме даёт 404. В каждом запросе сохранён пример ответа.

## Публичный контракт

На этой странице спецификация доступна для чтения. Для отправки запроса откройте
[Swagger в облаке](http://89.169.155.53/api-docs/) или [локальный Swagger](http://localhost:3000/api-docs/), выберите GET /api/v1/vacancies → Try it out → Execute.
Для закрытых методов получите access_token через вход, нажмите Authorize и вставьте токен без слова Bearer.

<swagger-ui src="openapi.yaml"/>

## Внутренние методы

Доступны сервисам внутри сети. Gateway не публикует маршруты /internal.

<swagger-ui src="internal-openapi.yaml"/>
