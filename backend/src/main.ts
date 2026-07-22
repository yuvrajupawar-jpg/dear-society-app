import { NestFactory } from '@nestjs/core';
import { ValidationPipe } from '@nestjs/common';
import { NestExpressApplication } from '@nestjs/platform-express';
import { join } from 'path';
import { existsSync, mkdirSync } from 'fs';
import helmet from 'helmet';
import { AppModule } from './app.module';

async function bootstrap() {
  const app = await NestFactory.create<NestExpressApplication>(AppModule);
  app.setGlobalPrefix('api');
  app.use(helmet({ crossOriginResourcePolicy: false })); // allow /uploads to be fetched cross-origin
  // Restrict CORS to your app/web origins in production (comma-separated CORS_ORIGINS).
  app.enableCors({ origin: process.env.CORS_ORIGINS?.split(',') ?? true });
  app.useGlobalPipes(new ValidationPipe({ whitelist: true, transform: true }));

  const uploads = join(process.cwd(), 'uploads');
  if (!existsSync(uploads)) mkdirSync(uploads, { recursive: true });
  app.useStaticAssets(uploads, { prefix: '/uploads/' });

  // Lightweight health check for the hosting platform (Render/Railway probes this).
  app.getHttpAdapter().getInstance().get('/api/health', (_req: any, res: any) =>
    res.json({ status: 'ok', service: 'dear-society-api' }),
  );

  const port = process.env.PORT || 3000;
  await app.listen(port, '0.0.0.0'); // bind all interfaces so the platform can route to it
  // eslint-disable-next-line no-console
  console.log(`Dear Society API running on port ${port} (prefix /api)`);
}
bootstrap();
