// Обновление схемы при каждом запуске сервера (безопасно запускать много раз):
// - роль 'admin' в таблице users
// - флаг блокировки у пользователей и товаров
// - первый администратор, если его ещё нет
const bcrypt = require('bcryptjs');

module.exports = async function migrate(pool) {
  await pool.query(`
    ALTER TABLE users    ADD COLUMN IF NOT EXISTS is_blocked BOOLEAN NOT NULL DEFAULT FALSE;
    ALTER TABLE products ADD COLUMN IF NOT EXISTS is_blocked BOOLEAN NOT NULL DEFAULT FALSE;
    ALTER TABLE users DROP CONSTRAINT IF EXISTS users_role_check;
    ALTER TABLE users ADD CONSTRAINT users_role_check CHECK (role IN ('buyer', 'seller', 'admin'));
  `);

  const { rowCount } = await pool.query("SELECT 1 FROM users WHERE role = 'admin' LIMIT 1");
  if (rowCount) return;

  const email = (process.env.ADMIN_EMAIL || 'admin@eday.kz').toLowerCase();
  const password = process.env.ADMIN_PASSWORD || 'admin123';
  const hash = await bcrypt.hash(password, 10);
  await pool.query(
    `INSERT INTO users (name, email, password_hash, role)
     VALUES ('Администратор', $1, $2, 'admin')
     ON CONFLICT (email) DO UPDATE SET role = 'admin', is_blocked = FALSE`,
    [email, hash]);
  console.log(`Создан администратор: ${email} / ${password} (смените пароль в продакшене)`);
};
