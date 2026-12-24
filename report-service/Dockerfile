FROM node:26.15.0-alpine@sha256:df75aada7d777a1df91caffb68473c444bd6c9704280d878e6d66b4f638a58d3 AS packages
WORKDIR /app
RUN npm install --global pnpm@10.28.0
COPY package.json pnpm-lock.yaml ./
RUN pnpm install --prod --frozen-lockfile

FROM node:26.15.0-alpine@sha256:df75aada7d777a1df91caffb68473c444bd6c9704280d878e6d66b4f638a58d3
WORKDIR /app
# The service runs one file with node, so nothing that installs packages stays in the image.
RUN rm -rf /usr/local/lib/node_modules /usr/local/bin/npm /usr/local/bin/npx /opt/yarn* /usr/local/bin/yarn*
COPY --from=packages /app/node_modules node_modules
COPY package.json ./
COPY src src
RUN rm src/*.test.ts src/testing.ts src/testflight.ts src/testflight-main.ts src/apple-example.json
USER node
CMD ["node", "src/main.ts"]
