import jwt from 'jsonwebtoken';
import { config } from '../config.js';
import { HttpError } from '../lib/http.js';

export function verifyAccessToken(token) {
  const payload = jwt.verify(token, config.jwtAccessSecret);
  if (typeof payload.sub !== 'string') throw new Error('bad token');
  return payload.sub;
}

export function requireAuth(req, _res, next) {
  const header = req.headers.authorization;
  if (!header?.startsWith('Bearer ')) throw new HttpError(401, 'unauthorized', 'Missing bearer token');
  try {
    req.userId = verifyAccessToken(header.slice(7));
  } catch {
    throw new HttpError(401, 'token_expired', 'Access token invalid or expired');
  }
  next();
}
