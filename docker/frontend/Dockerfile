# Build context: a checkout of expense-frontend-v1 (scripts/build-push.sh).
# The nginx config is NOT baked in: the chart mounts it from a ConfigMap.
FROM node:24.22.3-alpine AS build
WORKDIR /src
COPY package.json package-lock.json ./
RUN npm ci
COPY index.html vite.config.js ./
COPY public ./public
COPY src ./src
RUN npm run build

FROM nginx:1.30.8-alpine
COPY --from=build /src/dist /usr/share/nginx/html
EXPOSE 80
