import { monitoring } from "@vacancies/observability";
import { env } from "./config/env";
import express from "express";
import { errorHandler } from "./middleware/errorHandler";
import routes from "./routes";

export function createApp() {
  const app = express();

  monitoring(app, "profile", env);
  app.use(express.json());

  app.use("/api/v1", routes);
  app.use(errorHandler);

  return app;
}
