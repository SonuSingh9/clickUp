import { Router } from 'express';
import { Prisma } from '@prisma/client';
import { z } from 'zod';
import { prisma } from '../lib/prisma.js';
import { HttpError, forbidden, ok, pagination, parse } from '../lib/http.js';
import { atLeast, requireRole, workspaceOfList, workspaceOfTask } from '../lib/access.js';
import { emitToWorkspace } from '../realtime.js';

export const taskRouter = Router();

export const STATUSES = ['todo', 'in_progress', 'review', 'done'];
export const PRIORITIES = ['urgent', 'high', 'normal', 'low'];

const taskInclude = {
  assignee: { select: { id: true, name: true, email: true } },
  _count: { select: { subtasks: true, comments: true } },
};

const editable = {
  title: z.string().trim().min(1).max(500),
  description: z.string().max(50_000).nullable(),
  status: z.enum(STATUSES),
  priority: z.enum(PRIORITIES).nullable(),
  assigneeId: z.string().uuid().nullable(),
  dueDate: z.coerce.date().nullable(),
  position: z.number(),
  customValues: z.record(z.string(), z.unknown()).nullable(),
};

async function assertAssignable(workspaceId, assigneeId) {
  if (!assigneeId) return;
  const m = await prisma.workspaceMember.findUnique({
    where: { userId_workspaceId: { userId: assigneeId, workspaceId } },
  });
  if (!m) throw new HttpError(400, 'validation_error', 'Assignee is not a member of this workspace');
}

const jsonValue = (v) => (v === null ? Prisma.DbNull : v);

// ---------- List tasks (filter/sort/paginate) ----------

const listQuery = pagination.extend({
  status: z.string().optional(), // comma separated
  assigneeId: z.string().uuid().optional(),
  priority: z.enum(PRIORITIES).optional(),
  parentTaskId: z.string().uuid().optional(), // omit => top-level tasks only
  sort: z.enum(['position', 'dueDate', 'createdAt', 'updatedAt', 'title']).default('position'),
  order: z.enum(['asc', 'desc']).default('asc'),
});

taskRouter.get('/lists/:id/tasks', async (req, res) => {
  const wsId = await workspaceOfList(req.params.id);
  await requireRole(req.userId, wsId);
  const q = parse(listQuery, req.query);
  const statuses = q.status?.split(',').filter((s) => STATUSES.includes(s));
  const where = {
    listId: req.params.id,
    parentTaskId: q.parentTaskId ?? null,
    ...(statuses?.length ? { status: { in: statuses } } : {}),
    ...(q.assigneeId ? { assigneeId: q.assigneeId } : {}),
    ...(q.priority ? { priority: q.priority } : {}),
  };
  const [total, tasks] = await prisma.$transaction([
    prisma.task.count({ where }),
    prisma.task.findMany({
      where,
      include: taskInclude,
      orderBy: [
        q.sort === 'dueDate' ? { dueDate: { sort: q.order, nulls: 'last' } } : { [q.sort]: q.order },
        { createdAt: 'asc' },
      ],
      skip: (q.page - 1) * q.pageSize,
      take: q.pageSize,
    }),
  ]);
  ok(res, tasks, 200, { page: q.page, pageSize: q.pageSize, total });
});

// ---------- Create ----------

const createSchema = z.object({
  title: editable.title,
  description: editable.description.optional(),
  status: editable.status.default('todo'),
  priority: editable.priority.optional(),
  assigneeId: editable.assigneeId.optional(),
  dueDate: editable.dueDate.optional(),
  position: editable.position.optional(),
  parentTaskId: z.string().uuid().optional(),
  customValues: editable.customValues.optional(),
});

taskRouter.post('/lists/:id/tasks', async (req, res) => {
  const listId = req.params.id;
  const wsId = await workspaceOfList(listId);
  await requireRole(req.userId, wsId);
  const body = parse(createSchema, req.body);
  await assertAssignable(wsId, body.assigneeId);
  if (body.parentTaskId) {
    const parent = await prisma.task.findUnique({ where: { id: body.parentTaskId }, select: { listId: true } });
    if (parent?.listId !== listId) throw new HttpError(400, 'validation_error', 'Parent task must be in the same list');
  }
  let position = body.position;
  if (position === undefined) {
    const last = await prisma.task.aggregate({ where: { listId, status: body.status }, _max: { position: true } });
    position = (last._max.position ?? 0) + 1000;
  }
  const task = await prisma.task.create({
    data: {
      ...body,
      customValues: jsonValue(body.customValues),
      position,
      listId,
      createdById: req.userId,
      activities: { create: { userId: req.userId, action: 'created' } },
    },
    include: taskInclude,
  });
  emitToWorkspace(wsId, 'task:created', { workspaceId: wsId, listId, task });
  ok(res, task, 201);
});

// ---------- Read one (with subtasks) ----------

taskRouter.get('/tasks/:id', async (req, res) => {
  const { workspaceId } = await workspaceOfTask(req.params.id);
  await requireRole(req.userId, workspaceId);
  const task = await prisma.task.findUniqueOrThrow({
    where: { id: req.params.id },
    include: {
      ...taskInclude,
      subtasks: { include: taskInclude, orderBy: { position: 'asc' } },
      attachments: true,
      list: { select: { id: true, name: true } },
    },
  });
  ok(res, task);
});

// ---------- Update ----------

const updateSchema = z
  .object({ ...editable, listId: z.string().uuid() })
  .partial()
  .refine((o) => Object.keys(o).length > 0, 'Nothing to update');

const tracked = ['title', 'status', 'priority', 'assigneeId', 'dueDate', 'listId'];

taskRouter.patch('/tasks/:id', async (req, res) => {
  const { workspaceId, listId: oldListId } = await workspaceOfTask(req.params.id);
  await requireRole(req.userId, workspaceId);
  const body = parse(updateSchema, req.body);
  await assertAssignable(workspaceId, body.assigneeId);
  if (body.listId && body.listId !== oldListId) {
    if ((await workspaceOfList(body.listId)) !== workspaceId) throw forbidden('Cannot move task to another workspace');
  }
  const before = await prisma.task.findUniqueOrThrow({ where: { id: req.params.id } });
  const changes = tracked
    .filter((k) => k in body && String(body[k] ?? '') !== String(before[k] ?? ''))
    .map((k) => ({
      userId: req.userId,
      action: `${k}_changed`,
      meta: { from: before[k] ?? null, to: body[k] ?? null },
    }));

  const task = await prisma.task.update({
    where: { id: req.params.id },
    data: { ...body, customValues: jsonValue(body.customValues), activities: { create: changes } },
    include: taskInclude,
  });
  emitToWorkspace(workspaceId, 'task:updated', { workspaceId, listId: task.listId, previousListId: oldListId, task });
  ok(res, task);
});

// ---------- Delete ----------

taskRouter.delete('/tasks/:id', async (req, res) => {
  const { workspaceId, listId } = await workspaceOfTask(req.params.id);
  const role = await requireRole(req.userId, workspaceId);
  const t = await prisma.task.findUniqueOrThrow({
    where: { id: req.params.id },
    select: { createdById: true, parentTaskId: true },
  });
  if (t.createdById !== req.userId && !atLeast(role, 'admin'))
    throw forbidden('Only the creator or an admin can delete this task');
  await prisma.task.delete({ where: { id: req.params.id } });
  emitToWorkspace(workspaceId, 'task:deleted', {
    workspaceId,
    listId,
    taskId: req.params.id,
    parentTaskId: t.parentTaskId,
  });
  ok(res, { deleted: true });
});

// ---------- Comments & activity ----------

const userSelect = { id: true, name: true, email: true };

taskRouter.get('/tasks/:id/comments', async (req, res) => {
  const { workspaceId } = await workspaceOfTask(req.params.id);
  await requireRole(req.userId, workspaceId);
  const q = parse(pagination, req.query);
  const where = { taskId: req.params.id };
  const [total, comments] = await prisma.$transaction([
    prisma.comment.count({ where }),
    prisma.comment.findMany({
      where,
      include: { user: { select: userSelect } },
      orderBy: { createdAt: 'asc' },
      skip: (q.page - 1) * q.pageSize,
      take: q.pageSize,
    }),
  ]);
  ok(res, comments, 200, { page: q.page, pageSize: q.pageSize, total });
});

taskRouter.post('/tasks/:id/comments', async (req, res) => {
  const { workspaceId, listId } = await workspaceOfTask(req.params.id);
  await requireRole(req.userId, workspaceId);
  const body = parse(z.object({ body: z.string().trim().min(1).max(10_000) }), req.body);
  const [comment] = await prisma.$transaction([
    prisma.comment.create({
      data: { taskId: req.params.id, userId: req.userId, body: body.body },
      include: { user: { select: userSelect } },
    }),
    prisma.activity.create({ data: { taskId: req.params.id, userId: req.userId, action: 'commented' } }),
  ]);
  emitToWorkspace(workspaceId, 'comment:created', { workspaceId, listId, taskId: req.params.id, comment });
  ok(res, comment, 201);
});

taskRouter.delete('/comments/:id', async (req, res) => {
  const c = await prisma.comment.findUnique({ where: { id: req.params.id } });
  if (!c) throw new HttpError(404, 'not_found', 'Comment not found');
  const { workspaceId } = await workspaceOfTask(c.taskId);
  const role = await requireRole(req.userId, workspaceId);
  if (c.userId !== req.userId && !atLeast(role, 'admin'))
    throw forbidden('Only the author or an admin can delete this comment');
  await prisma.comment.delete({ where: { id: c.id } });
  emitToWorkspace(workspaceId, 'comment:deleted', { workspaceId, taskId: c.taskId, commentId: c.id });
  ok(res, { deleted: true });
});

taskRouter.get('/tasks/:id/activity', async (req, res) => {
  const { workspaceId } = await workspaceOfTask(req.params.id);
  await requireRole(req.userId, workspaceId);
  const activity = await prisma.activity.findMany({
    where: { taskId: req.params.id },
    include: { user: { select: userSelect } },
    orderBy: { createdAt: 'desc' },
    take: 100,
  });
  ok(res, activity);
});
