# Происхождение аудио

## Текущие SFX

Активные звуковые эффекты заменены выбранными пользователем CC0-записями из `sfx/`. Список 14 файлов, авторы, источники и лицензия: [`sfx/README.md`](sfx/README.md). Выбор: `audio_review/sfx-selection.json`. Музыка описана ниже.

## Battle music v1–v5 — кандидаты ACE-Step

По запросу пользователя `battle_music_v1.mp3` подключён ко всем боям через
`game_data/audio/default_audio.tres`. Версионируется только выбранный v1;
варианты v2–v5 и скрипт генерации остаются локальными кандидатами/инструментами.
Каждый MP3 — 120 секунд, 192 кбит/с, копия соответствующего зонного рендера без новой генерации.

| Ассет | Зона | Исходный рендер в `releases/ui-review/music/zones-chiptune-v1/` |
|---|---|---|
| `battle_music_v1.mp3` | Живой лес | `forest/forest.mp3` |
| `battle_music_v2.mp3` | Фабрика роботов | `robots/robots-v2.mp3` |
| `battle_music_v3.mp3` | Подводный мир | `ocean/ocean.mp3` |
| `battle_music_v4.mp3` | Космическая экспедиция | `space/space.mp3` |
| `battle_music_v5.mp3` | Некрополь | `numbers/necropolis.mp3` |

Сгенерированы `scripts/music/acestep_music.py`: ACE-Step 1.5 Turbo, `cover-nofsq`,
8 шагов, strength 0.6, seeds 43434–43438. Источник — первые 120 секунд
`Down Under` — 8-Bit Misfits, альбом `8-Bit New Wave`; отдельный стилевой
референс — первые 20 секунд той же записи. Полные параметры и хеши сохранены рядом с WAV
в исходных каталогах рендеров. Генерация с референсом сама по себе не подтверждает
права на публичное распространение производных треков; их нужно проверить отдельно.

## Прежние файлы и музыка

Скопировано локально по запросу владельца проектов; исходные checkouts не изменялись.

| Здесь | Источник |
|---|---|
| `map_calm.mp3` | `ld-58/assets/music/music_synth_calm_normalized.mp3` |
| `battle_bass.mp3` | `ld-58/assets/music/music_bass_normal_normalized.mp3` |
| `punch.ogg`, `counter.ogg` | `ld-58/assets/sfx/sfx_punch1_normalized.ogg`, `sfx_punch2_normalized.ogg` |
| `click.wav`, `coin.wav`, `block.wav`, `explosion.wav`, `dash.mp3` | `game-teamlead/assets/sfx/click.wav`, `pickupCoin.wav`, `hitHurt.wav`, `explosion.wav`, `whip_shot_2.mp3` |

Карта использует спокойный synth/calm; прежний bass/normal сохранён, но бой теперь
использует `battle_music_v1.mp3`. Повторение музыки и crossfade остаются в существующем
аудиоменеджере. Названия источников не подменяют атрибуцию исходных
авторов: перед публичным распространением нужно сохранить их исходные лицензии.
Прежние SFX сохранены как исходные ассеты проекта, но текущие аудиопрофили на них больше не ссылаются.
