# eday Seller (Android, Flutter)

Приложение продавца маркетплейса eday. Работает с тем же сервером
(`Desktop\shop\server`, Node.js + Express) и той же базой PostgreSQL `Shop_DB`,
что и iOS-приложение покупателя.

## Первый запуск

1. Сервер (один раз): в `Desktop\shop\server` выполнить `npm install multer`, потом `npm start`.
2. В этой папке:
   ```
   flutter create --platforms=android --org kz.eday --project-name eday_seller .
   flutter pub get
   ```
   `flutter create` не перезаписывает существующие файлы (lib, pubspec.yaml,
   AndroidManifest.xml, test), он только добавляет недостающие файлы Android.
3. Телефон: включить «Для разработчиков» → «Отладка по USB», подключить кабелем.
   `flutter devices` должен показать телефон.
4. `flutter run`

## Как телефон находит сервер (выбрать в приложении: шестерёнка на входе или Profile → Server)

| Способ | Адрес | Что нужно |
|---|---|---|
| Хот-спот ноутбука (для защиты) | `http://192.168.137.1:3000/api` | Windows: Параметры → Сеть → Мобильный хот-спот, телефон подключить к нему |
| USB-кабель | `http://localhost:3000/api` | `adb reverse tcp:3000 tcp:3000` после подключения телефона |
| Одна Wi-Fi сеть | `http://<IP ноутбука>:3000/api` | IP из `ipconfig` |

Кнопка **Test** в настройках сервера сразу проверяет связь.
Если по Wi-Fi/хот-споту не подключается — разрешить порт 3000 в брандмауэре
(командная строка от администратора):
```
netsh advfirewall firewall add rule name="eday 3000" dir=in action=allow protocol=TCP localport=3000
```

Тестовый продавец: `seller@shop.kz` / `123456`.

## Что умеет

- Вход и регистрация продавца (покупателя не пускает), сессия сохраняется.
- Dashboard: выручка, продано штук, заказы по статусам, товары, которые заканчиваются, лучшие товары, последние заказы.
- Мои товары: поиск, фильтр по наличию, добавление/редактирование с фото с камеры или из галереи, удаление.
- Заказы: фильтр по статусам, карточка заказа (покупатель, телефон, адрес, мои позиции), смена статуса New → Processing → Shipped → Delivered / Cancel.
- Новые заказы с iPhone появляются сами (проверка каждые 15 секунд) + уведомление внизу экрана.

## Структура

```
lib/
  main.dart                 запуск, провайдеры, AuthGate (вход ↔ приложение)
  data/                     SellerRepository (HTTP), ServerConfig, SessionStorage
  models/                   Product, Order, OrderStatus, SellerUser, SellerStats
  state/                    AuthCubit, ProductsCubit, OrdersCubit (flutter_bloc)
  screens/                  login, register, home_shell, dashboard, products,
                            product_form, orders, order_detail, profile
  widgets/                  карточки, чипы статусов, фото, настройки сервера
```
