/**
 * Dev seed: a demo user + workspace with sample tasks. Run with the server up: `npm run seed`.
 * Demo login (local development only): demo@clickup.test / demo-password-123
 */
const BASE = process.env.API_URL ?? 'http://localhost:4000';
const DEMO = { email: 'demo@clickup.test', name: 'Demo User', password: 'demo-password-123' };

async function api(method, path, token, body) {
  const res = await fetch(`${BASE}/api${path}`, {
    method,
    headers: { 'content-type': 'application/json', ...(token ? { authorization: `Bearer ${token}` } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  const json = await res.json();
  if (!res.ok && res.status !== 409) throw new Error(`${method} ${path}: ${JSON.stringify(json)}`);
  return json;
}

async function main() {
  await api('POST', '/auth/signup', undefined, DEMO);
  const { data } = await api('POST', '/auth/login', undefined, { email: DEMO.email, password: DEMO.password });
  const t = data.accessToken;
  const ws = (await api('POST', '/workspaces', t, { name: 'Acme Product' })).data;
  const tree = (await api('GET', `/workspaces/${ws.id}`, t)).data;
  const listId = tree.spaces[0].lists[0].id;
  const day = (n) => new Date(Date.now() + n * 86_400_000).toISOString();
  const tasks = [
    { title: 'Design login & signup screens', status: 'done', priority: 'high', dueDate: day(-2) },
    { title: 'Set up Prisma schema', status: 'done', priority: 'normal' },
    {
      title: 'Build Board view drag & drop',
      status: 'in_progress',
      priority: 'urgent',
      dueDate: day(1),
      assigneeId: data.user.id,
    },
    { title: 'Realtime task updates via Socket.IO', status: 'in_progress', priority: 'high', dueDate: day(3) },
    { title: 'Write API docs (Swagger)', status: 'review', priority: 'low' },
    { title: 'Task detail: comments & activity', status: 'todo', priority: 'normal', dueDate: day(5) },
    { title: 'Deploy backend to Render', status: 'todo', priority: 'high', dueDate: day(-1) },
    { title: 'Publish APK for testing', status: 'todo' },
  ];
  for (const task of tasks) await api('POST', `/lists/${listId}/tasks`, t, task);
  const space = (await api('POST', `/workspaces/${ws.id}/spaces`, t, { name: 'Marketing' })).data;
  const folder = (await api('POST', `/spaces/${space.id}/folders`, t, { name: 'Launch' })).data;
  await api('POST', `/spaces/${space.id}/lists`, t, { name: 'Launch checklist', folderId: folder.id });
  console.log(`Seeded workspace "${ws.name}". Log in as ${DEMO.email}`);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
