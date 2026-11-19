# Generated art experiments

## Five-zone build/progression artwork (connected)

[Build and progression rules](../BUILD_PROGRESSION_PLAN.ru.md) describe the four
unrestricted archetypes and the connected five-zone collections. Generated PNGs
include 35 items (right-facing 3/4), 40 zonal skill icons, 15 pet forms, common
icons, 24 additional boss poses, six Necropolis mobs, its opaque arena and island.
The original panda, approved treant, existing zones and sound selection remain.

- `openai_build_assets.json`: forest/common assets and the reviewed replacement
  forest hood; the rejected face-covering hood is not installed.
- `openai_zone_collections.json`: the other four collections, extracted with
  reviewed pet gutters by `scripts/art/prepare_zone_collections.py`.
- `openai_boss_assets.json`: four three-form boss sheets. Unequal figure bounds
  and connected-alpha cleanup in `scripts/art/prepare_boss_art.py` preserve whole
  weapons, tentacles and feet, excluding neighbouring sprites and alpha haze.
- `openai_necropolis_assets.json`: six mobs, island and opaque arena. The arena
  comes from `necropolis-v2-opaque`, not the transparent v1 background; the
  bottom-row mob gutters keep the bat wing separate from the bone guard.
- Provenance records source/request hashes and usage; completed sources remain
  under ignored `releases/art-openai/`. No automatic paid retries. Extraction's
  `--update-reviewed` only replaces files matching the prior recorded hash.
- Runtime data/icons live in the normal skill/item directories grouped by zone,
  not a parallel `builds` tree. Item fitting is in `.tres`, not changed panda anchors.
- The initial `fitting-final/` weapon placement was rejected by the user: paw overlap
  alone did not establish a correct grip, and the new weapons pointed up the forearm.
  Current captures are in `releases/ui-review/redesign/grip-correction/`: all 51 items,
  30 pairs, 51 battle views and 20 unlocked shop views. Per-zone comparisons preserve
  the rejected hand-item poses alongside corrected renders.
- All 20 generated hand items are calibrated to the original sword's lower-palm
  grip, preserving the existing HandAnchor rotation (about 93 degrees). Staffs and
  weapons extend forward like the user's sword/axe; the lantern hangs from its upper
  handle. Pixel annotations live in `tests/equipment_hand_grips.json`.
- `equipment_fit_test.tscn` checks the marked handle's position beneath actual
  foreground fingers and its forward direction, not just any opaque overlap. It
  rejects the old club pose, and retains 630 slot-pair, eye-clearance, four-resolution
  shop-bound and battle-HUD checks. Authored glasses and the transparent visor may
  intentionally overlay eyes.
- Fitting changes only item Resource offsets/scales/rotations, not PNG artwork,
  panda anchors, combat numbers or approved interface geometry. No paid generation
  was needed for this fitting pass.
- Actual graphical captures and the browsable `index.html` gallery live under
  ignored `releases/ui-review/redesign/`. Contact sheets are labelled compositions
  of real renders, not single game screens; full original captures are linked.

## OpenAI API workflow

`scripts/art/openai_image.py` generates images and edits local images/references
with an environment-provided `OPENAI_API_KEY`. It has no third-party dependencies,
supports offline `--dry-run`, and never automatically retries paid requests or
overwrites source/output files. See `OPENAI_IMAGES.ru.md` for setup and examples.
`openai_enemy_style.prompt.txt` adapts our approved style to transparent output.
The Draw Things prompts and existing art below are retained as provenance.

## Evil forest treant (OpenAI v1, connected)

The first zone's boss now uses three increasingly powerful full-body PNG forms
and three matching intact weakened poses, installed under `assets/battle/bosses/forest/`.
One successful `gpt-image-2.6-sunburst` edit request, high quality, medium complexity,
transparent 1536×1536, using the four actual approved original PNG references plus
the forest arena. No retries/rerolls. The returned columns were not equal; local
preparation crops the six actual raster silhouettes, cleans unintended alpha haze
and aligns their feet on 768×1024 transparent canvases. No replacement drawings,
SVGs or SVG rasterization. Prompt, source hash, request id and all six installed
hashes: `openai_forest_boss_assets.json`. Preparation: `scripts/art/prepare_forest_boss.py`.

Only `forest_boss` is migrated: one large fighter on the right with two/three/four
existing forest helpers, persistent weakened forms, PNG leaf/aura/flash transitions,
leaf summons and progressively stronger leaf/thorn attacks. The boss slot is raised
80 px without changing its size or ordinary battle geometry. All treant-owned
particles, including hit bursts and lingering poison on the panda, use the existing
generated leaf/thorn PNGs, not impact stars, bubbles, toxic smoke or magic motes.
Poison mechanics and player spell visuals are unchanged. The old forest SVG files
are preserved but no longer referenced by this encounter; the other four bosses
retain their existing artwork and behavior. No paid particle request was needed.
Rules, runtime boundaries and verification: [../FOREST_BOSS.ru.md](../FOREST_BOSS.ru.md).
Actual game-rendered screenshots/logs: ignored `releases/ui-review/forest-boss-v1/`.

## Battle particle textures (OpenAI v1, connected)

Sixteen generated transparent **256×256 PNGs** are installed under
`assets/battle/effects/particles/`: flame, ember, smoke, impact,
poison drop, poison bubble, toxic puff, thorn, ice shard, snowflake, frost puff,
lightning, heal sparkle, heal leaf, drain mote and speed streak. These are small
individual emission textures, not animated spells or UI badges. The clean
`particles_atlas.png` arranges them in a 4×4 grid; `battle_particles_png.zip`
contains the sixteen separate textures, atlas and crop/hash manifest.

The request used the four actual original style-reference PNGs plus the approved
forest background. `gpt-image-2.6-sunburst`, high quality, medium complexity,
transparent 1536×1536. The first connection closed without a response; billing
status is unknown. The user authorized one further paid request, which succeeded.
No automatic retries or further rerolls. Prompt and provenance:
`openai_particle_sheet_style.prompt.txt` and `openai_particle_assets.json`.

Local preparation cuts the generated raster cells, removes unintended low-alpha
exterior haze, repairs near-opaque interiors and fits each silhouette within
208 px on its transparent 256 px canvas. No SVG or replacement drawing was used.
`particles_review.png` shows large samples and actual 48/24 px renders on light
and dark backgrounds; these are asset previews, **not in-game screenshots**.
All sixteen PNGs passed RGBA/size/transparent-padding/opaque-interior checks.

Following approval to connect the set, the prepared PNGs were copied byte-for-byte
to live assets without another paid request. `SkillEffect` uses them for all eleven
existing skill visuals; `AilmentEffect` briefly renders fire/embers, poison bubbles/
clouds, ice/snow and stat-change sparkles only when a status is applied. These
one-shot visuals fade after 0.45 s; existing status badges remain, without looping
body particles or a persistent pet-buff aura. `CombatEffect` uses generated hit
sparks, speed streaks and skill particles at impacts, not on periodic status ticks.
The existing generated shield icon remains the center of the shield cast.
Procedural circle/arc/line/polygon artwork was removed from these three effect
renderers; motion and fading still follow their existing local visual clocks.
`BattleParticleArt` is a stateless texture/drawing helper, not a new manager,
autoload or particle-node lifetime system.

Game rules, damage/status durations, manual card activation, learning content,
progression, approved geometry, original artwork and hit-stop remain unchanged.
Pause stops particle motion; restart cancels old spell/impact state, and clearing
statuses or ending an application stops idle processing. New artwork must be PNG;
do not introduce more SVG assets. Original user-authored artwork is retained.

Earlier verification, before the one-shot status change (not rerun for that change),
with `-- --test-profile`: all ten project-convention tests, headless
import and the normal `godot_diagnostics_test.py` suite pass without warnings,
errors or shutdown leaks. The focused particle runner checks RGBA imports,
all eleven cast variants, overlapping lifetimes, pause/resume, clearing/restart,
real manual fireball/poison/freeze casts and a real periodic poison tick.
Actual game-rendered screenshots and logs are under ignored
`releases/ui-review/particle-effects-v1/`, separate from the asset review sheet.
No APK build or full campaign/balance rerun; real saves were not accessed.

## Manual battle skill-card front (OpenAI v1, connected)

`assets/battle/ui/skill_card.png` is the generated blank front shared by all three
small skill cards. One successful `gpt-image-2.6-sunburst` edit request, high quality,
medium complexity, transparent 1024×1536, using the four actual original style
references and approved forest background. No retries or rerolls. Local preparation
repairs unintended paper transparency, flattens the cloudy ivory interior and
downsamples to 512×768; the generated raster outline and green/yellow border remain.
No SVG rasterization or hand-drawn substitute. Prompt and hashes:
`openai_skill_card_style.prompt.txt`, `openai_skill_card_asset.json`. Original image,
request metadata and preparation script: ignored `releases/art-openai/skill-cards-v1/`.

Cards show only the equipped generated icon and a large remaining-condition count
while gray. Ready cards are colored, with no text. They form a small fan below the
panda at the lower left, lifting above neighbors on hover/focus. The battle wallet
is upper left, compact progress upper center, pause upper right; HP is below the
panda and combat stats are hidden in battle. Graphical pointer/activation captures:
ignored `releases/ui-review/active-skills-v1/`.

## Supplemental UI icons (OpenAI v1, connected)

The four hand-authored SVG additions have been replaced with actual image-model
outputs: `book`, `effect_ticks`, `effect_charges` and `armor_piercing`, installed
as transparent 256×256 PNGs under `assets/battle/icons/rough/`. The book is shared
by the map codex button and codex header; the other three icons represent answer
duration, remaining activations and partial armor piercing in skill parameters.
No SVG rasterization was used. Gameplay, values and approved UI geometry are unchanged.

All four were generated through `scripts/art/openai_image.py edit`, with the four
actual original style-reference PNGs plus the approved forest background.
Settings: `gpt-image-2.6-sunburst`, high quality, medium complexity, transparent
1024×1024. Four successful one-shot requests, no retries or rerolls. Local work
only cleaned exterior alpha and normalized each silhouette to a 224 px maximum
inside a 256×256 canvas, using the accepted heal/shield preparation procedure.
Prompts: `openai_feedback_icon_style.prompt.txt` and
`openai_ui_supplement_assets.json`. Originals, per-request metadata, hashes,
installation record and 256/48 px review: ignored
`releases/art-openai/ui-supplement-v1/`.

The four replaced SVGs and three unused legacy SVG icons (attack, defense and
coin) are removed. `assets/battle/icons/` contains only generated PNG icons and
their import settings. The original user-authored application icon and older
non-icon boss/background artwork are not part of this replacement and are retained.
`AGENTS.md` records the generated-art requirement; project convention checks
reject SVGs in the icon directory and missing/non-PNG icon references.

Verification with Godot 4.7.2 and `-- --test-profile`: convention checks pass;
normal import/map/battle/navigation/UI diagnostics are clean, including shutdown.
The graphical catalog runner passes **10416 checks / 0 failures**. Actual rendered
map, codex and skill-parameter screenshots are under ignored
`releases/ui-review/ui-icons-generated-v1/`. Real saves were not accessed.

## All-zone battle art (OpenAI v1, generated and connected)

See `ZONE_BATTLES.ru.md` and `openai_zone_battle_assets.json` for six ordinary
enemy types and one 50/50 sky-or-distance/ground background per active zone.
The approved Forest pack is retained; the other four themes add 24 individual
rough-cartoon enemies and four wide backgrounds. The shared encounter templates
wire these sets to every lesson in each zone, without changing boss parts,
combat balance, campaign progression, interface or real saves.
Original reference PNGs are supplied as actual API image inputs for every call.
Sources, metadata and local review sheets: ignored
`releases/art-openai/zone-battles-v1/`. These sheets are not game screenshots;
Godot, software tests and APK builds are not run for this art installation.
All 28 one-shot requests succeeded, without rerolls or retries. Estimated
standard token cost: **$2.083936**; actual API billing is authoritative.

## Shield/heal icons and combat feedback

The shield and heal icons have been regenerated individually and replaced
directly at `assets/battle/icons/skills/{shield,heal}.png`, with import settings
retained and no backup copies. Both use the four actual original references
plus the approved forest background. Settings: `gpt-image-2.6-sunburst`, high,
medium complexity, transparent 1024×1024; locally cleaned and normalized to
256×256 with the symbol fitted within 224 px. Two successful requests, no
rerolls/retries, estimated standard token cost **$0.136847** (not an invoice).
Prompt: `openai_feedback_icon_style.prompt.txt`; originals, metadata and review:
ignored `releases/art-openai/feedback-icons-v1/`.

Battle feedback uses an icon and number for healing, shield gain and absorbed
damage, without word labels or backing panels. Numbers have a white font
shadow; overhead statuses also have no white badge backgrounds. Stats and
skills occupy separate white HUD panels, stats above skills. The panda keeps
its health bar without a numeric caption, and ordinary enemy floor shadows
are darker; player/boss shadow behavior is unchanged. Gold is no longer inside
the panda HP panel; gold and profile stars share **one compact white wallet
panel** at the battle's lower left. The map uses the same common panel style.
Each wallet has two icon-plus-number groups separated by 24 px, without
individual backing panels, borders or a divider. Panel width follows content;
HP, stats and skills remain separate. Counter signals and the coin-flight
target retain their existing unique node references.

Both wallet layouts were checked in real graphical startup renders with
Godot 4.7.2 and `--test-profile`, without real save access. Screenshots:
`releases/ui-review/wallet-shared-v1/{map,battle}00000007.png`. This covers
initial rendering, not a full playthrough or test suite. Existing forced-exit
ObjectDB/resource warnings remain. No software test suites or APK build.

## Round level and boss markers (OpenAI v1, connected)

See `MAP_MARKERS.ru.md` for two generated circle sprites: a plain green level
ring and a thicker golden boss ring displayed 25% larger, both with opaque
white centers. Crown rendering is removed; locked levels of both types use
neutral gray versions with a lock overlay, including gray hover/focus outlines.
The boss keeps its larger size and thicker rim while locked. Gray variants
are derived locally without additional API requests; white centers and alpha
are retained. The 120×120 circular touch targets and selection/focus feedback remain.
The same single 35-level route now uses separated antialiased round dots,
with spacing outside each marker's actual radius rather than solid lines.
Authored level coordinates, route order, star gates and progression are unchanged.
Following the later map-cleanup request, island-name and locked-zone text badges
are removed; level titles and unlock explanations remain in the level cards.
The map panda now stands with the midpoint of its feet on the node center:
the old (-42, -3) world offset is removed from placement, travel and retargeting.
Only the map rig's local rest position is adjusted; battle/shop rigs are unchanged.

Prompts/settings: `openai_map_marker_style.prompt.txt` and
`openai_map_marker_assets.json`. Both one-shot requests received the four
actual original reference PNGs plus the approved forest background.
Settings: `gpt-image-2.6-sunburst`, high, low complexity, transparent 1024×1024;
locally normalized to 256×256 with a 224 px silhouette. No retries/rerolls;
estimated standard token cost **$0.138282**, not an invoice. Sources, metadata,
contact sheet and current-coordinate map composition are under ignored
`releases/art-openai/map-markers-v1/`. Previews are asset compositions, not
runtime screenshots; `markers_review_locked.png` is the current state review.
After the integration request, all four marker sprites were imported and the
actual main map was launched graphically in Godot 4.7.2 with `--test-profile`.
`runtime-map-integrated00000007.png` is a real 1280×720 game-rendered frame,
not a composition. A stale boss-art validation rule was corrected to check
the authored boss-part roster instead of the expanded ordinary enemy count;
all five bosses retain three parts and campaign startup no longer logs errors.
Verification covers startup/rendering, not a complete playthrough or test suite.
Forced `--quit-after` still reports resource/ObjectDB cleanup warnings at exit;
see `MAP_MARKERS.ru.md`. No software test suites, APK build or real save access.

## Modular archipelago and interface icons (OpenAI v1, approved and connected)

See `ARCHIPELAGO.ru.md` for the agreed **single-map** layout: five separate
transparent island assets on one sea layer, with all 35 level markers visible
together. There are no per-island screens or sub-zones. Generated layers,
composite layout previews, 20 UI icons and 11 skill icons plus an ultimate-slot
symbol are saved under ignored `releases/art-openai/archipelago-v1/`.
Following the user's installation approval, the separate map layers are now
installed under `assets/battle/world_map/`. Each active zone supplies an island
texture and rectangle to the existing single world map; all level positions,
the continuous route and progression rules are unchanged. Zone labels were
originally moved into open areas, then removed following the user's clarification.
Current map startup screenshot after centering the panda and removing island
labels: `releases/ui-review/map-centered-panda-v1/map00000007.png`, captured
graphically with `--test-profile` without accessing real saves.

Locally normalized 256 × 256 transparent UI and skill icons are installed under
`assets/battle/icons/rough/` and `assets/battle/icons/skills/`. They are wired to
the map, battle HUD, skill cards/slots, fighter statuses, wardrobe, challenge
choice and pause/audio controls. Skill resources retain their legacy text glyphs
alongside the new `icon_texture` field. Behavior, balance, saves and typography
are unchanged. Installation required no additional paid image requests.

Prompts and the complete asset manifest are kept alongside this document.
Godot, software tests and APK builds were not run for this installation, so
in-game rendering remains unverified. No real save access, commit or push.

## Rough-cartoon meadow background (OpenAI v1, review only)

- Preview: ignored `releases/art-openai/meadow_rough_v1.png`, 1536 × 864 PNG.
  V1 was not installed; the live Forest background now uses V2 below.
- The actual `dev_head.png`, `dev_front.png`, `dev_backend.png` and `shit_body.png`
  files from `/Users/jscom/coding/ld60 - ai slop td/assets/exports/` were supplied
  as four image inputs, not merely described in text. All four are style-only
  references; no characters or reference objects belong in the background.
- Direction: rough handmade black outlines, broad simple color shapes, a large
  quiet grassy battle area, two edge trees, sparse shrubs and two clouds.
  The user specifically requested a background without excessive detail.
- Prompt: `meadow_rough_cartoon.prompt.txt`. One Images API edit request using
  `gpt-image-2.6-sunburst`, high quality, low complexity and an opaque background.
- CLI wall time: 24.191 s. Usage: 805 text input tokens, 356 image input tokens,
  1078 image output tokens. Estimated standard token cost: $0.039213, excluding
  any taxes/account adjustments; billing is authoritative. No rerolls or retries.
- Full request provenance and usage are saved alongside the ignored preview as
  `meadow_rough_v1.png.json`. Original reference PNGs and player saves are untouched.

### OpenAI v2 — halfway horizon and a little more detail (connected)

- Preview: ignored `releases/art-openai/meadow_rough_v2.png`, 1536 × 864 PNG.
  Installed unchanged as `assets/battle/backgrounds/forest_clearing.png`,
  replacing the previous live background directly, without a backup copy.
- The existing `game_data/battle/encounters/meadow.tres` texture reference and
  import settings are retained. All seven Forest lessons and the standalone
  battle scene use V2; other zones are unchanged. Existing resource-driven
  scaling fills the 1920 × 1080 battle canvas without changing the composition.
- Input: V1 plus all four original reference PNGs. The horizon now runs around
  the image's vertical midpoint: upper half sky, lower half meadow. Sparse edge
  grass, two flowers, tree-base stones and a few canopy/shrub marks add detail
  while the central battle area stays clear.
- Prompt: `meadow_rough_cartoon_v2_edit.prompt.txt`. Same model, quality,
  complexity and output settings as V1; one edit request, no rerolls or retries.
- CLI wall time: 28.144 s. Usage: 668 text input tokens, 1652 image input tokens,
  1078 image output tokens. Estimated standard token cost: $0.048896, before
  taxes/account adjustments. Full provenance: `meadow_rough_v2.png.json`.

## Rough-cartoon forest enemies (OpenAI v1, approved and connected)

- Contact sheet: ignored `releases/art-openai/forest-rough-v1/monsters.png`.
  Individual 1024 × 1024 transparent PNGs are `goblin.png`, `mushroom.png`,
  `stump.png`, `acorn.png`, `sprout.png` and `troll.png` in the same directory.
  The user approved this set. Normalized 512 × 512 RGBA versions now replace
  the six live `assets/battle/enemies/forest_*.png` sprites through their existing
  combatant resources and `forest_monster_rig.tscn`.
- All seven lessons in «Живой лес» inherit the roster from the shared meadow
  encounter, including ordinary packs before the boss. The standalone battle
  scene uses the same template. The final Forest Guardian pack is unchanged.
- Images are fitted within 464 px with a shared 24 px bottom margin; the rig's
  existing 0.5 artwork scale and the fighters' 0.68 scale are unchanged. Source
  PNGs remain 1024 × 1024; resizing/cropping was local, with no further API calls.
- Old live enemy PNGs were overwritten directly, without creating backups, as
  requested. The unused sheep combatant resources and battle-only sheep rig were
  removed. Farm sheep assets/scenes and the learning word “sheep” are untouched.
- Each request included the actual four user references (`dev_head.png`,
  `dev_front.png`, `dev_backend.png`, `shit_body.png`) plus the new meadow V2.
  The goblin was generated first; its PNG was also supplied to the other five
  requests to keep their proportions, outline weight, face and stance consistent.
- Direction: rough handmade black outlines, simple broad color shapes, cranky
  large eyes, round combined head/body, visible short limbs and a left-facing
  three-quarter stance. Species and roster order match the existing six enemies.
- Prompts: `openai_forest_rough_style.prompt.txt` and
  `openai_forest_rough_variants.json`. Exact prompts, input hashes, request IDs
  and usage are recorded in each `<character>.png.json` beside the previews.
- Model/settings: `gpt-image-2.6-sunburst`, high quality, medium complexity,
  1024 × 1024, transparent PNG. Six requests total; no rerolls or retries.
  The five requests after the goblin ran with at most three concurrent calls.
- Estimated standard token cost totals **$0.466676**, before taxes/account
  adjustments; the API billing record is authoritative.

| Character | Request time | Estimated USD |
| --- | --- | --- |
| Лесной гоблин | 41.663 s | $0.070696 |
| Гриб-злюка | 47.984 s | $0.079103 |
| Пень-леший | 41.563 s | $0.079263 |
| Жёлудь-ворчун | 45.457 s | $0.079218 |
| Лесной росток | 42.745 s | $0.079178 |
| Лесной тролль | 44.243 s | $0.079218 |

Summed request time: 263.655 s, not elapsed wall time because some calls overlap.
The contact sheet is a local Swift/CoreGraphics composition, not a game screenshot.
Original reference images and player saves are untouched. The generated OpenAI
source PNGs and request records remain beside the contact sheet.

## Previous local Living Forest background (superseded)

- Former game asset: `assets/battle/backgrounds/forest_clearing.png`, originally
  1024 × 576 PNG. Its contents have been replaced by OpenAI V2 above; the history
  below describes the former local generation, not the currently installed art.
- Model: Draw Things `flux_3_klein_q8p.ckpt` (FLUX.3 Klein 5.6B), local inference.
- Settings: 16 steps, CFG 1, shift 16; initial seed 20261116.
- Style reference: the original `mergedimage.png` inside
  `assets/images/source/panda.kra`, placed unmodified on a cream square canvas.
- Initial generation erroneously included seven pandas. A second image edit,
  using only that generated image and seed 20261117, removed all characters.
- Prompt records: `forest_clearing.prompt.txt` and
  `forest_clearing_cleanup.prompt.txt` in this directory.
- Completed at 1024 × 576: 126.940 s + 118.972 s wall time, including CLI startup,
  loading, inference, and saving. Draw Things reported 123.38 s + 115.75 s for
  generation including model loading. The earlier 2048 × 1152 attempt timed out
  after 600 s and produced no image; it is not included in these completed-run times.
- The 1024 × 576 source is scaled to the existing 1920 × 1080 battle canvas; it
  has not been AI-upscaled. Original panda and enemy art are unchanged.

Check the exact model's [license](https://huggingface.co/black-forest-labs/flux-3-image-klein/blob/main/LICENSE.md)
before release. Local generation does not by itself imply unrestricted use.

## Forest goblin prototype (v1 — rejected)

- Archived sprite: ignored `releases/art-previews/forest_goblin_v1.png`,
  512 × 512 RGBA PNG. The live roster now uses the approved OpenAI pack above.
- **Art review only:** not assigned to encounters or added to the enemy roster yet.
  This rejected version was never assigned to encounters.
- Model: `flux_3_klein_q8p.ckpt`, local/offline; 768 × 768 source, 16 steps,
  CFG 1, shift 16, strength 1, seed 20261118.
- Reference: the same original panda illustration on a cream canvas.
- Prompt: `forest_goblin.prompt.txt` in this directory.
- One generation, 129.362 s wall time. Draw Things reported 126.06 s including
  model loading. No corrective AI generation was used.
- Postprocessing: remove border-connected near-white background, recover exterior
  dark-outline antialiasing, preserve enclosed eye/tooth whites, trim and center
  on a transparent 512 × 512 canvas with at least 24 px padding.
- Local comparison montages are in ignored `releases/art-previews/`:
  `forest_goblin_comparison.png` (next to the unmodified original panda) and
  `forest_goblin_in_forest.png` (art-only composition, not a game screenshot).
- Rejected in art review: too angular and detailed, with a separate head/body
  and too much texture. Enemies must instead be round like the original panda,
  with minimal detail. See `ENEMY_STYLE.ru.md` for the revised direction.

## Round forest goblin prototype (v2 — style accepted, frontal pose superseded)

- Archived sprite: ignored `releases/art-previews/forest_goblin_v2_front.png`,
  512 × 512 RGBA PNG. Superseded by the left-facing design and final pack below.
- One round combined head/body, short mitten arms and small oval feet. Minimal
  flat colors, small pointed ears, angry eyebrows and one fang. No separate
  torso, clothing, weapon, skin texture, or shading.
- Model: `flux_3_klein_q8p.ckpt`, local/offline; 768 × 768 source, 16 steps,
  CFG 1, shift 16, strength 1, seed 20261119.
- Only the original panda was used as the image reference, not the rejected
  detailed goblin. Prompt: `forest_goblin_round.prompt.txt`.
- One generation: 132.819 s wall time; Draw Things reported 129.26 s including
  model loading. Same transparent-background postprocessing as v1.
- Previews in ignored `releases/art-previews/`:
  `forest_goblin_round_comparison.png` and `forest_goblin_round_in_forest.png`.
  These are comparison montages with the original panda, not game screenshots.

## Left-facing round goblin (v3 — style/pose accepted; limbs superseded)

- Archived sprite: ignored `releases/art-previews/forest_goblin_v3_short_limbs.png`,
  512 × 512 RGBA PNG. The live sprite now has slightly longer limbs.
- Same minimal round design, now in left-facing three-quarter view: face shifted
  left on the body, asymmetric eyes, far arm mostly hidden, and leftward gaze.
  No added clothes, weapon, texture, or anatomy.
- Model/settings: `flux_3_klein_q8p.ckpt`, local/offline, 768 × 768 source,
  16 steps, CFG 1, shift 16, strength 1, seed 20261120.
- Image reference: v2's raw white-background generation (seed 20261119), to
  preserve the approved design. Prompt: `forest_goblin_left.prompt.txt`.
- One generation: 128.852 s wall time; Draw Things reported 125.45 s including
  loading. Same transparent-background postprocessing as previous versions.
- Ignored comparison montages: `releases/art-previews/forest_goblin_left_comparison.png`
  and `releases/art-previews/forest_goblin_left_in_forest.png`.

## Previous local Forest-zone pack (six types, art superseded)

The shared encounter wiring below remains in use, but the live PNGs now contain
the approved OpenAI sprites described above. Their older locally generated
versions were overwritten without making new archives. The generation history
below is retained as provenance, not as a description of the current art.

- Assigned to the shared `game_data/battle/encounters/meadow.tres` template.
  All seven lessons of the first zone («Живой лес») inherit this roster,
  including ordinary packs before the Forest boss. Standalone battle-scene
  launches use the same new sprites; no first-lesson-only override is needed.
- The Forest boss's final pack still uses its three authored part textures and
  original boss rig, repeated across the six slots. Expanding the ordinary
  roster does not create untextured boss parts. Other zones are unchanged.
- Resources are `game_data/combatant/forest_{goblin,mushroom_round,stump,acorn,sprout_round,troll}.tres`;
  corresponding transparent 512 × 512 PNGs are in `assets/battle/enemies/`.
- All six use `components/rigs/forest_monster_rig.tscn`, the existing
  `IllustratedRig` script, a 0.5 artwork scale, and the existing fighter animation
  system. Sprites share a 24 px bottom margin so their feet align to the ground.
- The scene's 0.68 fighter scale is unchanged. Source art and presentation fit the
  existing two-row grid; combat HP, damage, rewards and pack counts are unchanged.
- Roster order introduces the goblin, mushroom, stump, acorn, sprout, then troll
  as pack size grows. The ninth pack of each non-boss lesson contains one of
  each type; the boss lesson's ninth pack remains the Forest Guardian.
- Art direction: accepted round left-facing 3/4 goblin, flat colors, angry simple
  faces, slightly longer mitten arms and rounded legs, no separate head/torso.
- All six generated locally with `flux_3_klein_q8p.ckpt`, 768 × 768 source,
  16 steps, CFG 1, shift 16, strength 1, no cloud or downloads.
- The goblin used v3 as its reference; the other five used the revised goblin.
  Prompts are authored as `forest_pack_style.prompt.txt` plus the individual
  descriptions in `forest_pack_variants.json`.
- The sprout's unwanted yellow body/leaf shading was flattened into solid green
  fills during image cleanup; no extra AI generation was used.

| Character | Seed | CLI wall time |
| --- | --- | --- |
| Лесной гоблин | 20261121 | 134.033 s |
| Гриб-злюка | 20261122 | 136.315 s |
| Пень-леший | 20261123 | 136.372 s |
| Жёлудь-ворчун | 20261124 | 134.014 s |
| Лесной росток | 20261125 | 134.367 s |
| Лесной тролль | 20261126 | 138.747 s |

Total completed inference/CLI wall time: 813.848 s (13 min 34 s), excluding
editing, inspection and preview preparation. Six requested generations, no rerolls.

Ignored previews: `releases/art-previews/forest-pack-20261116/monsters.png` and
`formation.png`. The latter is a Swift/CoreGraphics montage at the authored
fighter positions and artwork scale, not a game screenshot. Fonts were inspected
separately; see `FONTS.ru.md`. The subsequently approved font pairing is now
applied: Inter Medium/SemiBold for learning/UI and Caveat Bold for headings.
