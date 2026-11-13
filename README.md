# Слова в бой! — Panda Learning Battle

Тестовый пошаговый учебный бой на **Godot 4.7.2**. Крупный вопрос наверху,
варианты над овечками. Кликните слово/овечку или нажмите **1–3**. Верный
ответ — удар, неверный — блок и контратака. **R** — новый бой.

## Запуск

Открыть `project.godot` и нажать **F5**. Сам уровень
`levels/battle/battle_level.tscn` также запускается напрямую через **F6**:
нет GameManager, загрузочной сцены и сохранённых данных, необходимых для старта.

```sh
/Applications/Godot.app/Contents/MacOS/Godot --path .
```

## Контент и настройки

- `game_data/learning/entries/*.tres` — пары «вопрос → ответ».
- `game_data/learning/decks/english_basics.tres` — колода и инструкция.
- `game_data/combatant/*.tres` — имена, здоровье, риги и цвета бойцов.
- `game_data/battle/encounters/meadow.tres` — состав боя, урон и тайминги.
- `game_data/battle/default_feedback.tres` — звуки, громкость, цвета эффектов.

Для другого предмета создайте свою колоду `.tres` и назначьте её в ресурсе боя.
Для другого уровня назначьте свой `BattleData` в поле `battle` сцены уровня.
Runtime-состояние — отдельный `BattleSession`; исходные `.tres` не изменяются.

Архитектура адаптирована из последнего main **ld-59 / game-teamlead**, commit
`3753e2a`. Используются `SB`, `DR`, `AM`, композиция компонентов и общий kit.
Старые ферма, GameManager, магазин и слоговая механика удалены; арт сохранён.

Подробные правила, архитектура и план: [спека](docs/LEARNING_BATTLE_SPEC.ru.md).

## Проверки

```sh
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --editor --import
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/battle_test.tscn
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 120
```

Графическая проверка с реальными кадрами (удар, блок, победа и клавиши 1–3):

```sh
/Applications/Godot.app/Contents/MacOS/Godot --path . res://tests/visual_test.tscn -- --output=/absolute/path/to/screenshots
```
