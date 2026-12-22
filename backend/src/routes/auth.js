import { Router } from 'express';
import bcrypt from 'bcryptjs';
import crypto from 'crypto';
import jwt from 'jsonwebtoken';
import { z } from 'zod';
import { config } from '../config.js';
import { prisma } from '../lib/prisma.js';
import { HttpError, ok, parse } from '../lib/http.js';
import { requireAuth } from '../middleware/auth.js';

export const authRouter = Router();

const publicUser = { id: true, email: true, name: true, createdAt: true };
const sha256 = (s) => crypto.createHash('sha256').update(s).digest('hex');

async function issueTokens(userId) {
  const accessToken = jwt.sign({}, config.jwtAccessSecret, {
    subject: userId,
    expiresIn: config.accessTokenTtl,
  });
  // Opaque refresh token, stored hashed so a DB leak doesn't leak sessions; rotated on every refresh.
  const refreshToken = crypto.randomBytes(48).toString('base64url');
  await prisma.refreshToken.create({
    data: {
      userId,
      tokenHash: sha256(refreshToken),
      expiresAt: new Date(Date.now() + config.refreshTokenTtlDays * 86_400_000),
    },
  });
  return { accessToken, refreshToken };
}

const signupSchema = z.object({
  email: z.string().trim().toLowerCase().email(),
  name: z.string().trim().min(1).max(100),
  password: z.string().min(8).max(200),
});

authRouter.post('/signup', async (req, res) => {
  const body = parse(signupSchema, req.body);
  const exists = await prisma.user.findUnique({ where: { email: body.email } });
  if (exists) throw new HttpError(409, 'email_taken', 'An account with this email already exists');
  const user = await prisma.user.create({
    data: { email: body.email, name: body.name, passwordHash: await bcrypt.hash(body.password, 10) },
    select: publicUser,
  });
  ok(res, { user, ...(await issueTokens(user.id)) }, 201);
});

const loginSchema = z.object({ email: z.string().trim().toLowerCase(), password: z.string() });

authRouter.post('/login', async (req, res) => {
  const body = parse(loginSchema, req.body);
  const user = await prisma.user.findUnique({ where: { email: body.email } });
  if (!user || !(await bcrypt.compare(body.password, user.passwordHash))) {
    throw new HttpError(401, 'invalid_credentials', 'Email or password is incorrect');
  }
  const { passwordHash: _, ...pub } = user;
  ok(res, { user: pub, ...(await issueTokens(user.id)) });
});

const refreshSchema = z.object({ refreshToken: z.string().min(1) });

authRouter.post('/refresh', async (req, res) => {
  const { refreshToken } = parse(refreshSchema, req.body);
  const stored = await prisma.refreshToken.findUnique({ where: { tokenHash: sha256(refreshToken) } });
  if (!stored || stored.expiresAt < new Date()) {
    throw new HttpError(401, 'invalid_refresh_token', 'Refresh token invalid or expired');
  }
  await prisma.refreshToken.delete({ where: { id: stored.id } });
  ok(res, await issueTokens(stored.userId));
});

authRouter.post('/logout', async (req, res) => {
  const { refreshToken } = parse(refreshSchema, req.body);
  await prisma.refreshToken.deleteMany({ where: { tokenHash: sha256(refreshToken) } });
  ok(res, { loggedOut: true });
});

authRouter.get('/me', requireAuth, async (req, res) => {
  const user = await prisma.user.findUnique({ where: { id: req.userId }, select: publicUser });
  if (!user) throw new HttpError(401, 'unauthorized', 'User no longer exists');
  ok(res, user);
});
