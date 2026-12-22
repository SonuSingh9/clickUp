import { Router } from 'express';
import { z } from 'zod';
import { prisma } from '../lib/prisma.js';
import { ok, parse } from '../lib/http.js';
import { requireRole } from '../lib/access.js';

export const searchRouter = Router();

/** Postgres full-text search over task title + description, prefix-matching each word. */
searchRouter.get('/workspaces/:id/search', async (req, res) => {
  await requireRole(req.userId, req.params.id);
  const { q } = parse(z.object({ q: z.string().trim().min(1).max(200) }), req.query);
  const terms = q
    .toLowerCase()
    .split(/\s+/)
    .map((w) => w.replace(/[^\p{L}\p{N}_]/gu, ''))
    .filter(Boolean);
  if (!terms.length) return ok(res, []);
  const tsquery = terms.map((t) => `${t}:*`).join(' & ');
  const hits = await prisma.$queryRaw`
    SELECT t.id, t.title, t.status, t.list_id AS "listId", l.name AS "listName",
           ts_rank(to_tsvector('simple', t.title || ' ' || coalesce(t.description, '')), to_tsquery('simple', ${tsquery}))::float AS rank
    FROM tasks t
    JOIN lists l ON l.id = t.list_id
    JOIN spaces s ON s.id = l.space_id
    WHERE s.workspace_id = ${req.params.id}
      AND to_tsvector('simple', t.title || ' ' || coalesce(t.description, '')) @@ to_tsquery('simple', ${tsquery})
    ORDER BY rank DESC, t.updated_at DESC
    LIMIT 30`;
  ok(res, hits);
});
