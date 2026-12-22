import { Server } from 'socket.io';
import { config } from './config.js';
import { verifyAccessToken } from './middleware/auth.js';
import { prisma } from './lib/prisma.js';

let io = null;

/** In-memory presence: workspaceId -> userId -> open socket count. Swap for Redis when scaling out. */
const presence = new Map();

const room = (workspaceId) => `workspace:${workspaceId}`;

function onlineUsers(workspaceId) {
  return [...(presence.get(workspaceId)?.keys() ?? [])];
}

export function initRealtime(server) {
  io = new Server(server, { cors: { origin: config.corsOrigin } });

  io.use((socket, next) => {
    try {
      const token = socket.handshake.auth?.token ?? socket.handshake.query?.token;
      socket.data.userId = verifyAccessToken(String(token));
      next();
    } catch {
      next(new Error('unauthorized'));
    }
  });

  io.on('connection', (socket) => {
    const userId = socket.data.userId;
    const joined = new Set();

    socket.on('workspace:join', async (workspaceId, ack) => {
      const member = await prisma.workspaceMember.findUnique({
        where: { userId_workspaceId: { userId, workspaceId } },
      });
      if (!member) return ack?.({ ok: false });
      await socket.join(room(workspaceId));
      if (!joined.has(workspaceId)) {
        joined.add(workspaceId);
        const users = presence.get(workspaceId) ?? new Map();
        users.set(userId, (users.get(userId) ?? 0) + 1);
        presence.set(workspaceId, users);
      }
      io.to(room(workspaceId)).emit('presence', { workspaceId, userIds: onlineUsers(workspaceId) });
      ack?.({ ok: true });
    });

    const leave = (workspaceId) => {
      if (!joined.delete(workspaceId)) return;
      socket.leave(room(workspaceId));
      const users = presence.get(workspaceId);
      if (users) {
        const n = (users.get(userId) ?? 1) - 1;
        if (n <= 0) users.delete(userId);
        else users.set(userId, n);
      }
      io.to(room(workspaceId)).emit('presence', { workspaceId, userIds: onlineUsers(workspaceId) });
    };

    socket.on('workspace:leave', leave);
    socket.on('disconnect', () => [...joined].forEach(leave));
  });
}

/** Broadcast an event to everyone in a workspace room (e.g. task:created). */
export function emitToWorkspace(workspaceId, event, payload) {
  io?.to(room(workspaceId)).emit(event, payload);
}
