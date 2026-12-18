FROM node:22-bookworm-slim AS dependencies
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev

FROM node:22-bookworm-slim
WORKDIR /app
ENV NODE_ENV=production
COPY --from=dependencies /app/node_modules ./node_modules
COPY package.json server.js ./
COPY config/secrets.js ./config/secrets.js
USER 1000:1000
EXPOSE 5000
CMD ["node", "server.js"]
