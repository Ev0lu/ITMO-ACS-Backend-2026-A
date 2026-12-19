FROM node:20-alpine AS builder
WORKDIR /app
COPY services/observability /observability
COPY services/profile/package*.json services/profile/.npmrc ./
RUN npm ci
COPY services/profile/ .
RUN npm run build

FROM node:20-alpine
WORKDIR /app
COPY services/observability /observability
COPY services/profile/package*.json services/profile/.npmrc ./
RUN npm ci --omit=dev
COPY --from=builder /app/dist ./dist
EXPOSE 3002
CMD ["node", "dist/server.js"]
