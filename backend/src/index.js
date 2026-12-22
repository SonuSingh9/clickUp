import { createServer } from 'http';
import { createApp } from './app.js';
import { config } from './config.js';
import { initRealtime } from './realtime.js';

const server = createServer(createApp());
initRealtime(server);
server.listen(config.port, () => {
  console.log(`API listening on http://localhost:${config.port} (docs at /docs)`);
});
