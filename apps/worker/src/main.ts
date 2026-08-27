import { Logger } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';

import { AppModule } from './app/app.module';

/**
 * Blocks until the process is asked to stop.
 *
 * Nest's shutdown hooks are plain signal listeners, and Node does not count
 * those as work in progress — with nothing else pending the process would exit
 * with code 0 the moment `bootstrap()` returned. A ref'd timer keeps the event
 * loop alive until a signal arrives. From stage 6 the Kafka consumers and
 * BullMQ processors hold the loop open themselves and this can go.
 */
function untilShutdown(): Promise<NodeJS.Signals> {
  return new Promise((resolve) => {
    const keepAlive = setInterval(() => undefined, 1 << 30);
    const stop = (signal: NodeJS.Signals) => {
      clearInterval(keepAlive);
      resolve(signal);
    };
    process.once('SIGINT', stop);
    process.once('SIGTERM', stop);
  });
}

async function bootstrap() {
  const app = await NestFactory.createApplicationContext(AppModule);
  app.enableShutdownHooks();
  Logger.log('🛠️ Worker is running');

  const signal = await untilShutdown();
  Logger.log(`Received ${signal}, shutting down`);
  await app.close();
}

bootstrap();
