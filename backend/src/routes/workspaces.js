import { Router } from 'express';
import { z } from 'zod';
import { prisma } from '../lib/prisma.js';
import { HttpError, forbidden, ok, parse } from '../lib/http.js';
import { requireRole, workspaceOfFolder, workspaceOfList, workspaceOfSpace } from '../lib/access.js';
import { emitToWorkspace } from '../realtime.js';

export const workspaceRouter = Router();

const name = z.string().trim().min(1).max(120);
const userSelect = { id: true, email: true, name: true };

// ---------- Workspaces ----------

workspaceRouter.get('/workspaces', async (req, res) => {
  const memberships = await prisma.workspaceMember.findMany({
    where: { userId: req.userId },
    include: { workspace: true },
    orderBy: { joinedAt: 'asc' },
  });
  ok(
    res,
    memberships.map((m) => ({ ...m.workspace, role: m.role })),
  );
});

workspaceRouter.post('/workspaces', async (req, res) => {
  const body = parse(z.object({ name }), req.body);
  const ws = await prisma.workspace.create({
    data: {
      name: body.name,
      ownerId: req.userId,
      members: { create: { userId: req.userId, role: 'owner' } },
      // Starter content so a new workspace isn't empty.
      spaces: { create: { name: 'Team Space', lists: { create: { name: 'Tasks' } } } },
    },
  });
  ok(res, { ...ws, role: 'owner' }, 201);
});

/** Full sidebar tree: Spaces > (Folders > Lists) + folderless Lists. */
workspaceRouter.get('/workspaces/:id', async (req, res) => {
  const role = await requireRole(req.userId, req.params.id);
  const ws = await prisma.workspace.findUniqueOrThrow({
    where: { id: req.params.id },
    include: {
      spaces: {
        orderBy: { createdAt: 'asc' },
        include: {
          folders: { orderBy: { createdAt: 'asc' }, include: { lists: { orderBy: { createdAt: 'asc' } } } },
          lists: { where: { folderId: null }, orderBy: { createdAt: 'asc' } },
        },
      },
    },
  });
  ok(res, { ...ws, role });
});

workspaceRouter.patch('/workspaces/:id', async (req, res) => {
  await requireRole(req.userId, req.params.id, 'admin');
  const body = parse(z.object({ name }), req.body);
  const ws = await prisma.workspace.update({ where: { id: req.params.id }, data: body });
  emitToWorkspace(ws.id, 'workspace:updated', { workspaceId: ws.id });
  ok(res, ws);
});

workspaceRouter.delete('/workspaces/:id', async (req, res) => {
  await requireRole(req.userId, req.params.id, 'owner');
  await prisma.workspace.delete({ where: { id: req.params.id } });
  ok(res, { deleted: true });
});

// ---------- Members ----------

workspaceRouter.get('/workspaces/:id/members', async (req, res) => {
  await requireRole(req.userId, req.params.id);
  const members = await prisma.workspaceMember.findMany({
    where: { workspaceId: req.params.id },
    include: { user: { select: userSelect } },
    orderBy: { joinedAt: 'asc' },
  });
  ok(
    res,
    members.map((m) => ({ ...m.user, role: m.role, joinedAt: m.joinedAt })),
  );
});

const roleSchema = z.enum(['admin', 'member']);

/** Invite = add an existing user by email (email-invite links can come later). */
workspaceRouter.post('/workspaces/:id/members', async (req, res) => {
  await requireRole(req.userId, req.params.id, 'admin');
  const body = parse(
    z.object({ email: z.string().trim().toLowerCase().email(), role: roleSchema.default('member') }),
    req.body,
  );
  const user = await prisma.user.findUnique({ where: { email: body.email }, select: userSelect });
  if (!user) throw new HttpError(404, 'user_not_found', 'No user with that email has signed up yet');
  const m = await prisma.workspaceMember.create({
    data: { userId: user.id, workspaceId: req.params.id, role: body.role },
  });
  emitToWorkspace(req.params.id, 'workspace:updated', { workspaceId: req.params.id });
  ok(res, { ...user, role: m.role, joinedAt: m.joinedAt }, 201);
});

workspaceRouter.patch('/workspaces/:id/members/:userId', async (req, res) => {
  await requireRole(req.userId, req.params.id, 'admin');
  const body = parse(z.object({ role: roleSchema }), req.body);
  const target = await prisma.workspaceMember.findUniqueOrThrow({
    where: { userId_workspaceId: { userId: req.params.userId, workspaceId: req.params.id } },
  });
  if (target.role === 'owner') throw forbidden("The owner's role can't be changed");
  const m = await prisma.workspaceMember.update({
    where: { userId_workspaceId: { userId: req.params.userId, workspaceId: req.params.id } },
    data: { role: body.role },
  });
  ok(res, m);
});

workspaceRouter.delete('/workspaces/:id/members/:userId', async (req, res) => {
  const self = req.params.userId === req.userId;
  await requireRole(req.userId, req.params.id, self ? 'member' : 'admin');
  const target = await prisma.workspaceMember.findUniqueOrThrow({
    where: { userId_workspaceId: { userId: req.params.userId, workspaceId: req.params.id } },
  });
  if (target.role === 'owner') throw forbidden('The owner cannot be removed');
  await prisma.workspaceMember.delete({
    where: { userId_workspaceId: { userId: req.params.userId, workspaceId: req.params.id } },
  });
  ok(res, { removed: true });
});

// ---------- Spaces ----------

workspaceRouter.post('/workspaces/:id/spaces', async (req, res) => {
  await requireRole(req.userId, req.params.id, 'admin');
  const body = parse(z.object({ name, color: z.string().max(20).optional() }), req.body);
  const space = await prisma.space.create({ data: { ...body, workspaceId: req.params.id } });
  emitToWorkspace(req.params.id, 'workspace:updated', { workspaceId: req.params.id });
  ok(res, space, 201);
});

workspaceRouter.patch('/spaces/:id', async (req, res) => {
  const wsId = await workspaceOfSpace(req.params.id);
  await requireRole(req.userId, wsId, 'admin');
  const body = parse(z.object({ name: name.optional(), color: z.string().max(20).nullable().optional() }), req.body);
  const space = await prisma.space.update({ where: { id: req.params.id }, data: body });
  emitToWorkspace(wsId, 'workspace:updated', { workspaceId: wsId });
  ok(res, space);
});

workspaceRouter.delete('/spaces/:id', async (req, res) => {
  const wsId = await workspaceOfSpace(req.params.id);
  await requireRole(req.userId, wsId, 'admin');
  await prisma.space.delete({ where: { id: req.params.id } });
  emitToWorkspace(wsId, 'workspace:updated', { workspaceId: wsId });
  ok(res, { deleted: true });
});

// ---------- Folders ----------

workspaceRouter.post('/spaces/:id/folders', async (req, res) => {
  const wsId = await workspaceOfSpace(req.params.id);
  await requireRole(req.userId, wsId, 'admin');
  const body = parse(z.object({ name }), req.body);
  const folder = await prisma.folder.create({ data: { ...body, spaceId: req.params.id } });
  emitToWorkspace(wsId, 'workspace:updated', { workspaceId: wsId });
  ok(res, folder, 201);
});

workspaceRouter.patch('/folders/:id', async (req, res) => {
  const { workspaceId } = await workspaceOfFolder(req.params.id);
  await requireRole(req.userId, workspaceId, 'admin');
  const body = parse(z.object({ name }), req.body);
  const folder = await prisma.folder.update({ where: { id: req.params.id }, data: body });
  emitToWorkspace(workspaceId, 'workspace:updated', { workspaceId });
  ok(res, folder);
});

workspaceRouter.delete('/folders/:id', async (req, res) => {
  const { workspaceId } = await workspaceOfFolder(req.params.id);
  await requireRole(req.userId, workspaceId, 'admin');
  await prisma.folder.delete({ where: { id: req.params.id } });
  emitToWorkspace(workspaceId, 'workspace:updated', { workspaceId });
  ok(res, { deleted: true });
});

// ---------- Lists ----------

workspaceRouter.post('/spaces/:id/lists', async (req, res) => {
  const wsId = await workspaceOfSpace(req.params.id);
  await requireRole(req.userId, wsId, 'admin');
  const body = parse(z.object({ name, folderId: z.string().uuid().optional() }), req.body);
  if (body.folderId) {
    const f = await workspaceOfFolder(body.folderId);
    if (f.spaceId !== req.params.id) throw new HttpError(400, 'validation_error', 'Folder is not in this space');
  }
  const list = await prisma.list.create({ data: { ...body, spaceId: req.params.id } });
  emitToWorkspace(wsId, 'workspace:updated', { workspaceId: wsId });
  ok(res, list, 201);
});

workspaceRouter.get('/lists/:id', async (req, res) => {
  const wsId = await workspaceOfList(req.params.id);
  await requireRole(req.userId, wsId);
  const list = await prisma.list.findUniqueOrThrow({
    where: { id: req.params.id },
    include: {
      space: { select: { id: true, name: true, workspaceId: true } },
      folder: { select: { id: true, name: true } },
      customFields: true,
    },
  });
  ok(res, list);
});

workspaceRouter.patch('/lists/:id', async (req, res) => {
  const wsId = await workspaceOfList(req.params.id);
  await requireRole(req.userId, wsId, 'admin');
  const body = parse(z.object({ name }), req.body);
  const list = await prisma.list.update({ where: { id: req.params.id }, data: body });
  emitToWorkspace(wsId, 'workspace:updated', { workspaceId: wsId });
  ok(res, list);
});

workspaceRouter.delete('/lists/:id', async (req, res) => {
  const wsId = await workspaceOfList(req.params.id);
  await requireRole(req.userId, wsId, 'admin');
  await prisma.list.delete({ where: { id: req.params.id } });
  emitToWorkspace(wsId, 'workspace:updated', { workspaceId: wsId });
  ok(res, { deleted: true });
});
