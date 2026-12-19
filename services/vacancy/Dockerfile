FROM node:20-alpine AS builder
WORKDIR /app
COPY services/observability /observability
COPY services/vacancy/package*.json services/vacancy/.npmrc ./
RUN npm ci
COPY services/vacancy/ .
RUN npm run build

FROM node:20-alpine
WORKDIR /app
COPY services/observability /observability
COPY services/vacancy/package*.json services/vacancy/.npmrc ./
RUN npm ci --omit=dev
COPY --from=builder /app/dist ./dist
EXPOSE 3003
CMD ["node", "dist/server.js"]
