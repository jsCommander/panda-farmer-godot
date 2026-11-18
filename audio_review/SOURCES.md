# Источники SFX

Подборка подготовлена **18 ноября 2026**. Все выбранные записи опубликованы под [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). Полный текст: [`licenses/CC0-1.0.txt`](licenses/CC0-1.0.txt).

## Наборы

| Каталог исходников | Автор | Первоисточник | Фактическая загрузка |
| --- | --- | --- | --- |
| `impact-sounds` | Kenney | [Impact Sounds](https://kenney.nl/assets/impact-sounds) | [GameSounds, зеркало набора](https://gamesounds.xyz/?dir=Kenney%27s%20Sound%20Pack/Impact%20Sounds) |
| `foley-sounds` | Kenney | Foley Sounds (1.0), архивный набор Kenney | [GameSounds, зеркало набора](https://gamesounds.xyz/?dir=Kenney%27s%20Sound%20Pack/Foley%20Sounds) |
| `rpg-audio` | Kenney | [RPG Audio](https://kenney.nl/assets/rpg-audio) | [GameSounds, зеркало набора](https://gamesounds.xyz/?dir=Kenney%27s%20Sound%20Pack/RPG%20Audio) |
| `interface-sounds` | Kenney | [Interface Sounds](https://kenney.nl/assets/interface-sounds) | [GameSounds, зеркало набора](https://gamesounds.xyz/?dir=Kenney%27s%20Sound%20Pack/Interface%20Sounds) |
| `ui-audio` | Kenney | [UI Audio](https://kenney.nl/assets/ui-audio) | [GameSounds, зеркало набора](https://gamesounds.xyz/?dir=Kenney%27s%20Sound%20Pack/UI%20Audio) |
| `music-jingles` | Kenney | [Music Jingles](https://kenney.nl/assets/music-jingles) | [GameSounds, зеркало набора](https://gamesounds.xyz/?dir=Kenney%27s%20Sound%20Pack/Music%20Jingles) |
| `magic-spell-sfx` | JaggedStone | [Magic Spell SFX](https://opengameart.org/content/magic-spell-sfx) | [magical_2.ogg](https://opengameart.org/sites/default/files/magical_2.ogg) |
| `freeze-spell` | artisticdude | [Freeze Spell](https://opengameart.org/content/freeze-spell-0) | [freeze.wav](https://opengameart.org/sites/default/files/freeze.wav) |
| `teleport-spell` | Ogrebane | [Teleport Spell](https://opengameart.org/content/teleport-spell) | [teleport.wav](https://opengameart.org/sites/default/files/teleport.wav) |

Официальные страницы Kenney подтверждают CC0 для доступных там наборов. Официальный сервер скачивания вернул HTTP 403, поэтому файлы Kenney загружены из публичного зеркала **GameSounds.xyz**, а не представлены как скачанные напрямую с Kenney.nl. В каждом архиве зеркала есть оригинальный `readme.txt` с автором, названием, версией набора и CC0; эти уведомления сохранены в `licenses/<source>.txt`. Для архивного Foley Sounds (1.0) это уведомление также служит подтверждением лицензии.

Авторство и CC0 для трёх эффектов магии проверены на соответствующих страницах OpenGameArt. На странице Magic Spell SFX автор дополнительно указывает «None needed» в поле атрибуции.

## Соответствие файлов

Точное соответствие **событие → A/B/C → исходное имя** находится в [`catalog.json`](catalog.json) и показывается на каждой карточке плеера. В [`data.js`](data.js) для каждого файла также сохранены:

- относительные пути к оригиналу и WAV-превью;
- длительность и число каналов;
- величина изменения усиления в dB;
- SHA-256 исходного файла и WAV-превью.

Исходные файлы в `originals/` не изменены. WAV в `sounds/` конвертированы и приведены к пику −6 dBFS для сравнения. Эти изменения не меняют исходную лицензию.

## Удобные кредиты (не обязательны по CC0)

> Sound effects: Kenney (kenney.nl), JaggedStone, artisticdude, Ogrebane (OpenGameArt.org). CC0 1.0.
