import type { Express } from "express";

export function monitoring(
  app: Express,
  service: string,
  storage?: { databaseUrl: string; rabbitmqUrl: string },
): void;
