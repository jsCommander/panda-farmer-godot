# Выбранные SFX · CC0

Все 14 файлов — точные копии WAV из прослушанной пользователем подборки. Формат: **PCM 16 bit / 44.1 kHz**, пиковый уровень −6 dBFS, без обрезки и новых эффектов. Индивидуальная громкость настраивается в ресурсах игры, а не запекается повторно в файлы.

| Файл | Выбор | Исходник | Автор / набор |
| --- | --- | --- | --- |
| `hit.wav` | удар A | `impactPunch_medium_000.ogg` | Kenney / Impact Sounds |
| `whoosh.wav` | взмах A | `Woosh/woosh1.ogg` | Kenney / Foley Sounds |
| `magic.wav` | магия C | `teleport.wav` | Ogrebane / Teleport Spell |
| `landing.wav` | приземление A | `impactSoft_medium_001.ogg` | Kenney / Impact Sounds |
| `footstep.wav` | шаги A | `footstep_grass_000.ogg` | Kenney / Impact Sounds |
| `reward.wav` | награда A | `handleCoins.ogg` | Kenney / RPG Audio |
| `correct.wav` | правильный ответ A | `confirmation_001.ogg` | Kenney / Interface Sounds |
| `incorrect.wav` | ошибка B | `error_004.ogg` | Kenney / Interface Sounds |
| `complete.wav` | завершение B | `Audio (Steeldrum)/jingles-steel_00.ogg` | Kenney / Music Jingles |
| `ui_hover.wav` | наведение C | `tick_001.ogg` | Kenney / Interface Sounds |
| `ui_click.wav` | нажатие B | `click3.ogg` | Kenney / UI Audio |
| `ui_confirm.wav` | покупка / применить B | `confirmation_003.ogg` | Kenney / Interface Sounds |
| `ui_open.wav` | открыть меню B | `maximize_006.ogg` | Kenney / Interface Sounds |
| `ui_back.wav` | назад / закрыть C | `minimize_006.ogg` | Kenney / Interface Sounds |

## Источники и лицензия

- [Kenney Impact Sounds](https://kenney.nl/assets/impact-sounds).
- [Kenney Foley Sounds, архивное зеркало с оригинальным уведомлением CC0](https://gamesounds.xyz/?dir=Kenney%27s%20Sound%20Pack/Foley%20Sounds).
- [Kenney RPG Audio](https://kenney.nl/assets/rpg-audio).
- [Kenney Interface Sounds](https://kenney.nl/assets/interface-sounds).
- [Kenney Music Jingles](https://kenney.nl/assets/music-jingles).
- [Kenney UI Audio](https://kenney.nl/assets/ui-audio).
- [Ogrebane, Teleport Spell](https://opengameart.org/content/teleport-spell), [оригинальный WAV](https://opengameart.org/sites/default/files/teleport.wav).

Все записи опубликованы под **CC0 1.0**: коммерческое использование, изменения и распространение разрешены, обязательной атрибуции нет. Полный текст находится рядом в `CC0-1.0.txt`. Подробная история загрузки и уведомления авторов сохранены в `audio_review/SOURCES.md` и `audio_review/licenses/`.

## Подключение

- `game_data/audio/default_audio.tres`: UI, магия навыков/статусов, взмах, шаги и приземление. Появление врага использует мягкий контакт, а не монетную награду.
- `game_data/battle/default_feedback.tres`: удар, отдельное подтверждение ответа, ошибка/блок, контратака, победа/поражение и монеты. Для контратаки используется выбранный удар; для поражения — выбранная ошибка, не победная отбивка.
- `MapPanda` сообщает о контактах ног и приземлении через сигналы; уровень карты проигрывает их через общий `AM`. Нулевое перемещение, пауза и закрытие сцены не оставляют работающий цикл шагов.
- Подтверждение ответа, hover, шаги, появление врагов и периодические статусы тише основных ударов. Все звуки подчиняются существующим настройкам шины `Sfx`; музыка и пользовательские сохранения не менялись.
- Только эти 14 WAV входят в игровые ресурсы. Остальные кандидаты остаются в `audio_review/` под `.gdignore`.
