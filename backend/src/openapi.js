/**
 * Hand-written OpenAPI 3 spec, served at /docs. The Flutter client's http calls follow this.
 * Kept compact: every endpoint lists its method, path, auth and body fields.
 */

const endpoints = {
  '/auth/signup': {
    post: {
      summary: 'Create account',
      public: true,
      body: { email: 'string', name: 'string', password: 'string (min 8)' },
    },
  },
  '/auth/login': {
    post: {
      summary: 'Login, returns { user, accessToken, refreshToken }',
      public: true,
      body: { email: 'string', password: 'string' },
    },
  },
  '/auth/refresh': {
    post: { summary: 'Rotate refresh token, returns new token pair', public: true, body: { refreshToken: 'string' } },
  },
  '/auth/logout': { post: { summary: 'Revoke refresh token', public: true, body: { refreshToken: 'string' } } },
  '/auth/me': { get: { summary: 'Current user' } },
  '/workspaces': {
    get: { summary: "List the user's workspaces (with role)" },
    post: { summary: 'Create workspace (creator becomes owner)', body: { name: 'string' } },
  },
  '/workspaces/{id}': {
    get: { summary: 'Workspace with sidebar tree: spaces > folders > lists' },
    patch: { summary: 'Rename (admin+)', body: { name: 'string' } },
    delete: { summary: 'Delete (owner)' },
  },
  '/workspaces/{id}/members': {
    get: { summary: 'List members' },
    post: { summary: 'Add member by email (admin+)', body: { email: 'string', role: 'admin|member' } },
  },
  '/workspaces/{id}/members/{userId}': {
    patch: { summary: 'Change role (admin+)', body: { role: 'admin|member' } },
    delete: { summary: 'Remove member (admin+, or self to leave)' },
  },
  '/workspaces/{id}/spaces': { post: { summary: 'Create space (admin+)', body: { name: 'string', color: 'string?' } } },
  '/workspaces/{id}/search': { get: { summary: 'Full-text task search', query: ['q'] } },
  '/spaces/{id}': {
    patch: { summary: 'Update space', body: { name: 'string?', color: 'string?' } },
    delete: { summary: 'Delete space' },
  },
  '/spaces/{id}/folders': { post: { summary: 'Create folder (admin+)', body: { name: 'string' } } },
  '/spaces/{id}/lists': { post: { summary: 'Create list (admin+)', body: { name: 'string', folderId: 'uuid?' } } },
  '/folders/{id}': {
    patch: { summary: 'Rename folder', body: { name: 'string' } },
    delete: { summary: 'Delete folder' },
  },
  '/lists/{id}': {
    get: { summary: 'List details' },
    patch: { summary: 'Rename list', body: { name: 'string' } },
    delete: { summary: 'Delete list' },
  },
  '/lists/{id}/tasks': {
    get: {
      summary: 'Tasks in a list (paginated, meta: {page,pageSize,total})',
      query: [
        'status (comma list)',
        'assigneeId',
        'priority',
        'parentTaskId',
        'sort=position|dueDate|createdAt|updatedAt|title',
        'order=asc|desc',
        'page',
        'pageSize',
      ],
    },
    post: {
      summary: 'Create task (or subtask via parentTaskId)',
      body: {
        title: 'string',
        description: 'string?',
        status: 'todo|in_progress|review|done',
        priority: 'urgent|high|normal|low?',
        assigneeId: 'uuid?',
        dueDate: 'ISO date?',
        parentTaskId: 'uuid?',
        position: 'number?',
      },
    },
  },
  '/tasks/{id}': {
    get: { summary: 'Task with subtasks, attachments' },
    patch: {
      summary: 'Update any task field (also listId to move)',
      body: {
        title: 'string?',
        status: 'string?',
        priority: 'string?',
        assigneeId: 'uuid?',
        dueDate: 'date?',
        position: 'number?',
        listId: 'uuid?',
      },
    },
    delete: { summary: 'Delete (creator or admin+)' },
  },
  '/tasks/{id}/comments': {
    get: { summary: 'Comments (paginated)', query: ['page', 'pageSize'] },
    post: { summary: 'Add comment', body: { body: 'string' } },
  },
  '/tasks/{id}/activity': { get: { summary: 'Activity log (latest 100)' } },
  '/comments/{id}': { delete: { summary: 'Delete comment (author or admin+)' } },
};

const paths = {};
for (const [path, ops] of Object.entries(endpoints)) {
  paths[path] = {};
  for (const [method, op] of Object.entries(ops)) {
    const params = [...path.matchAll(/\{(\w+)\}/g)].map((m) => ({
      name: m[1],
      in: 'path',
      required: true,
      schema: { type: 'string' },
    }));
    for (const q of op.query ?? [])
      params.push({
        name: q.split(/[ =]/)[0],
        in: 'query',
        required: false,
        schema: { type: 'string' },
        description: q,
      });
    paths[path][method] = {
      summary: op.summary,
      ...(op.public ? { security: [] } : {}),
      parameters: params,
      ...(op.body
        ? {
            requestBody: {
              content: {
                'application/json': {
                  schema: {
                    type: 'object',
                    properties: Object.fromEntries(
                      Object.entries(op.body).map(([k, d]) => [k, { type: 'string', description: d }]),
                    ),
                  },
                },
              },
            },
          }
        : {}),
      responses: { 200: { description: '{ data, meta? }' }, '4XX': { description: '{ error: { code, message } }' } },
    };
  }
}

export const openapi = {
  openapi: '3.0.3',
  info: {
    title: 'ClickUp-style API',
    version: '0.1.0',
    description:
      'All responses: { data, meta? } or { error: { code, message } }. Realtime: Socket.IO with auth { token: accessToken }; emit "workspace:join" (workspaceId). Server events: task:created, task:updated, task:deleted, comment:created, comment:deleted, workspace:updated, presence.',
  },
  servers: [{ url: '/api' }],
  components: { securitySchemes: { bearer: { type: 'http', scheme: 'bearer', bearerFormat: 'JWT' } } },
  security: [{ bearer: [] }],
  paths,
};
