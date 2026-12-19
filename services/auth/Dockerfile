FROM node:20-alpine AS builder
WORKDIR /app
COPY services/observability /observability
COPY services/auth/package*.json services/auth/.npmrc ./
RUN npm ci
COPY services/auth/ .
RUN npm run build

FROM node:20-alpine
WORKDIR /app
COPY services/observability /observability
COPY services/auth/package*.json services/auth/.npmrc ./
RUN npm ci --omit=dev
COPY --from=builder /app/dist ./dist
EXPOSE 3001
CMD ["node", "dist/server.js"]
