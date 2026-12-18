// API админ-панели: /api/admin/...  (только роль admin)
// Админ видит всю площадку и может вмешаться: менять статусы любых заказов,
// редактировать/скрывать/удалять любые товары, блокировать пользователей.

module.exports = function adminRoutes(app, deps) {
  const { pool, auth, onlyRole, asyncRoute, productOut, storedImage, validateProduct, ORDER_STATUSES } = deps;
  const admin = [auth, onlyRole('admin')];
  const ROLES = ['buyer', 'seller', 'admin'];

  // ---------- дашборд ----------

  app.get('/api/admin/stats', ...admin, asyncRoute(async (req, res) => {
    const [totals, byStatus, users, products, days, topSellers, topProducts] = await Promise.all([
      pool.query(`
        SELECT COALESCE(SUM(total) FILTER (WHERE status <> 'cancelled'), 0) AS revenue,
               COUNT(*)::int AS orders,
               COUNT(*) FILTER (WHERE created_at >= CURRENT_DATE)::int AS orders_today,
               COALESCE(SUM(total) FILTER (WHERE status <> 'cancelled' AND created_at >= CURRENT_DATE), 0) AS revenue_today
        FROM orders`),
      pool.query('SELECT status, COUNT(*)::int AS count FROM orders GROUP BY status'),
      pool.query(`
        SELECT role, COUNT(*)::int AS count,
               COUNT(*) FILTER (WHERE is_blocked)::int AS blocked,
               COUNT(*) FILTER (WHERE created_at >= NOW() - INTERVAL '7 days')::int AS new_week
        FROM users GROUP BY role`),
      pool.query(`
        SELECT COUNT(*)::int AS total,
               COUNT(*) FILTER (WHERE stock > 0 AND NOT is_blocked)::int AS active,
               COUNT(*) FILTER (WHERE stock = 0)::int AS sold_out,
               COUNT(*) FILTER (WHERE is_blocked)::int AS blocked
        FROM products`),
      pool.query(`
        SELECT to_char(d, 'YYYY-MM-DD') AS day,
               COALESCE(SUM(o.total) FILTER (WHERE o.status <> 'cancelled'), 0) AS revenue,
               COUNT(o.id)::int AS orders
        FROM generate_series((CURRENT_DATE - 6)::timestamp, CURRENT_DATE::timestamp, INTERVAL '1 day') AS d
        LEFT JOIN orders o ON o.created_at::date = d::date
        GROUP BY d ORDER BY d`),
      pool.query(`
        SELECT s.id, s.name, SUM(oi.price * oi.quantity) AS revenue, SUM(oi.quantity)::int AS units
        FROM order_items oi
        JOIN orders o ON o.id = oi.order_id AND o.status <> 'cancelled'
        JOIN products p ON p.id = oi.product_id
        JOIN users s ON s.id = p.seller_id
        GROUP BY s.id, s.name ORDER BY revenue DESC LIMIT 5`),
      pool.query(`
        SELECT p.id, p.title, s.name AS seller_name, SUM(oi.quantity)::int AS units,
               SUM(oi.price * oi.quantity) AS revenue
        FROM order_items oi
        JOIN orders o ON o.id = oi.order_id AND o.status <> 'cancelled'
        JOIN products p ON p.id = oi.product_id
        JOIN users s ON s.id = p.seller_id
        GROUP BY p.id, p.title, s.name ORDER BY units DESC LIMIT 5`),
    ]);
    res.json({
      ...totals.rows[0],
      by_status: Object.fromEntries(byStatus.rows.map((r) => [r.status, r.count])),
      users: users.rows,
      products: products.rows[0],
      days: days.rows,
      top_sellers: topSellers.rows,
      top_products: topProducts.rows,
    });
  }));

  // ---------- заказы ----------

  const ORDER_SELECT = `
    SELECT o.*, u.name AS buyer_name, u.email AS buyer_email,
      COALESCE(json_agg(json_build_object(
        'product_id', oi.product_id, 'title', oi.title, 'price', oi.price, 'quantity', oi.quantity,
        'seller_id', p.seller_id, 'seller_name', s.name
      ) ORDER BY oi.id) FILTER (WHERE oi.id IS NOT NULL), '[]') AS items
    FROM orders o
    JOIN users u ON u.id = o.buyer_id
    LEFT JOIN order_items oi ON oi.order_id = o.id
    LEFT JOIN products p ON p.id = oi.product_id
    LEFT JOIN users s ON s.id = p.seller_id`;

  // ?status=new&q=текст&limit=5
  app.get('/api/admin/orders', ...admin, asyncRoute(async (req, res) => {
    const { status, q } = req.query;
    const limit = Math.min(Number(req.query.limit) || 300, 500);
    const where = [];
    const params = [];
    if (ORDER_STATUSES.includes(status)) {
      params.push(status);
      where.push(`o.status = $${params.length}`);
    }
    if (q && q.trim()) {
      params.push(`%${q.trim()}%`, q.trim().replace(/^#/, ''));
      const n = params.length - 1;
      where.push(`(o.id::text = $${n + 1} OR u.name ILIKE $${n} OR u.email ILIKE $${n}
                   OR o.phone ILIKE $${n} OR o.address ILIKE $${n}
                   OR EXISTS (SELECT 1 FROM order_items x JOIN products xp ON xp.id = x.product_id
                              JOIN users xs ON xs.id = xp.seller_id
                              WHERE x.order_id = o.id AND (x.title ILIKE $${n} OR xs.name ILIKE $${n})))`);
    }
    params.push(limit);
    const { rows } = await pool.query(
      `${ORDER_SELECT} ${where.length ? 'WHERE ' + where.join(' AND ') : ''}
       GROUP BY o.id, u.name, u.email ORDER BY o.id DESC LIMIT $${params.length}`, params);
    res.json(rows);
  }));

  app.patch('/api/admin/orders/:id/status', ...admin, asyncRoute(async (req, res) => {
    const { status } = req.body;
    if (!ORDER_STATUSES.includes(status)) return res.status(400).json({ error: 'Неизвестный статус' });
    const { rows } = await pool.query(
      'UPDATE orders SET status = $1, updated_at = NOW() WHERE id = $2 RETURNING *', [status, req.params.id]);
    if (!rows[0]) return res.status(404).json({ error: 'Заказ не найден' });
    res.json(rows[0]);
  }));

  // ---------- товары ----------

  // ?q=текст&state=active|sold_out|blocked&seller_id=3
  app.get('/api/admin/products', ...admin, asyncRoute(async (req, res) => {
    const { q, state, seller_id: sellerId } = req.query;
    const where = [];
    const params = [];
    if (q && q.trim()) {
      params.push(`%${q.trim()}%`);
      const n = params.length;
      where.push(`(p.title ILIKE $${n} OR p.category ILIKE $${n} OR u.name ILIKE $${n})`);
    }
    if (state === 'active') where.push('p.stock > 0 AND NOT p.is_blocked');
    if (state === 'sold_out') where.push('p.stock = 0');
    if (state === 'blocked') where.push('p.is_blocked');
    if (sellerId && Number.isInteger(Number(sellerId))) {
      params.push(Number(sellerId));
      where.push(`p.seller_id = $${params.length}`);
    }
    const { rows } = await pool.query(`
      SELECT p.*, u.name AS seller_name, u.email AS seller_email, u.is_blocked AS seller_blocked,
        COALESCE((SELECT SUM(oi.quantity) FROM order_items oi JOIN orders o ON o.id = oi.order_id
                  WHERE oi.product_id = p.id AND o.status <> 'cancelled'), 0)::int AS sold
      FROM products p JOIN users u ON u.id = p.seller_id
      ${where.length ? 'WHERE ' + where.join(' AND ') : ''}
      ORDER BY p.id DESC`, params);
    res.json(rows.map((p) => productOut(req, p)));
  }));

  app.put('/api/admin/products/:id', ...admin, asyncRoute(async (req, res) => {
    const err = validateProduct(req.body);
    if (err) return res.status(400).json({ error: err });
    const b = req.body;
    const { rows } = await pool.query(
      `UPDATE products SET title=$1, description=$2, price=$3, stock=$4, category=$5, image_url=$6
       WHERE id=$7 RETURNING *`,
      [b.title.trim(), b.description || '', b.price, b.stock,
       (b.category || 'Разное').trim(), storedImage(b.image_url), req.params.id]);
    if (!rows[0]) return res.status(404).json({ error: 'Товар не найден' });
    res.json(productOut(req, rows[0]));
  }));

  // { blocked: true } — снять с продажи (модерация), false — вернуть
  app.patch('/api/admin/products/:id/block', ...admin, asyncRoute(async (req, res) => {
    const { rows } = await pool.query(
      'UPDATE products SET is_blocked = $1 WHERE id = $2 RETURNING *', [Boolean(req.body.blocked), req.params.id]);
    if (!rows[0]) return res.status(404).json({ error: 'Товар не найден' });
    res.json(productOut(req, rows[0]));
  }));

  app.delete('/api/admin/products/:id', ...admin, asyncRoute(async (req, res) => {
    try {
      const r = await pool.query('DELETE FROM products WHERE id = $1', [req.params.id]);
      if (!r.rowCount) return res.status(404).json({ error: 'Товар не найден' });
      res.json({ ok: true });
    } catch (e) {
      // товар уже есть в заказах — удалить нельзя, скрываем его
      if (e.code === '23503' || e.code === '23001') {
        await pool.query('UPDATE products SET stock = 0, is_blocked = TRUE WHERE id = $1', [req.params.id]);
        return res.json({ ok: true, hidden: true });
      }
      throw e;
    }
  }));

  // ---------- пользователи ----------

  // ?role=seller&q=текст
  app.get('/api/admin/users', ...admin, asyncRoute(async (req, res) => {
    const { role, q } = req.query;
    const where = [];
    const params = [];
    if (ROLES.includes(role)) {
      params.push(role);
      where.push(`u.role = $${params.length}`);
    }
    if (q && q.trim()) {
      params.push(`%${q.trim()}%`);
      where.push(`(u.name ILIKE $${params.length} OR u.email ILIKE $${params.length})`);
    }
    const { rows } = await pool.query(`
      SELECT u.id, u.name, u.email, u.role, u.is_blocked, u.created_at,
        (SELECT COUNT(*) FROM products p WHERE p.seller_id = u.id)::int AS products,
        (SELECT COUNT(*) FROM orders o WHERE o.buyer_id = u.id)::int AS orders,
        COALESCE((SELECT SUM(o.total) FROM orders o
                  WHERE o.buyer_id = u.id AND o.status <> 'cancelled'), 0) AS spent,
        COALESCE((SELECT SUM(oi.price * oi.quantity) FROM order_items oi
                  JOIN orders o ON o.id = oi.order_id JOIN products p ON p.id = oi.product_id
                  WHERE p.seller_id = u.id AND o.status <> 'cancelled'), 0) AS earned
      FROM users u
      ${where.length ? 'WHERE ' + where.join(' AND ') : ''}
      ORDER BY u.id DESC`, params);
    res.json(rows);
  }));

  // { role: 'seller' } и/или { is_blocked: true }
  app.patch('/api/admin/users/:id', ...admin, asyncRoute(async (req, res) => {
    const id = Number(req.params.id);
    if (id === req.user.id) return res.status(400).json({ error: 'Свой аккаунт изменить нельзя' });
    const { role, is_blocked: isBlocked } = req.body;
    if (role !== undefined && !ROLES.includes(role)) return res.status(400).json({ error: 'Неизвестная роль' });
    const { rows } = await pool.query(
      `UPDATE users SET role = COALESCE($1, role), is_blocked = COALESCE($2, is_blocked)
       WHERE id = $3 RETURNING id, name, email, role, is_blocked, created_at`,
      [role ?? null, typeof isBlocked === 'boolean' ? isBlocked : null, id]);
    if (!rows[0]) return res.status(404).json({ error: 'Пользователь не найден' });
    res.json(rows[0]);
  }));
};
