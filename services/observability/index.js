const client = require("prom-client");

function monitoring(app, service, storage) {
  const register = new client.Registry();
  client.collectDefaultMetrics({ register, prefix: "app_" });

  const requests = new client.Counter({
    name: "app_http_requests_total",
    help: "Завершённые HTTP-запросы к API",
    labelNames: ["method", "route", "status"],
    registers: [register],
  });
  const duration = new client.Histogram({
    name: "app_http_request_duration_seconds",
    help: "Длительность HTTP-запроса к API в секундах",
    labelNames: ["method", "route"],
    buckets: [0.01, 0.05, 0.1, 0.3, 0.5, 1, 2, 5],
    registers: [register],
  });

  // Проверки мониторинга и загрузка Swagger не входят в трафик API.
  app.get("/metrics", async (_req, res, next) => {
    try {
      const metrics = await register.metrics();
      res.type(register.contentType);
      res.end(metrics);
    } catch (error) {
      next(error);
    }
  });

  // Для чтения вакансий очередь не требуется. Её проверяем в /health.
  app.get("/ready", async (_req, res) => {
    const ready = !storage || await checkDb(storage.databaseUrl);
    res.sendStatus(ready ? 200 : 503);
  });

  app.get("/health", async (_req, res) => {
    // Blackbox проверяет каждый сервис отдельно. У шлюза нет БД и очереди.
    if (!storage) return res.json({ service, status: "ok", version: process.env.RELEASE });

    const checks = await checkStorage(storage);
    const ok = Object.values(checks).every(Boolean);
    res.status(ok ? 200 : 503).json({ service, status: ok ? "ok" : "degraded", checks });
  });

  app.use(["/api/v1", "/internal"], (req, res, next) => {
    const stop = duration.startTimer();
    res.once("finish", () => {
      // Берём шаблон маршрута или префикс прокси. ID и строка запроса не нужны.
      const route = (req.baseUrl || "") + (req.route?.path || "") || "unmatched";
      const labels = { method: req.method, route };
      requests.inc({ ...labels, status: String(res.statusCode) });
      stop(labels);
      if (res.statusCode >= 500) console.error("ERROR", req.method, route, res.statusCode);
    });
    next();
  });
}

async function checkDb(databaseUrl) {
  // Таймауты проверки не затрагивают запросы приложения через TypeORM.
  const { Client } = require("pg");
  const db = new Client({
    connectionString: databaseUrl,
    connectionTimeoutMillis: 1500,
    query_timeout: 1500,
  });
  try {
    await db.connect();
    await db.query("SELECT 1");
    return true;
  } catch {
    return false;
  } finally {
    await db.end();
  }
}

async function checkQueue(rabbitmqUrl) {
  try {
    const amqp = require("amqplib");
    const connection = await amqp.connect(rabbitmqUrl, { timeout: 1500 });
    await connection.close();
    return true;
  } catch {
    return false;
  }
}

async function checkStorage({ databaseUrl, rabbitmqUrl }) {
  const [db, queue] = await Promise.all([
    checkDb(databaseUrl),
    checkQueue(rabbitmqUrl),
  ]);
  return { db, queue };
}

module.exports = { monitoring };
