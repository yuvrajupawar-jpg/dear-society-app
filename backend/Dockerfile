FROM node:20-slim
WORKDIR /app

# poppler-utils provides pdftoppm (PDF -> image) used by the OCR pipeline.
# openssl + ca-certificates are needed by the Prisma query engine.
RUN apt-get update \
  && apt-get install -y --no-install-recommends poppler-utils openssl ca-certificates \
  && rm -rf /var/lib/apt/lists/*

COPY package*.json ./
RUN npm install

COPY . .
RUN npx prisma generate && npm run build

EXPOSE 3000
# start.sh applies the schema, seeds once, then starts the API.
CMD ["sh", "start.sh"]
