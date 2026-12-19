import { monitoring } from "@vacancies/observability";
import { env } from "./config/env";
import express from "express";
import { errorHandler } from "./middleware/errorHandler";
import routes from "./routes";
import internalRoutes from "./routes/internal";

export function createApp() {
  const app = express();

  monitoring(app, "vacancy", env);
  app.use(express.json());

  app.use("/api/v1", routes);
  app.use("/internal", internalRoutes);
  app.use(errorHandler);

  return app;
}
