# Android: приложение продавца (Flutter)

Работает с тем же сервером и базой `shop`, что и сайт и iOS-приложение. Отдельный бэкенд не нужен.

## Что нужно, чтобы подключиться к БД

Просто запущенный сервер сайта (`shop/server`, `npm start`). Он уже подключён к PostgreSQL `shop`.
Если пароль PostgreSQL не `postgres`, запускайте так (PowerShell):

```powershell
$env:PGPASSWORD="ВАШ_ПАРОЛЬ"; npm start
```

Проверка: http://localhost:3000 открывается, вход `seller@shop.kz` / `123456` работает на сайте.

## Запуск приложения

В папке `seller_app`:

```bash
flutter create --platforms=android --org kz.eday --project-name eday_seller .
flutter pub get
```

Если после `flutter create` запускается стандартный счётчик, значит `lib/main.dart` или `pubspec.yaml` перезаписались:
верните их из архива и снова выполните `flutter pub get`.

Разрешите HTTP: в `android/app/src/main/AndroidManifest.xml` в тег `<application ...>` добавьте
`android:usesCleartextTraffic="true"`.

Запустите эмулятор (Android Studio → Device Manager), затем `flutter run`.
Эмулятор видит ваш компьютер по адресу `10.0.2.2` (уже стоит в `lib/config.dart`).

## Реальный телефон

В `lib/config.dart` поставьте `http://<IP ноутбука>:3000/api` (IP: `ipconfig`), телефон и ноутбук в одной Wi-Fi.
Порт 3000 должен быть разрешён в брандмауэре Windows.

## Что умеет приложение

- Вход продавца (покупателя не пускает)
- Мои товары: просмотр, добавление, редактирование (нажатие на товар), удаление (если товар уже в заказах, сервер скрывает его, остаток 0)
- Заказы с моими товарами: адрес, телефон, состав, смена статуса (новый → в обработке → в пути → доставлен / отменён)
- Потяните список вниз, чтобы обновить
