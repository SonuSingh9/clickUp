/**
 * End-to-end smoke test against a running server: `npm run dev` then `npm run smoke`.
 * Uses fresh random emails so it can run against any dev DB.
 */
import { io } from 'socket.io-client';

const BASE = process.env.API_URL ?? 'http://localhost:4000';
let passed = 0;

function check(cond, msg) {
  if (!cond) throw new Error(`FAIL: ${msg}`);
  passed++;
  console.log(`  ✓ ${msg}`);
}

async function api(method, path, token, body) {
  const res = await fetch(`${BASE}/api${path}`, {
    method,
    headers: { 'content-type': 'application/json', ...(token ? { authorization: `Bearer ${token}` } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  return { status: res.status, json: await res.json() };
}

async function main() {
  const tag = Math.random().toString(36).slice(2, 8);
  const a = await api('POST', '/auth/signup', undefined, {
    email: `a-${tag}@test.dev`,
    name: 'Alice',
    password: 'password123',
  });
  check(a.status === 201 && a.json.data.accessToken, 'signup A');
  const b = await api('POST', '/auth/signup', undefined, {
    email: `b-${tag}@test.dev`,
    name: 'Bob',
    password: 'password123',
  });
  check(b.status === 201, 'signup B');
  const tokA = a.json.data.accessToken;
  const tokB = b.json.data.accessToken;

  check(
    (await api('POST', '/auth/signup', undefined, { email: `a-${tag}@test.dev`, name: 'x', password: 'password123' }))
      .status === 409,
    'duplicate email rejected',
  );
  check(
    (await api('POST', '/auth/login', undefined, { email: `a-${tag}@test.dev`, password: 'wrong-pass' })).status ===
      401,
    'bad password rejected',
  );
  check((await api('GET', '/auth/me', 'garbage')).status === 401, 'bad token rejected');
  check((await api('GET', '/auth/me', tokA)).json.data.name === 'Alice', 'GET /me');

  const ws = await api('POST', '/workspaces', tokA, { name: 'Acme' });
  check(ws.status === 201 && ws.json.data.role === 'owner', 'create workspace');
  const wsId = ws.json.data.id;
  const tree = await api('GET', `/workspaces/${wsId}`, tokA);
  const listId = tree.json.data.spaces[0].lists[0].id;
  check(listId, 'workspace tree has starter space + list');

  check((await api('GET', `/workspaces/${wsId}`, tokB)).status === 404, 'non-member cannot read workspace');
  check(
    (await api('POST', `/workspaces/${wsId}/members`, tokA, { email: `b-${tag}@test.dev` })).status === 201,
    'invite B',
  );
  check((await api('GET', `/workspaces/${wsId}/members`, tokB)).json.data.length === 2, 'B sees 2 members');
  check(
    (await api('POST', `/workspaces/${wsId}/spaces`, tokB, { name: 'Nope' })).status === 403,
    'member cannot create space',
  );

  // Realtime: B listens, A creates a task.
  const sock = io(BASE, { auth: { token: tokB }, transports: ['websocket'] });
  await new Promise((resolve, reject) => {
    sock.on('connect_error', reject);
    sock.on('connect', () =>
      sock.emit('workspace:join', wsId, (r) => (r.ok ? resolve() : reject(new Error('join failed')))),
    );
  });
  const gotCreated = new Promise((resolve) => sock.once('task:created', resolve));

  const t1 = await api('POST', `/lists/${listId}/tasks`, tokA, {
    title: 'Design login screen',
    description: 'Figma mockups for auth',
    priority: 'high',
    assigneeId: b.json.data.user.id,
  });
  check(t1.status === 201 && t1.json.data.assignee.name === 'Bob', 'create task with assignee');
  const evt = await Promise.race([
    gotCreated,
    new Promise((_, r) => setTimeout(() => r(new Error('no realtime event')), 3000)),
  ]);
  check(evt.task.id === t1.json.data.id, 'B received task:created over socket');

  const t2 = await api('POST', `/lists/${listId}/tasks`, tokB, { title: 'Write API docs', status: 'in_progress' });
  check(t2.status === 201, 'B creates task');
  check(
    (await api('POST', `/lists/${listId}/tasks`, tokA, { title: '' })).status === 400,
    'validation error on empty title',
  );

  const sub = await api('POST', `/lists/${listId}/tasks`, tokA, { title: 'Subtask 1', parentTaskId: t1.json.data.id });
  check(sub.status === 201, 'create subtask');

  const listed = await api('GET', `/lists/${listId}/tasks`, tokA);
  check(listed.json.data.length === 2 && listed.json.meta.total === 2, 'list returns top-level tasks only');
  check(
    (await api('GET', `/lists/${listId}/tasks?status=in_progress`, tokA)).json.data.length === 1,
    'filter by status',
  );

  const upd = await api('PATCH', `/tasks/${t1.json.data.id}`, tokA, { status: 'done' });
  check(upd.json.data.status === 'done', 'update status');
  const detail = await api('GET', `/tasks/${t1.json.data.id}`, tokA);
  check(detail.json.data.subtasks.length === 1, 'task detail includes subtasks');

  check(
    (await api('POST', `/tasks/${t1.json.data.id}/comments`, tokB, { body: 'Looks good!' })).status === 201,
    'comment',
  );
  check(
    (await api('GET', `/tasks/${t1.json.data.id}/comments`, tokA)).json.data[0].user.name === 'Bob',
    'list comments',
  );
  const act = await api('GET', `/tasks/${t1.json.data.id}/activity`, tokA);
  check(
    act.json.data.some((x) => x.action === 'status_changed'),
    'activity log records status change',
  );

  const search = await api('GET', `/workspaces/${wsId}/search?q=figm`, tokA);
  check(search.json.data[0]?.id === t1.json.data.id, 'full-text prefix search');

  check((await api('DELETE', `/tasks/${t1.json.data.id}`, tokB)).status === 403, "member cannot delete others' task");
  check((await api('DELETE', `/tasks/${t1.json.data.id}`, tokA)).status === 200, 'creator deletes task');

  const r1 = await api('POST', '/auth/refresh', undefined, { refreshToken: a.json.data.refreshToken });
  check(r1.status === 200 && r1.json.data.refreshToken, 'refresh token');
  check(
    (await api('POST', '/auth/refresh', undefined, { refreshToken: a.json.data.refreshToken })).status === 401,
    'old refresh token rotated out',
  );

  sock.close();
  console.log(`\nAll ${passed} checks passed.`);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
