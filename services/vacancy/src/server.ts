import "reflect-metadata";
import { AppDataSource } from "./data-source";
import { createApp } from "./app";
import { env } from "./config/env";

async function main() {
  await AppDataSource.initialize();
  console.log("Vacancy database connected");

  // В Kubernetes миграции выполняет отдельный Job до запуска реплик.
  if (process.env.AUTO_MIGRATE !== "false") {
    await AppDataSource.runMigrations();
  }

  const app = createApp();
  app.listen(env.port, () => {
    console.log(`Vacancy service listening on http://localhost:${env.port}`);
  });
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
