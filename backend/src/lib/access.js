import { prisma } from './prisma.js';
import { forbidden, notFound } from './http.js';

const rank = { member: 1, admin: 2, owner: 3 };

/** Permissions layer: checks the user's role in a workspace (throws 403/404). */
export async function requireRole(userId, workspaceId, min = 'member') {
  const m = await prisma.workspaceMember.findUnique({
    where: { userId_workspaceId: { userId, workspaceId } },
  });
  if (!m) throw notFound('Workspace');
  if (rank[m.role] < rank[min]) throw forbidden(`Requires ${min} role`);
  return m.role;
}

export const atLeast = (role, min) => rank[role] >= rank[min];

export async function workspaceOfSpace(spaceId) {
  const s = await prisma.space.findUnique({ where: { id: spaceId }, select: { workspaceId: true } });
  if (!s) throw notFound('Space');
  return s.workspaceId;
}

export async function workspaceOfFolder(folderId) {
  const f = await prisma.folder.findUnique({
    where: { id: folderId },
    select: { space: { select: { workspaceId: true } }, spaceId: true },
  });
  if (!f) throw notFound('Folder');
  return { workspaceId: f.space.workspaceId, spaceId: f.spaceId };
}

export async function workspaceOfList(listId) {
  const l = await prisma.list.findUnique({
    where: { id: listId },
    select: { space: { select: { workspaceId: true } } },
  });
  if (!l) throw notFound('List');
  return l.space.workspaceId;
}

export async function workspaceOfTask(taskId) {
  const t = await prisma.task.findUnique({
    where: { id: taskId },
    select: { listId: true, list: { select: { space: { select: { workspaceId: true } } } } },
  });
  if (!t) throw notFound('Task');
  return { workspaceId: t.list.space.workspaceId, listId: t.listId };
}
