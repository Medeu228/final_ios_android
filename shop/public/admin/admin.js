// Админ-панель eday. Чистый JavaScript без библиотек (SPA на hash-маршрутах):
// #/dashboard, #/orders, #/products, #/users
// Работает с тем же API, что и iOS- и Android-приложения: /api/admin/...

const STATUS = {
  new: { label: 'Новый', color: '#2563eb' },
  processing: { label: 'Собирается', color: '#d97706' },
  shipped: { label: 'В пути', color: '#7c3aed' },
  delivered: { label: 'Доставлен', color: '#16a34a' },
  cancelled: { label: 'Отменён', color: '#dc2626' },
};
const STEPS = ['new', 'processing', 'shipped', 'delivered'];
const ROLES = { buyer: 'Покупатель', seller: 'Продавец', admin: 'Админ' };
const PAGES = { dashboard: 'Дашборд', orders: 'Заказы', products: 'Товары', users: 'Пользователи' };
const AUTO_REFRESH_MS = 15000;

const $ = (sel, root = document) => root.querySelector(sel);
const $$ = (sel, root = document) => [...root.querySelectorAll(sel)];

// ---------- состояние ----------

const state = {
  token: localStorage.getItem('eday_admin_token'),
  user: JSON.parse(localStorage.getItem('eday_admin_user') || 'null'),
  page: 'dashboard',
  orders: { status: '', q: '', list: [] },
  products: { state: '', q: '', sellerId: '', list: [], sellers: [] },
  users: { role: '', q: '', list: [] },
  stats: null,
};

function saveSession(token, user) {
  state.token = token;
  state.user = user;
  if (token) {
    localStorage.setItem('eday_admin_token', token);
    localStorage.setItem('eday_admin_user', JSON.stringify(user));
  } else {
    localStorage.removeItem('eday_admin_token');
    localStorage.removeItem('eday_admin_user');
  }
}

// ---------- утилиты ----------

// Экранирование: данные вводят пользователи, без этого возможен XSS
function esc(value) {
  return String(value ?? '').replace(/[&<>"']/g, (c) => (
    { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]
  ));
}
const money = (n) => Number(n || 0).toLocaleString('ru-RU', { maximumFractionDigits: 0 }) + ' ₸';
const shortMoney = (n) => {
  const v = Number(n || 0);
  if (v >= 1e6) return (v / 1e6).toLocaleString('ru-RU', { maximumFractionDigits: 1 }) + ' млн';
  if (v >= 1e3) return Math.round(v / 1e3).toLocaleString('ru-RU') + ' тыс';
  return String(Math.round(v));
};
const dateTime = (s) => new Date(s).toLocaleString('ru-RU', { dateStyle: 'short', timeStyle: 'short' });
const dateOnly = (s) => new Date(s).toLocaleDateString('ru-RU');
const plural = (n, one, few, many) => {
  const m10 = n % 10, m100 = n % 100;
  const w = m10 === 1 && m100 !== 11 ? one : m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14) ? few : many;
  return `${n} ${w}`;
};
function debounce(fn, ms = 300) {
  let t;
  return (...args) => { clearTimeout(t); t = setTimeout(() => fn(...args), ms); };
}

let toastTimer;
function toast(text, isError = false) {
  const el = $('#toast');
  el.textContent = text;
  el.className = 'toast' + (isError ? ' err' : '');
  el.hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => (el.hidden = true), 3200);
}

async function api(path, { method = 'GET', body } = {}) {
  let res;
  try {
    res = await fetch('/api' + path, {
      method,
      headers: {
        'Content-Type': 'application/json',
        ...(state.token ? { Authorization: 'Bearer ' + state.token } : {}),
      },
      body: body ? JSON.stringify(body) : undefined,
    });
  } catch {
    throw new Error('Сервер недоступен. Запущен ли npm start?');
  }
  let data = null;
  try { data = await res.json(); } catch { /* пустой ответ */ }
  if (res.status === 401 && state.token) {
    logout(data?.error || 'Сессия истекла, войдите снова');
    throw new Error(data?.error || 'Сессия истекла');
  }
  if (!res.ok) throw new Error(data?.error || `Ошибка ${res.status}`);
  return data;
}

const qs = (params) => {
  const p = new URLSearchParams();
  Object.entries(params).forEach(([k, v]) => { if (v !== '' && v != null) p.set(k, v); });
  const s = p.toString();
  return s ? '?' + s : '';
};

// ---------- элементы интерфейса ----------

function statusPill(status) {
  const s = STATUS[status] || { label: status, color: '#64748b' };
  return `<span class="pill" style="background:${s.color}1a;color:${s.color}">${s.label}</span>`;
}

function statusSelect(order) {
  const s = STATUS[order.status];
  return `<select class="status-select" data-order="${order.id}" style="color:${s.color};background:${s.color}14;border-color:${s.color}40">
    ${Object.entries(STATUS).map(([k, v]) => `<option value="${k}" ${k === order.status ? 'selected' : ''}>${v.label}</option>`).join('')}
  </select>`;
}

function productState(p) {
  if (p.is_blocked) return '<span class="pill red">Скрыт админом</span>';
  if (p.seller_blocked) return '<span class="pill red">Продавец заблокирован</span>';
  if (Number(p.stock) <= 0) return '<span class="pill gray">Нет в наличии</span>';
  if (Number(p.stock) <= 3) return '<span class="pill orange">Мало</span>';
  return '<span class="pill green">В продаже</span>';
}

const sellersOf = (order) => [...new Set(order.items.map((i) => i.seller_name).filter(Boolean))];
const unitsOf = (order) => order.items.reduce((s, i) => s + Number(i.quantity), 0);
const img = (url, cls = 'thumb') =>
  url ? `<img class="${cls}" src="${esc(url)}" alt="" loading="lazy" onerror="this.style.visibility='hidden'">`
      : `<div class="${cls}"></div>`;

// ---------- модальное окно ----------

function openModal(html) {
  $('#modal-body').innerHTML = html;
  $('#modal').hidden = false;
}
function closeModal() {
  $('#modal').hidden = true;
  $('#modal-body').innerHTML = '';
}
const modalOpen = () => !$('#modal').hidden;

$('#modal').addEventListener('click', (e) => {
  if (e.target.id === 'modal' || e.target.closest('[data-close]')) closeModal();
});
document.addEventListener('keydown', (e) => { if (e.key === 'Escape' && modalOpen()) closeModal(); });

// ---------- вход / выход ----------

function showLogin(message = '') {
  $('#shell').hidden = true;
  $('#login').hidden = false;
  $('#login-error').textContent = message;
}

function logout(message = '') {
  saveSession(null, null);
  closeModal();
  showLogin(message);
}

$('#login-form').addEventListener('submit', async (e) => {
  e.preventDefault();
  const f = new FormData(e.target);
  const btn = e.target.querySelector('button');
  btn.disabled = true;
  $('#login-error').textContent = '';
  try {
    const { token, user } = await api('/auth/login', {
      method: 'POST',
      body: { email: f.get('email'), password: f.get('password') },
    });
    if (user.role !== 'admin') throw new Error('Это не аккаунт администратора');
    saveSession(token, user);
    e.target.reset();
    start();
  } catch (err) {
    $('#login-error').textContent = err.message;
  } finally {
    btn.disabled = false;
  }
});

$('#logout').addEventListener('click', () => {
  if (confirm('Выйти из админ-панели?')) logout();
});

// ---------- маршрутизация ----------

function start() {
  $('#login').hidden = true;
  $('#shell').hidden = false;
  $('#me-name').textContent = state.user.name;
  $('#me-email').textContent = state.user.email;
  $('#me-avatar').textContent = (state.user.name || 'A')[0].toUpperCase();
  route();
}

function route() {
  if (!state.token) return showLogin();
  const page = location.hash.replace('#/', '').split('?')[0];
  state.page = PAGES[page] ? page : 'dashboard';
  $$('#menu a').forEach((a) => a.classList.toggle('active', a.dataset.page === state.page));
  $('#page-title').textContent = PAGES[state.page];
  closeModal();
  RENDER[state.page]();
}

window.addEventListener('hashchange', route);
$('#refresh').addEventListener('click', () => refreshData(true));

function go(page) {
  if (location.hash === `#/${page}`) route();
  else location.hash = `#/${page}`;
}

/** Перезагрузить данные текущей страницы (фильтры и поиск не сбрасываются). */
async function refreshData(manual = false) {
  if (!state.token) return;
  try {
    await LOAD[state.page]();
    $('#updated').textContent = 'Обновлено ' + new Date().toLocaleTimeString('ru-RU');
    if (manual) toast('Данные обновлены');
  } catch (err) {
    if (state.token) toast(err.message, true);
  }
  updateNewBadge();
}

// Автообновление: заказы с телефонов появляются без перезагрузки страницы
setInterval(() => {
  if (state.token && !modalOpen() && !document.hidden) refreshData();
}, AUTO_REFRESH_MS);

async function updateNewBadge() {
  if (!state.token) return;
  try {
    const list = await api('/admin/orders' + qs({ status: 'new', limit: 500 }));
    const badge = $('#badge-new');
    badge.textContent = list.length;
    badge.hidden = list.length === 0;
  } catch { /* не критично */ }
}

// Смена статуса заказа (выпадающий список в таблицах и кнопки в карточке)
async function changeStatus(orderId, status, selectEl) {
  if (status === 'cancelled' && !confirm(`Отменить заказ #${orderId}? Покупатель и продавец увидят отмену.`)) {
    if (selectEl) selectEl.value = selectEl.dataset.current;
    return false;
  }
  try {
    await api(`/admin/orders/${orderId}/status`, { method: 'PATCH', body: { status } });
    toast(`Заказ #${orderId}: ${STATUS[status].label}`);
    await refreshData();
    return true;
  } catch (err) {
    toast(err.message, true);
    if (selectEl) selectEl.value = selectEl.dataset.current;
    return false;
  }
}

function bindStatusSelects(root) {
  $$('.status-select', root).forEach((sel) => {
    sel.dataset.current = sel.value;
    sel.addEventListener('click', (e) => e.stopPropagation());
    sel.addEventListener('change', () => changeStatus(Number(sel.dataset.order), sel.value, sel));
  });
}

// =====================================================================
// ДАШБОРД
// =====================================================================

function renderDashboard() {
  $('#page').innerHTML = '<div id="dash"><div class="empty">Загрузка…</div></div>';
  refreshData();
}

async function loadDashboard() {
  const [stats, recent] = await Promise.all([
    api('/admin/stats'),
    api('/admin/orders' + qs({ limit: 6 })),
  ]);
  state.stats = stats;
  const el = $('#dash');
  if (!el) return;

  const usersBy = Object.fromEntries(stats.users.map((u) => [u.role, u]));
  const buyers = usersBy.buyer || { count: 0, new_week: 0, blocked: 0 };
  const sellers = usersBy.seller || { count: 0, new_week: 0, blocked: 0 };
  const newWeek = buyers.new_week + sellers.new_week;
  const maxDay = Math.max(...stats.days.map((d) => Number(d.revenue)), 1);
  const statusTotal = Object.values(stats.by_status).reduce((a, b) => a + b, 0);

  el.innerHTML = `
    <div class="grid-4">
      <div class="card kpi">
        <span class="kpi-label"><i class="kpi-dot" style="background:var(--green)"></i>Выручка площадки</span>
        <span class="kpi-value">${money(stats.revenue)}</span>
        <span class="kpi-sub">сегодня ${money(stats.revenue_today)} · без отменённых</span>
      </div>
      <div class="card kpi">
        <span class="kpi-label"><i class="kpi-dot" style="background:var(--blue)"></i>Заказы</span>
        <span class="kpi-value">${stats.orders}</span>
        <span class="kpi-sub">сегодня ${stats.orders_today} · ждут обработки ${(stats.by_status.new || 0) + (stats.by_status.processing || 0)}</span>
      </div>
      <div class="card kpi">
        <span class="kpi-label"><i class="kpi-dot" style="background:var(--purple)"></i>Пользователи</span>
        <span class="kpi-value">${buyers.count + sellers.count}</span>
        <span class="kpi-sub">${buyers.count} покуп. · ${sellers.count} продав. · +${newWeek} за неделю</span>
      </div>
      <div class="card kpi">
        <span class="kpi-label"><i class="kpi-dot" style="background:var(--orange)"></i>Товары</span>
        <span class="kpi-value">${stats.products.active}<span class="muted" style="font-size:16px"> / ${stats.products.total}</span></span>
        <span class="kpi-sub">в продаже · нет в наличии ${stats.products.sold_out} · скрыто ${stats.products.blocked}</span>
      </div>
    </div>

    <div class="grid-2-1">
      <div class="card">
        <h2>Выручка за 7 дней</h2>
        <div class="chart">
          ${stats.days.map((d) => {
            const v = Number(d.revenue);
            const h = v ? Math.max(4, Math.round((v / maxDay) * 100)) : 2;
            const label = new Date(d.day + 'T00:00').toLocaleDateString('ru-RU', { day: '2-digit', month: '2-digit' });
            return `<div class="col" title="${label}: ${money(v)}, ${plural(d.orders, 'заказ', 'заказа', 'заказов')}">
              <span class="col-value">${v ? shortMoney(v) : ''}</span>
              <div class="bar ${v ? '' : 'zero'}" style="height:${h}%"></div>
              <span class="col-label">${label}</span>
            </div>`;
          }).join('')}
        </div>
      </div>
      <div class="card">
        <h2>Заказы по статусам</h2>
        ${Object.entries(STATUS).map(([key, s]) => {
          const n = stats.by_status[key] || 0;
          return `<div class="status-row" data-status="${key}">
            <span>${s.label}</span>
            <div class="track"><div style="width:${statusTotal ? (n / statusTotal) * 100 : 0}%;background:${s.color}"></div></div>
            <b>${n}</b>
          </div>`;
        }).join('')}
      </div>
    </div>

    <div class="grid-2">
      <div class="card">
        <h2>Топ продавцов</h2>
        ${stats.top_sellers.length ? `<table><tbody>
          ${stats.top_sellers.map((s, i) => `<tr>
            <td style="width:28px"><b>${i + 1}</b></td>
            <td>${esc(s.name)}<span class="sub">${plural(s.units, 'товар продан', 'товара продано', 'товаров продано')}</span></td>
            <td class="num"><b>${money(s.revenue)}</b></td></tr>`).join('')}
        </tbody></table>` : '<div class="empty">Продаж пока нет</div>'}
      </div>
      <div class="card">
        <h2>Популярные товары</h2>
        ${stats.top_products.length ? `<table><tbody>
          ${stats.top_products.map((p, i) => `<tr>
            <td style="width:28px"><b>${i + 1}</b></td>
            <td>${esc(p.title)}<span class="sub">${esc(p.seller_name)}</span></td>
            <td class="num"><b>${p.units} шт</b><span class="sub">${money(p.revenue)}</span></td></tr>`).join('')}
        </tbody></table>` : '<div class="empty">Продаж пока нет</div>'}
      </div>
    </div>

    <div class="card">
      <div class="card-head"><h2>Последние заказы</h2><a href="#/orders">Все заказы →</a></div>
      ${ordersTable(recent)}
    </div>`;

  $$('.status-row', el).forEach((row) => row.addEventListener('click', () => {
    state.orders.status = row.dataset.status;
    go('orders');
  }));
  bindOrderRows(el, recent);
}

// =====================================================================
// ЗАКАЗЫ
// =====================================================================

function ordersTable(list) {
  if (!list.length) return '<div class="empty">Заказов не найдено</div>';
  return `<div class="table-wrap"><table>
    <thead><tr><th>№</th><th>Дата</th><th>Покупатель</th><th>Продавцы</th><th class="num">Товары</th><th class="num">Сумма</th><th>Статус</th></tr></thead>
    <tbody>
      ${list.map((o) => `<tr class="clickable" data-id="${o.id}">
        <td><b>#${o.id}</b></td>
        <td>${dateTime(o.created_at)}</td>
        <td>${esc(o.buyer_name)}<span class="sub">${esc(o.phone)}</span></td>
        <td>${sellersOf(o).map(esc).join(', ') || '—'}</td>
        <td class="num">${unitsOf(o)} шт</td>
        <td class="num"><b>${money(o.total)}</b></td>
        <td>${statusSelect(o)}</td>
      </tr>`).join('')}
    </tbody></table></div>`;
}

function bindOrderRows(root, list) {
  bindStatusSelects(root);
  $$('tr.clickable[data-id]', root).forEach((tr) => tr.addEventListener('click', () => {
    const order = list.find((o) => o.id === Number(tr.dataset.id));
    if (order) showOrder(order);
  }));
}

function renderOrders() {
  const s = state.orders;
  $('#page').innerHTML = `
    <div class="card">
      <div class="toolbar">
        <input type="search" id="orders-q" placeholder="Поиск: №, покупатель, телефон, адрес, товар, продавец" value="${esc(s.q)}">
        <div class="chips" id="orders-chips"></div>
      </div>
    </div>
    <div class="card" id="orders-table"><div class="empty">Загрузка…</div></div>`;
  $('#orders-q').addEventListener('input', debounce((e) => { s.q = e.target.value; refreshData(); }));
  renderOrderChips();
  refreshData();
}

function renderOrderChips() {
  const s = state.orders;
  const counts = state.stats?.by_status || {};
  const total = Object.values(counts).reduce((a, b) => a + b, 0);
  $('#orders-chips').innerHTML = [['', 'Все', total], ...Object.entries(STATUS).map(([k, v]) => [k, v.label, counts[k] || 0])]
    .map(([key, label, n]) => `<button class="chip ${s.status === key ? 'active' : ''}" data-status="${key}">${label}<span class="count">${n}</span></button>`)
    .join('');
  $$('#orders-chips .chip').forEach((b) => b.addEventListener('click', () => {
    s.status = b.dataset.status;
    renderOrderChips();
    refreshData();
  }));
}

async function loadOrders() {
  const s = state.orders;
  const [list, stats] = await Promise.all([
    api('/admin/orders' + qs({ status: s.status, q: s.q })),
    api('/admin/stats'),
  ]);
  s.list = list;
  state.stats = stats;
  const box = $('#orders-table');
  if (!box) return;
  renderOrderChips();
  box.innerHTML = ordersTable(list);
  bindOrderRows(box, list);
}

function showOrder(order) {
  const current = STEPS.indexOf(order.status);
  const timeline = order.status === 'cancelled'
    ? `<p style="color:var(--red);font-weight:700">Заказ отменён</p>`
    : `<div class="timeline">${STEPS.map((k, i) => `<div class="step ${i <= current ? 'done' : ''}">
        <i style="${i <= current ? `background:${STATUS[k].color}` : ''}"></i>${STATUS[k].label}</div>`).join('')}</div>`;

  openModal(`
    <h2>Заказ #${order.id}</h2>
    <div class="muted">Оформлен ${dateTime(order.created_at)} · обновлён ${dateTime(order.updated_at)}</div>
    ${timeline}
    <div class="info-grid">
      <div><span>Покупатель</span>${esc(order.buyer_name)}<br><span>${esc(order.buyer_email)}</span></div>
      <div><span>Телефон</span>${esc(order.phone)}</div>
      <div style="grid-column:1/-1"><span>Адрес доставки</span>${esc(order.address)}</div>
    </div>
    <table>
      <thead><tr><th>Товар</th><th>Продавец</th><th class="num">Кол-во</th><th class="num">Сумма</th></tr></thead>
      <tbody>
        ${order.items.map((i) => `<tr>
          <td>${esc(i.title)}<span class="sub">${money(i.price)} за шт</span></td>
          <td>${esc(i.seller_name || '—')}</td>
          <td class="num">${i.quantity}</td>
          <td class="num">${money(i.price * i.quantity)}</td></tr>`).join('')}
        <tr><td colspan="3"><b>Итого</b></td><td class="num"><b>${money(order.total)}</b></td></tr>
      </tbody>
    </table>
    <div class="modal-actions">
      <label style="flex-direction:row;align-items:center;gap:10px;margin-right:auto">Статус ${statusSelect(order)}</label>
      <button class="btn" data-close>Закрыть</button>
    </div>`);

  const sel = $('#modal .status-select');
  sel.dataset.current = sel.value;
  sel.addEventListener('change', async () => {
    const ok = await changeStatus(order.id, sel.value, sel);
    if (ok) closeModal();
  });
}

// =====================================================================
// ТОВАРЫ
// =====================================================================

async function renderProducts() {
  const s = state.products;
  $('#page').innerHTML = `
    <div class="card">
      <div class="toolbar">
        <input type="search" id="products-q" placeholder="Поиск: название, категория, продавец" value="${esc(s.q)}">
        <select id="products-seller"><option value="">Все продавцы</option></select>
        <div class="chips" id="products-chips">
          ${[['', 'Все'], ['active', 'В продаже'], ['sold_out', 'Нет в наличии'], ['blocked', 'Скрытые']]
            .map(([k, l]) => `<button class="chip ${s.state === k ? 'active' : ''}" data-state="${k}">${l}</button>`).join('')}
        </div>
      </div>
    </div>
    <div class="card" id="products-table"><div class="empty">Загрузка…</div></div>`;

  $('#products-q').addEventListener('input', debounce((e) => { s.q = e.target.value; refreshData(); }));
  $('#products-seller').addEventListener('change', (e) => { s.sellerId = e.target.value; refreshData(); });
  $$('#products-chips .chip').forEach((b) => b.addEventListener('click', () => {
    s.state = b.dataset.state;
    $$('#products-chips .chip').forEach((x) => x.classList.toggle('active', x === b));
    refreshData();
  }));

  try {
    s.sellers = await api('/admin/users' + qs({ role: 'seller' }));
    const select = $('#products-seller');
    if (select) {
      select.innerHTML = '<option value="">Все продавцы</option>' + s.sellers
        .map((u) => `<option value="${u.id}" ${String(u.id) === String(s.sellerId) ? 'selected' : ''}>${esc(u.name)}</option>`).join('');
    }
  } catch { /* список продавцов не обязателен */ }
  refreshData();
}

async function loadProducts() {
  const s = state.products;
  s.list = await api('/admin/products' + qs({ q: s.q, state: s.state, seller_id: s.sellerId }));
  const box = $('#products-table');
  if (!box) return;
  if (!s.list.length) {
    box.innerHTML = '<div class="empty">Товаров не найдено</div>';
    return;
  }
  box.innerHTML = `<div class="table-wrap"><table>
    <thead><tr><th>Товар</th><th>Продавец</th><th class="num">Цена</th><th class="num">Остаток</th><th class="num">Продано</th><th>Статус</th><th></th></tr></thead>
    <tbody>
      ${s.list.map((p) => `<tr>
        <td><div class="cell-product">${img(p.image_url)}<div>${esc(p.title)}<span class="sub">#${p.id} · ${esc(p.category)}</span></div></div></td>
        <td>${esc(p.seller_name)}<span class="sub">${esc(p.seller_email)}</span></td>
        <td class="num">${money(p.price)}</td>
        <td class="num">${p.stock}</td>
        <td class="num">${p.sold}</td>
        <td>${productState(p)}</td>
        <td><div class="actions">
          <button class="btn small" data-edit="${p.id}">Изменить</button>
          <button class="btn small" data-block="${p.id}">${p.is_blocked ? 'Вернуть' : 'Скрыть'}</button>
          <button class="btn small danger" data-delete="${p.id}">Удалить</button>
        </div></td>
      </tr>`).join('')}
    </tbody></table></div>`;

  const byId = (id) => s.list.find((p) => p.id === Number(id));
  $$('[data-edit]', box).forEach((b) => b.addEventListener('click', () => editProduct(byId(b.dataset.edit))));
  $$('[data-block]', box).forEach((b) => b.addEventListener('click', () => toggleProduct(byId(b.dataset.block))));
  $$('[data-delete]', box).forEach((b) => b.addEventListener('click', () => deleteProduct(byId(b.dataset.delete))));
}

async function toggleProduct(p) {
  const blocked = !p.is_blocked;
  if (blocked && !confirm(`Скрыть «${p.title}» из каталога? Покупатели перестанут его видеть.`)) return;
  try {
    await api(`/admin/products/${p.id}/block`, { method: 'PATCH', body: { blocked } });
    toast(blocked ? 'Товар скрыт из каталога' : 'Товар снова в каталоге');
    refreshData();
  } catch (err) { toast(err.message, true); }
}

async function deleteProduct(p) {
  if (!confirm(`Удалить «${p.title}» продавца ${p.seller_name}?`)) return;
  try {
    const r = await api(`/admin/products/${p.id}`, { method: 'DELETE' });
    toast(r.hidden ? 'Товар есть в заказах, поэтому он скрыт (остаток 0)' : 'Товар удалён');
    refreshData();
  } catch (err) { toast(err.message, true); }
}

function editProduct(p) {
  openModal(`
    <h2>Товар #${p.id}</h2>
    <div class="muted">Продавец: ${esc(p.seller_name)} · ${esc(p.seller_email)}</div>
    <form id="product-form" class="form-grid" style="margin-top:16px">
      <div class="full">${img(p.image_url, 'thumb big')}</div>
      <label class="full">Название<input name="title" required maxlength="150" value="${esc(p.title)}"></label>
      <label class="full">Описание<textarea name="description">${esc(p.description)}</textarea></label>
      <label>Цена, ₸<input name="price" type="number" min="0" step="0.01" required value="${Number(p.price)}"></label>
      <label>Остаток<input name="stock" type="number" min="0" step="1" required value="${p.stock}"></label>
      <label>Категория<input name="category" value="${esc(p.category)}"></label>
      <label>Ссылка на фото<input name="image_url" value="${esc(p.image_url)}"></label>
      <div class="form-error full" id="product-error"></div>
      <div class="modal-actions full">
        <button type="button" class="btn" data-close>Отмена</button>
        <button class="btn primary">Сохранить</button>
      </div>
    </form>`);

  $('#product-form').addEventListener('submit', async (e) => {
    e.preventDefault();
    const f = new FormData(e.target);
    try {
      await api(`/admin/products/${p.id}`, {
        method: 'PUT',
        body: {
          title: f.get('title'),
          description: f.get('description'),
          price: Number(f.get('price')),
          stock: Number(f.get('stock')),
          category: f.get('category'),
          image_url: f.get('image_url'),
        },
      });
      closeModal();
      toast('Товар сохранён');
      refreshData();
    } catch (err) {
      $('#product-error').textContent = err.message;
    }
  });
}

// =====================================================================
// ПОЛЬЗОВАТЕЛИ
// =====================================================================

function renderUsers() {
  const s = state.users;
  $('#page').innerHTML = `
    <div class="card">
      <div class="toolbar">
        <input type="search" id="users-q" placeholder="Поиск: имя или email" value="${esc(s.q)}">
        <div class="chips" id="users-chips">
          ${[['', 'Все'], ['buyer', 'Покупатели'], ['seller', 'Продавцы'], ['admin', 'Админы']]
            .map(([k, l]) => `<button class="chip ${s.role === k ? 'active' : ''}" data-role="${k}">${l}</button>`).join('')}
        </div>
      </div>
    </div>
    <div class="card" id="users-table"><div class="empty">Загрузка…</div></div>`;
  $('#users-q').addEventListener('input', debounce((e) => { s.q = e.target.value; refreshData(); }));
  $$('#users-chips .chip').forEach((b) => b.addEventListener('click', () => {
    s.role = b.dataset.role;
    $$('#users-chips .chip').forEach((x) => x.classList.toggle('active', x === b));
    refreshData();
  }));
  refreshData();
}

async function loadUsers() {
  const s = state.users;
  s.list = await api('/admin/users' + qs({ role: s.role, q: s.q }));
  const box = $('#users-table');
  if (!box) return;
  if (!s.list.length) {
    box.innerHTML = '<div class="empty">Пользователей не найдено</div>';
    return;
  }
  const me = state.user.id;
  box.innerHTML = `<div class="table-wrap"><table>
    <thead><tr><th>Пользователь</th><th>Роль</th><th>Активность</th><th>Регистрация</th><th>Статус</th><th></th></tr></thead>
    <tbody>
      ${s.list.map((u) => `<tr>
        <td><div class="cell-product">
          <div class="avatar" style="background:${u.is_blocked ? '#94a3b8' : 'var(--primary)'}">${esc((u.name || '?')[0].toUpperCase())}</div>
          <div>${esc(u.name)}${u.id === me ? ' <span class="muted">(вы)</span>' : ''}<span class="sub">${esc(u.email)}</span></div>
        </div></td>
        <td><select class="role-select" data-user="${u.id}" ${u.id === me ? 'disabled' : ''}>
          ${Object.entries(ROLES).map(([k, l]) => `<option value="${k}" ${k === u.role ? 'selected' : ''}>${l}</option>`).join('')}
        </select></td>
        <td>${u.role === 'seller'
          ? `${plural(u.products, 'товар', 'товара', 'товаров')}<span class="sub">продал на ${money(u.earned)}</span>`
          : u.role === 'buyer'
            ? `${plural(u.orders, 'заказ', 'заказа', 'заказов')}<span class="sub">потратил ${money(u.spent)}</span>`
            : '<span class="muted">—</span>'}</td>
        <td>${dateOnly(u.created_at)}</td>
        <td>${u.is_blocked ? '<span class="pill red">Заблокирован</span>' : '<span class="pill green">Активен</span>'}</td>
        <td><div class="actions">
          ${u.role === 'seller' ? `<button class="btn small" data-products="${u.id}">Товары</button>` : ''}
          ${u.id === me ? '' : `<button class="btn small ${u.is_blocked ? '' : 'danger'}" data-toggle="${u.id}">${u.is_blocked ? 'Разблокировать' : 'Заблокировать'}</button>`}
        </div></td>
      </tr>`).join('')}
    </tbody></table></div>`;

  const byId = (id) => s.list.find((u) => u.id === Number(id));

  $$('.role-select', box).forEach((sel) => {
    const user = byId(sel.dataset.user);
    sel.addEventListener('change', async () => {
      if (!confirm(`Сменить роль ${user.name}: ${ROLES[user.role]} → ${ROLES[sel.value]}?`)) {
        sel.value = user.role;
        return;
      }
      try {
        await api(`/admin/users/${user.id}`, { method: 'PATCH', body: { role: sel.value } });
        toast('Роль изменена. Пользователю нужно войти заново.');
        refreshData();
      } catch (err) {
        sel.value = user.role;
        toast(err.message, true);
      }
    });
  });

  $$('[data-toggle]', box).forEach((b) => b.addEventListener('click', async () => {
    const user = byId(b.dataset.toggle);
    const block = !user.is_blocked;
    if (block && !confirm(`Заблокировать ${user.name}? Он сразу выйдет из приложения и не сможет войти.`
      + (user.role === 'seller' ? ' Его товары пропадут из каталога.' : ''))) return;
    try {
      await api(`/admin/users/${user.id}`, { method: 'PATCH', body: { is_blocked: block } });
      toast(block ? `${user.name} заблокирован` : `${user.name} разблокирован`);
      refreshData();
    } catch (err) { toast(err.message, true); }
  }));

  $$('[data-products]', box).forEach((b) => b.addEventListener('click', () => {
    Object.assign(state.products, { sellerId: b.dataset.products, q: '', state: '' });
    go('products');
  }));
}

// ---------- таблицы страниц ----------

const RENDER = { dashboard: renderDashboard, orders: renderOrders, products: renderProducts, users: renderUsers };
const LOAD = { dashboard: loadDashboard, orders: loadOrders, products: loadProducts, users: loadUsers };

// ---------- запуск ----------

if (state.token && state.user) start();
else showLogin();
