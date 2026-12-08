# Build context: a checkout of expense-backend-v1 (scripts/build-push.sh).
FROM node:24.22.3-alpine

ENV NODE_ENV=production
WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

COPY src ./src

USER node
EXPOSE 8080 9101
CMD ["node", "src/server.js"]
