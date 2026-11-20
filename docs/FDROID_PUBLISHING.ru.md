# Публикация Android

```sh
./publish_fd.py
```

Команда увеличивает последнюю часть версии (`0.3.11 → 0.3.12`) и Android
`versionCode`, вызывает `build_android.sh`, обновляет и подписывает каталог
через `fdroid update`, затем отправляет публичные файлы в `jsCommander/fdroid-repo`.
GitHub Pages разворачивает их по прежнему адресу:

```text
https://jscommander.github.io/fdroid-repo/fdroid/repo
```

В F-Droid достаточно обновить репозитории. Повторно добавлять источник не нужно.
Сохраняются две последние версии панды; другие приложения не удаляются.

## Окружение

Пути к существующим ключам, их alias и пароли читаются только из переменных
окружения. Ключи могут лежать в любом месте вне исходников; скрипт не создаёт,
не перемещает и не копирует их. В `~/.zshrc` (или `~/.bashrc` для Bash):

```sh
export FDROID_KEYSTORE="/absolute/path/catalog.p12"
export FDROID_KEY_ALIAS="catalog-alias"
export FDROID_KEYSTORE_PASSWORD="catalog-password"

export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="/absolute/path/android.keystore"
export GODOT_ANDROID_KEYSTORE_DEBUG_USER="androiddebugkey"
export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD="android-password"
```

Это пример значений, не обязательная структура папок. Если пароль ключа каталога
отличается от пароля keystore, дополнительно задаётся `FDROID_KEY_PASSWORD`.
Для всех приложений используются один Android-ключ и один ключ каталога.
Смена сертификатов блокирует публикацию. Пароли не записываются в рабочий конфиг
F-Droid или публичные файлы. Для подписи APK их получает штатный экспортёр Godot.

Экспорты можно хранить в отдельном приватном файле и подключать его через `source`.
После изменения окружения открой новый терминал или выполни `source ~/.zshrc`.
Godot, JDK, SDK и доступ к GitHub уже настроены.

## Что можно менять

- `fdroid/metadata.json` — название и описание игры.
- `fdroid/icon.png` — иконка игры и каталога.
- `fdroid/publish.json` — каталог, ID приложения и число сохраняемых версий.
- `export_presets.cfg` — текущая версия; обычная публикация увеличит её patch.

```sh
./publish_fd.py --minor       # увеличить среднюю часть версии
./publish_fd.py --major       # увеличить первую часть версии
./publish_fd.py --check       # проверить окружение без изменений
./publish_fd.py --local-only  # собрать APK и каталог, не загружая на GitHub
```

`--local-only` тоже увеличивает версию. APK находится в `releases/android/Panda.apk`,
логи и готовый каталог — в `releases/fdroid/publish-*/`. Сборка, игровые проверки и
экспорт остаются в `build_android.sh`; последовательность публикации видна в
`main()` файла `publish_fd.py`.

Публикация ждёт успешного завершения всего `build_android.sh`: создания и подписи
APK, затем запуска проверок ресурсов и интерфейса из самого APK. Если эти проверки
падают, временный APK может уже существовать в `.godot/android-build/`, но новая
сборка не переносится в `releases/android/` и не загружается в каталог.
