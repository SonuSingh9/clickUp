import cors from 'cors';
import express from 'express';
import swaggerUi from 'swagger-ui-express';
import { config } from './config.js';
import { requireAuth } from './middleware/auth.js';
import { errorHandler } from './middleware/error.js';
import { openapi } from './openapi.js';
import { authRouter } from './routes/auth.js';
import { searchRouter } from './routes/search.js';
import { taskRouter } from './routes/tasks.js';
import { workspaceRouter } from './routes/workspaces.js';

export function createApp() {
  const app = express();
  app.use(cors({ origin: config.corsOrigin }));
  app.use(express.json({ limit: '1mb' }));

  app.get('/health', (_req, res) => {
    res.json({ ok: true });
  });
  app.use('/docs', swaggerUi.serve, swaggerUi.setup(openapi));
  app.get('/openapi.json', (_req, res) => {
    res.json(openapi);
  });

  app.use('/api/auth', authRouter);
  app.use('/api', requireAuth, workspaceRouter, taskRouter, searchRouter);

  app.use((_req, res) => {
    res.status(404).json({ error: { code: 'not_found', message: 'Route not found' } });
  });
  app.use(errorHandler);
  return app;
}
