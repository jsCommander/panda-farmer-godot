class_name Constants extends RefCounted

enum BattleState { AWAITING_ANSWER, RESOLVING, VICTORY, DEFEAT, CHOOSING_CHALLENGE }
enum Sfx { HIT, BLOCK, COUNTER, WIN, LOSE, COIN, CLICK, HOVER, PURCHASE, EQUIP, MENU_OPEN, MENU_CLOSE, DASH, SPAWN, SKILL_ATTACK, SKILL_SUPPORT, ULTIMATE, BURN, POISON, FREEZE }
enum Music { MAP, BATTLE }
enum CosmeticSlot { HEAD, HAND }
enum SkillVisual { LIGHTNING, FIREBALL, SHIELD, HEAL, ICE, DRAIN, METEOR, RENEWAL, THORNS, CHAIN, POISON }
enum SkillKind { ATTACK, SUPPORT, ULTIMATE }

const MAP_SCENE: String = "res://levels/world/world_map.tscn"
const BATTLE_SCENE: String = "res://levels/battle/battle_level.tscn"
const HIDDEN_MAP_TITLE: String = "???"
