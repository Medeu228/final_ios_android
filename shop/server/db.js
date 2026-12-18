const { Pool } = require('pg');

// Настройки подключения берутся из переменных окружения,
// по умолчанию — локальный PostgreSQL.
const pool = new Pool({
  host: process.env.PGHOST || 'localhost',
  // на этом ноутбуке база shop лежит в PostgreSQL 18, он работает на порту 5433
  // (порт 5432 занят PostgreSQL 17)
  port: Number(process.env.PGPORT || 5433),
  user: process.env.PGUSER || 'postgres',
  password: process.env.PGPASSWORD || 'postgres',
  database: process.env.PGDATABASE || 'Shop_DB',
});

module.exports = pool;
