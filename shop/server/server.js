const path = require('path');
const fs = require('fs');
const express = require('express');
const multer = require('multer');
const cors = require('cors');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const pool = require('./db');

// PostgreSQL NUMERIC (цены, суммы) по умолчанию приходит строкой "14990.00".
// Отдаём настоящими числами, чтобы в приложениях было (json['price'] as num).toDouble()
require('pg').types.setTypeParser(1700, (value) => parseFloat(value));

const app = express();
const PORT = process.env.PORT || 3000;
const JWT_SECRET = process.env.JWT_SECRET || 'dev-secret-change-me';

app.use(cors());
app.use(express.json());

// ---------- вспомогательные функции ----------

const asyncRoute = (fn) => (req, res, next) => fn(req, res, next).catch(next);

// Проверка токена + актуальные данные из базы: если админ заблокировал
// пользователя или сменил ему роль, это действует сразу, а не через 7 дней.
async function auth(req, res, next) {
  const header = req.headers.authorization || '';
  const token = header.startsWith('Bearer ') ? header.slice(7) : null;
  if (!token) return res.status(401).json({ error: 'Нужно войти в аккаунт' });
  let payload;
  try {
    payload = jwt.verify(token, JWT_SECRET);
  } catch {
    return res.status(401).json({ error: 'Сессия истекла, войдите снова' });
  }
  try {
    const { rows } = await pool.query(
      'SELECT id, name, role, is_blocked FROM users WHERE id = $1', [payload.id]);
    const u = rows[0];
    if (!u) return res.status(401).json({ error: 'Аккаунт не найден, войдите снова' });
    if (u.is_blocked) return res.status(401).json({ error: 'Аккаунт заблокирован администратором' });
    req.user = { id: u.id, name: u.name, role: u.role };
    next();
  } catch (e) {
    next(e);
  }
}

const onlyRole = (role) => (req, res, next) =>
  req.user.role === role ? next() : res.status(403).json({ error: 'Недостаточно прав' });

const makeToken = (u) =>
  jwt.sign({ id: u.id, name: u.name, role: u.role }, JWT_SECRET, { expiresIn: '7d' });

const publicUser = (u) => ({ id: u.id, name: u.name, email: u.email, role: u.role });

// ---------- фото товаров ----------
// Файлы лежат в public/uploads, в базе хранится относительный путь /uploads/xxx.jpg.
// В ответах API путь превращается в полный адрес с тем хостом, по которому
// пришёл клиент (localhost для сайта, 192.168.x.x для телефонов).

const UPLOAD_DIR = path.join(__dirname, '..', 'public', 'uploads');
fs.mkdirSync(UPLOAD_DIR, { recursive: true });
const IMAGE_EXT = ['.jpg', '.jpeg', '.png', '.webp', '.gif'];
const imageExt = (file) => path.extname(file.originalname || '').toLowerCase() || '.jpg';

const upload = multer({
  storage: multer.diskStorage({
    destination: UPLOAD_DIR,
    filename: (req, file, cb) =>
      cb(null, `${Date.now()}-${Math.round(Math.random() * 1e6)}${imageExt(file)}`),
  }),
  limits: { fileSize: 5 * 1024 * 1024 },
  fileFilter: (req, file, cb) => cb(null, IMAGE_EXT.includes(imageExt(file))),
});

const fullUrl = (req, url) =>
  url && url.startsWith('/uploads/') ? `${req.protocol}://${req.get('host')}${url}` : url;

const productOut = (req, p) => ({ ...p, image_url: fullUrl(req, p.image_url) });

// http://192.168.1.5:3000/uploads/a.jpg -> /uploads/a.jpg (в базу без хоста)
const storedImage = (url) => {
  const value = (url || '').trim();
  const i = value.indexOf('/uploads/');
  return i >= 0 ? value.slice(i) : value;
};

// ---------- авторизация ----------

app.post('/api/auth/register', asyncRoute(async (req, res) => {
  const { name, email, password, role } = req.body;
  if (!name || !email || !password) return res.status(400).json({ error: 'Заполните все поля' });
  if (password.length < 6) return res.status(400).json({ error: 'Пароль минимум 6 символов' });
  if (!['buyer', 'seller'].includes(role)) return res.status(400).json({ error: 'Выберите роль' });

  const exists = await pool.query('SELECT 1 FROM users WHERE email = $1', [email.toLowerCase()]);
  if (exists.rowCount) return res.status(409).json({ error: 'Этот email уже зарегистрирован' });

  const hash = await bcrypt.hash(password, 10);
  const { rows } = await pool.query(
    `INSERT INTO users (name, email, password_hash, role)
     VALUES ($1, $2, $3, $4) RETURNING *`,
    [name.trim(), email.toLowerCase(), hash, role]);
  res.status(201).json({ token: makeToken(rows[0]), user: publicUser(rows[0]) });
}));

app.post('/api/auth/login', asyncRoute(async (req, res) => {
  const { email, password } = req.body;
  const { rows } = await pool.query('SELECT * FROM users WHERE email = $1', [(email || '').toLowerCase()]);
  const user = rows[0];
  if (!user || !(await bcrypt.compare(password || '', user.password_hash))) {
    return res.status(401).json({ error: 'Неверный email или пароль' });
  }
  if (user.is_blocked) return res.status(403).json({ error: 'Аккаунт заблокирован администратором' });
  res.json({ token: makeToken(user), user: publicUser(user) });
}));

// ---------- товары ----------

// Товар виден покупателям, если его не скрыл админ и продавец не заблокирован
const VISIBLE = 'NOT is_blocked AND seller_id NOT IN (SELECT id FROM users WHERE is_blocked)';

// Каталог (публичный): ?q=поиск&category=Категория
app.get('/api/products', asyncRoute(async (req, res) => {
  const { q, category } = req.query;
  const where = ['stock > 0', VISIBLE];
  const params = [];
  if (q) { params.push(`%${q}%`); where.push(`(title ILIKE $${params.length} OR description ILIKE $${params.length})`); }
  if (category) { params.push(category); where.push(`category = $${params.length}`); }
  const { rows } = await pool.query(
    `SELECT * FROM products WHERE ${where.join(' AND ')} ORDER BY id DESC`, params);
  res.json(rows.map((p) => productOut(req, p)));
}));

app.get('/api/categories', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `SELECT DISTINCT category FROM products WHERE stock > 0 AND ${VISIBLE} ORDER BY category`);
  res.json(rows.map((r) => r.category));
}));

app.get('/api/products/:id', asyncRoute(async (req, res) => {
  const { rows } = await pool.query('SELECT * FROM products WHERE id = $1', [req.params.id]);
  if (!rows[0]) return res.status(404).json({ error: 'Товар не найден' });
  res.json(productOut(req, rows[0]));
}));

// Товары продавца (все, включая закончившиеся)
app.get('/api/seller/products', auth, onlyRole('seller'), asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    'SELECT * FROM products WHERE seller_id = $1 ORDER BY id DESC', [req.user.id]);
  res.json(rows.map((p) => productOut(req, p)));
}));

function validateProduct(b) {
  if (!b.title || !b.title.trim()) return 'Укажите название';
  if (!(Number(b.price) >= 0) || b.price === '') return 'Некорректная цена';
  if (!Number.isInteger(Number(b.stock)) || Number(b.stock) < 0) return 'Некорректное количество';
  return null;
}

app.post('/api/products', auth, onlyRole('seller'), asyncRoute(async (req, res) => {
  const err = validateProduct(req.body);
  if (err) return res.status(400).json({ error: err });
  const b = req.body;
  const { rows } = await pool.query(
    `INSERT INTO products (seller_id, title, description, price, stock, category, image_url)
     VALUES ($1, $2, $3, $4, $5, $6, $7) RETURNING *`,
    [req.user.id, b.title.trim(), b.description || '', b.price, b.stock,
     (b.category || 'Разное').trim(), storedImage(b.image_url)]);
  res.status(201).json(productOut(req, rows[0]));
}));

app.put('/api/products/:id', auth, onlyRole('seller'), asyncRoute(async (req, res) => {
  const err = validateProduct(req.body);
  if (err) return res.status(400).json({ error: err });
  const b = req.body;
  const { rows } = await pool.query(
    `UPDATE products SET title=$1, description=$2, price=$3, stock=$4, category=$5, image_url=$6
     WHERE id=$7 AND seller_id=$8 RETURNING *`,
    [b.title.trim(), b.description || '', b.price, b.stock,
     (b.category || 'Разное').trim(), storedImage(b.image_url), req.params.id, req.user.id]);
  if (!rows[0]) return res.status(404).json({ error: 'Товар не найден' });
  res.json(productOut(req, rows[0]));
}));

app.delete('/api/products/:id', auth, onlyRole('seller'), asyncRoute(async (req, res) => {
  try {
    const r = await pool.query('DELETE FROM products WHERE id=$1 AND seller_id=$2', [req.params.id, req.user.id]);
    if (!r.rowCount) return res.status(404).json({ error: 'Товар не найден' });
    res.json({ ok: true });
  } catch (e) {
    // товар уже есть в заказах (RESTRICT = 23001, FK = 23503) — удалять нельзя, скрываем (остаток 0)
    if (e.code === '23503' || e.code === '23001') {
      await pool.query('UPDATE products SET stock = 0 WHERE id=$1 AND seller_id=$2', [req.params.id, req.user.id]);
      return res.json({ ok: true, hidden: true });
    }
    throw e;
  }
}));

// Загрузка фото товара (Android-приложение продавца): multipart/form-data, поле "image"
app.post('/api/upload', auth, onlyRole('seller'), (req, res) => {
  upload.single('image')(req, res, (err) => {
    if (err) {
      const msg = err.code === 'LIMIT_FILE_SIZE' ? 'Фото больше 5 МБ' : 'Не удалось загрузить фото';
      return res.status(400).json({ error: msg });
    }
    if (!req.file) return res.status(400).json({ error: 'Нужно фото в формате jpg, png или webp' });
    const url = `/uploads/${req.file.filename}`;
    res.status(201).json({ url, full_url: fullUrl(req, url) });
  });
});

// ---------- заказы ----------

const ORDER_STATUSES = ['new', 'processing', 'shipped', 'delivered', 'cancelled'];

// Оформление заказа покупателем: { items: [{product_id, quantity}], address, phone }
app.post('/api/orders', auth, onlyRole('buyer'), asyncRoute(async (req, res) => {
  const { items, address, phone } = req.body;
  if (!Array.isArray(items) || !items.length) return res.status(400).json({ error: 'Корзина пуста' });
  if (!address || !address.trim() || !phone || !phone.trim()) {
    return res.status(400).json({ error: 'Укажите адрес и телефон' });
  }

  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    let total = 0;
    const lines = [];
    for (const it of items) {
      const qty = Number(it.quantity);
      if (!Number.isInteger(qty) || qty < 1) throw Object.assign(new Error('Некорректное количество'), { status: 400 });
      // FOR UPDATE — блокируем строку, чтобы два покупателя не купили последний товар одновременно
      const { rows } = await client.query('SELECT * FROM products WHERE id = $1 FOR UPDATE', [it.product_id]);
      const p = rows[0];
      if (!p) throw Object.assign(new Error('Товар не найден'), { status: 404 });
      if (p.is_blocked) throw Object.assign(new Error(`Товар «${p.title}» снят с продажи`), { status: 409 });
      if (p.stock < qty) throw Object.assign(new Error(`Недостаточно товара «${p.title}» (осталось ${p.stock})`), { status: 409 });
      await client.query('UPDATE products SET stock = stock - $1 WHERE id = $2', [qty, p.id]);
      total += Number(p.price) * qty;
      lines.push({ p, qty });
    }
    const order = (await client.query(
      `INSERT INTO orders (buyer_id, total, address, phone) VALUES ($1, $2, $3, $4) RETURNING *`,
      [req.user.id, total, address.trim(), phone.trim()])).rows[0];
    for (const { p, qty } of lines) {
      await client.query(
        `INSERT INTO order_items (order_id, product_id, title, price, quantity) VALUES ($1, $2, $3, $4, $5)`,
        [order.id, p.id, p.title, p.price, qty]);
    }
    await client.query('COMMIT');
    res.status(201).json(order);
  } catch (e) {
    await client.query('ROLLBACK');
    if (e.status) return res.status(e.status).json({ error: e.message });
    throw e;
  } finally {
    client.release();
  }
}));

const ORDER_SELECT = `
  SELECT o.*, u.name AS buyer_name,
    COALESCE(json_agg(json_build_object(
      'product_id', oi.product_id, 'title', oi.title, 'price', oi.price, 'quantity', oi.quantity
    ) ORDER BY oi.id) FILTER (WHERE oi.id IS NOT NULL), '[]') AS items
  FROM orders o
  JOIN users u ON u.id = o.buyer_id
  LEFT JOIN order_items oi ON oi.order_id = o.id`;

// Заказы покупателя
app.get('/api/orders', auth, onlyRole('buyer'), asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `${ORDER_SELECT} WHERE o.buyer_id = $1 GROUP BY o.id, u.name ORDER BY o.id DESC`, [req.user.id]);
  res.json(rows);
}));

// Заказы, где есть товары продавца
app.get('/api/seller/orders', auth, onlyRole('seller'), asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `${ORDER_SELECT}
     WHERE o.id IN (
       SELECT oi2.order_id FROM order_items oi2
       JOIN products p ON p.id = oi2.product_id WHERE p.seller_id = $1)
     GROUP BY o.id, u.name ORDER BY o.id DESC`, [req.user.id]);
  res.json(rows);
}));

// Какие статусы продавец может поставить из текущего.
// "Доставлен" ставит только покупатель (кнопка «Я получил заказ»),
// отправленный заказ продавец уже не отменяет. Админ может всё (admin.js).
const SELLER_FLOW = {
  new: ['processing', 'cancelled'],
  processing: ['shipped', 'cancelled'],
};

// Смена статуса заказа продавцом
app.patch('/api/orders/:id/status', auth, onlyRole('seller'), asyncRoute(async (req, res) => {
  const { status } = req.body;
  if (!ORDER_STATUSES.includes(status)) {
    return res.status(400).json({ error: 'Неизвестный статус' });
  }
  const mine = await pool.query(
    `SELECT o.status FROM orders o
     JOIN order_items oi ON oi.order_id = o.id JOIN products p ON p.id = oi.product_id
     WHERE o.id = $1 AND p.seller_id = $2 LIMIT 1`, [req.params.id, req.user.id]);
  if (!mine.rowCount) return res.status(404).json({ error: 'Заказ не найден' });
  const current = mine.rows[0].status;
  if (status === 'delivered') {
    return res.status(403).json({ error: 'Доставку подтверждает покупатель в своём приложении' });
  }
  if (!(SELLER_FLOW[current] || []).includes(status)) {
    return res.status(409).json({ error: `Нельзя сменить статус «${current}» на «${status}»` });
  }
  const { rows } = await pool.query(
    'UPDATE orders SET status = $1, updated_at = NOW() WHERE id = $2 RETURNING *', [status, req.params.id]);
  res.json(rows[0]);
}));

// Покупатель подтверждает получение: «В пути» -> «Доставлен»
app.post('/api/orders/:id/confirm-delivery', auth, onlyRole('buyer'), asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    'SELECT status FROM orders WHERE id = $1 AND buyer_id = $2', [req.params.id, req.user.id]);
  if (!rows[0]) return res.status(404).json({ error: 'Заказ не найден' });
  if (rows[0].status !== 'shipped') {
    return res.status(409).json({ error: 'Подтвердить можно только заказ в пути' });
  }
  const updated = await pool.query(
    "UPDATE orders SET status = 'delivered', updated_at = NOW() WHERE id = $1 RETURNING *", [req.params.id]);
  res.json(updated.rows[0]);
}));

// ---------- админ-панель (/admin) ----------

require('./admin')(app, { pool, auth, onlyRole, asyncRoute, productOut, storedImage, validateProduct, ORDER_STATUSES });

// ---------- статика (сайт) и обработка ошибок ----------

app.use(express.static(path.join(__dirname, '..', 'public')));

app.use('/api', (req, res) => res.status(404).json({ error: 'Маршрут не найден' }));

app.use((err, req, res, next) => {
  console.error(err);
  res.status(500).json({ error: 'Ошибка сервера' });
});

// Перед стартом: обновить схему базы (роль admin, блокировки) и создать админа
require('./migrate')(pool)
  .catch((e) => console.error('Не удалось обновить базу:', e.message))
  .finally(() => {
    app.listen(PORT, () => {
      console.log(`Сервер запущен: http://localhost:${PORT}`);
      console.log(`Админ-панель:   http://localhost:${PORT}/admin`);
    });
  });
