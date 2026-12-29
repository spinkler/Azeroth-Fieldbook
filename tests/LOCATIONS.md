# Creature Locations

The Locations tab is separate from the Locations index filter. It defaults to
cyan observations. The sword beside the expand arrow switches to credited
kill positions in violet. Both layers collect data regardless of which one
is visible. Only observations require the 40-yard proximity and 42-yard map
checks below. Clicking a creature still adds its entry when those checks fail.

## Data and algorithm

- WoW's ordinary nameplate add and remove events supply a temporary list of
  unit tokens. Check up to four every 0.2 seconds and retry each after at least
  one second. By default, require a personal encounter before mapping a
  creature. When **New discoveries allowed via nameplates** is enabled, a
  nameplate passing all location checks can create a page or mark a shared
  entry as personal. Soft targets always require a personal encounter.
  Background checks skip deleted
  pages and never scan for spells or supply kill evidence. Clear the list on
  world exit. Do not change the player's nameplate preferences.
- Check the live `softenemy` and `softinteract` units on their change events
  and once per second even with zero plates. Ignore event payload GUIDs.
  Apply the same location and discovery rules to these units, excluding
  game objects, restricted identities and non-attackable NPCs. Leave the
  player's targeting settings untouched.
- Targeting and hovering record identity and readable facts independently of
  location qualification. A living, identified creature must have a readable
  `UnitAffectingCombat(unit) == false`, positive proximity and all 25 map samples
  agreeing. The player's combat state is irrelevant. Combat, unreadable state
  and changes during sampling never add a zone, a locked snapshot or a point.
- Each full GUID can qualify once in the journal's existing 2,048-sighting
  cache, shared across target, mouseover, soft targets, nameplates and maps. The first accepted location
  counts even at an existing coordinate. The addon retries failed range and
  border checks and unreadable combat states. A different GUID for the same
  creature ID can contribute another observation. Counting
  ordinary sightings is independent of location qualification and locking.
  The cache is transient. Reload, reset, restore, deletion or eviction can make
  an individual eligible again. No new GUIDs enter saved location data.
- A positive NPC combat check marks that GUID for the lifetime of its cached
  sighting. The normal scan, live health events and combat that starts during
  map sampling all count. An evade, reset of kill evidence, change of target
  or zone transition cannot clear this flag. A legitimate point saved earlier
  is preserved, and no shared per-entry capture interval is consumed on return.
- Only a newly stored zone emits **New Location Observed**. Existing zones stay
  silent across reloads. The notice respects creature-announcement preferences
  and is retained in the Event log. Simultaneous entry discovery includes the
  zone in its entry message. Further captures stay silent and award no Knowledge.
- Capture has a separate one-second limit per creature, including event-triggered
  observations. Once accepted, movement of about 10 yards (using map yard scale)
  or a map change is required for another individual. Rejected positions
  retry after the interval so moving inland or approaching the target can recover.
  Ordinary entry discovery and combat observations keep their existing cadence.
- A readable effective level and a qualifying location from the same observation
  add a flag to the personal entry's `levelsByZone[zone][level]`. Locked entries
  can gain local observations while retaining their locked global range. A
  missing level can trigger a fresh range and border check at a stationary
  point, including a skull that becomes readable. A mapped GUID is restricted
  to its original zone and never adds a second pin. Level flags earn no points.
- The character's first load checks individual discovery events for a matching
  creature, saved location and positive level in the same event. The
  `zoneLevelHistoryApplied` flag prevents replay after deletion or a scope switch.
  Account imports union the flags. Both backup formats preserve them.
- Stationary accepted captures of known levels do no repeated range checks,
  border lookups or writes. Existing coordinates receive no timestamp-only refresh. New eligible
  captures check the current position; no moved-position safe result is reused.
  Eviction sorts occur only when a newly inserted point exceeds the storage cap.
- For a recently watched living creature, remember the player map ID. The first
  kill notification, death event or watched death starts the existing ten-second
  pending window. Hold its position with the victim's full GUID. Prefer the
  matching target or mouseover's readable position on that map. Otherwise keep
  the player's position at the event as approximate. A matching corpse can
  improve an approximation with precise coordinates. Walking to the corpse
  cannot move the original player marker.
- Save the violet point only when the kill counter increments. A denied tag,
  old corpse, duplicate, expired event or living reset cannot add a point.
  Missing positions and map changes never block credit. Kills do not change
  observed zones, subzones, zone levels, discovery notices or locked basics.
  Locked and unlocked entries retain both layers across reloads.
- Old zone names resolve through the client's map hierarchy when the name is
  unique. Ambiguous names/floors wait for supported map evidence instead of
  choosing an arbitrary map. This resolves artwork only, never past coordinates.
- The `Sample` helper supports exact and approximate kill coordinates.
  Observations use only player map coordinates. No restricted coordinate
  is compared, formatted or saved.
- `killLocations[mapID]` holds a name, optional map dimensions in yards, and up to
  256 recent distinct points keyed by `1 + x*10001 + y`. Exact samples upgrade
  approximate ones at the same coordinate. Cap at 64 maps per creature. Retained
  samples follow the active tracking scope and literal backup/restore validation;
  merging characters unions coordinates without downgrading precise samples.
- `observationLocations` has the same bounded format and independent limits.
  Its points represent the player's position at a qualified observation, not an estimated
  creature position, so they do not use the kill fallback's approximate flag.
  Reload, merge, backup, restore and deletion handle both optional fields; neither
  coordinate layer is sent through sharing. Old backups still restore unchanged.
- `locationTrackingMode` defaults to observations. The character's choice
  persists across tabs, creatures and reloads, even when a page has no locations.
  Switching layers retains the selected creature and map and reuses the
  map, fill, border and marker pools. Cyan and violet each have a bright border;
  terrain brightness never dims either layer. The zone buttons include maps
  from both layers, without mistaking same-named map IDs for the same map.
- Deterministic Delaunay triangulation in world-yard dimensions, then retain only
  triangles whose **three** edges are at most 180 yards. Render these with a
  translucent violet or cyan texture whose fourth vertex is collapsed. Points belonging
  to no retained triangle remain dots. Collinear samples and maps with no world
  dimensions remain dots. These estimate kill areas or observer positions, not spawn boundaries, and
  does not infer terrain passability, walls or floors absent a separate map ID.
- Approximate kill positions can be offset by attack range or pet
  distance. Several observations while standing still produce one point, not a region.
- Coordinates remain personal and are excluded from sharing. Existing backups
  without this optional field continue to work; new imports validate dimensions,
  coordinate ranges, coordinate keys and per-map/per-creature limits.

## API sources

Checked against Blizzard UI source for Forever 1.60.1 build 69977, mirrored at
commit `c6e89983189e4f626f549204a23c2d2bea93080a`:

- [Map API and restrictions](https://github.com/Gethe/wow-ui-source/blob/c6e89983189e4f626f549204a23c2d2bea93080a/Interface/AddOns/Blizzard_APIDocumentationGenerated/MapDocumentation.lua)
- [UnitPosition signature](https://github.com/Gethe/wow-ui-source/blob/c6e89983189e4f626f549204a23c2d2bea93080a/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua)
- [Base map tile layout](https://github.com/Gethe/wow-ui-source/blob/c6e89983189e4f626f549204a23c2d2bea93080a/Interface/AddOns/Blizzard_MapCanvas/Blizzard_MapCanvasDetailLayer.lua)
- [Explored map overlays](https://github.com/Gethe/wow-ui-source/blob/c6e89983189e4f626f549204a23c2d2bea93080a/Interface/AddOns/Blizzard_SharedMapDataProviders/MapExplorationDataProvider.lua)
- [Texture vertex API](https://github.com/Gethe/wow-ui-source/blob/c6e89983189e4f626f549204a23c2d2bea93080a/Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleTextureBaseAPIDocumentation.lua) and [corner indices](https://github.com/Gethe/wow-ui-source/blob/c6e89983189e4f626f549204a23c2d2bea93080a/Interface/AddOns/Blizzard_FrameXMLBase/Constants.lua)

GetBestMapForUnit and GetPlayerMapPosition document support for the player/party,
not arbitrary NPCs. UnitPosition's presence is not proof that Forever exposes a
particular enemy's coordinates. Live exact-coordinate availability is unverified.

## Live acceptance checklist — pending

### Automatic nearby observations — fixed live-test rule

- Enabled automatically after reload. Target, mouseover, soft target and nameplate observations need a living
  creature with a stable public GUID, a readable out-of-combat state and a positive
  check at 40 yards or less. Its recent sighting must have neither a previously
  accepted observation nor a positive combat check.
  `/fieldbook debug locations off` pauses only these observations until reload.
  Use `on` to resume. Kill locations continue independently.
  No saved preference, survey, startup dialog or debug session is required.
- `C_Item.IsItemInRange(4945, unit)` (Faintly Glowing Skull, 40 yards) is the primary
  probe. Item 18904 (35 yards) and interaction 4 (approximately 28 yards) are
  shorter positive fallbacks. Both items' data are requested once. False, nil,
  secret and failed checks never prove proximity. No spell-range checks are used.
  The [LibRangeCheck Era/Forever item list](https://github.com/WeakAuras/LibRangeCheck-3.0/blob/main/LibRangeCheck-3.0/LibRangeCheck-3.0.lua)
  lists item 4945 at 40 yards and item 18904 at 35 yards. The new 40-yard probe's
  actual availability and behaviour in the live client are not yet confirmed.
- The guard always uses a 42-yard **radius**. Twenty-five samples comprise the
  centre and eight compass/diagonal directions at radii 14, 28 and 42 yards.
  Diagonal axes are scaled by sqrt(0.5); no sample lies outside the circle.
  Normally all samples must resolve to one outdoor zone ID. When that ID differs from
  the player's enclosing zone, the live zone name must also confirm the enclosing
  zone. At Loch Modan 30.39, 12.20, all 25 lookups returned Wetlands while
  the player map was Loch Modan and all three range checks passed. The regression
  test replays this overlap and checks the locked entry and saved observer point.
  Mixed zones, partial results, API failures, secrets, malformed hierarchies
  and off-map points reject the observation. There are no gap retries,
  interpolated classifications or adaptive guard sizes.
- On Zephras Isle at 58.28, 26.77, the player map and live zone agreed but
  all 25 successful position calls returned nil. Only accept this case for
  a zone lookup on player map 2521 with the matching live name. Keep the raw
  sample counts in the report. Confirm the fallback in game with a living
  non-critter in range before combat, then check its cyan point and Atlas level.
  The out-of-range target from the original report must still be skipped.
- Coordinates use the queried map's world dimensions. The default query map is
  the enclosing zone; `zone`/`continent` commands can select the query map until
  reload. Micro maps normalize to enclosing zones; dungeon maps are unsupported.
  Results are cached for half a second only while stationary at identical map
  coordinates with the same query map. Movement rechecks all 25 samples.
- Passing observations add zone names (also to locked location snapshots) and
  cyan observer points through existing storage/backup paths. They do not add
  subzones or kill credit. Credited kills add only violet positions.
- Probe revision 11's read-only report lists active nameplates and both
  soft targets, the readable NPC names and IDs, the latest passive decisions
  and their age, and the source of the last point saved. Check with plates
  off and on, then walk into range, hover the same creature and repeat the
  command. A recycled token must never inherit another creature's result.
  Opening the report must never trigger passive recording or a range check
  for each plate. Removing a plate or leaving the world clears its result.
  The report distinguishes current combat,
  a previous combat sighting and an already mapped individual. It also shows
  the live zone name, range evidence, all sampled coordinates, causes of
  rejection and actual point additions/refreshes. Counters
  are transient and never enter SavedVariables. The report works without a target
  and performs no bypass, world-coordinate or wider compass comparisons.
- Finite samples can miss narrow regions, and UI-map navigation data can differ
  from terrain zone labels. The rule's live accuracy has not been measured.

For live testing, simply reload and use the Bestiary normally. Passing nearby
observations should add cyan points, while distant targets or mixed/unavailable
map samples should not. Existing entries also gain points. Clicked entries must
still appear without a location when rejected; the first passing zone adds a
New Location Observed notice. A credited kill can add a violet marker even
when observation checks fail.

`test_location_kiting.py` uses the real target scan at 0.2-second intervals
over 600 yards, with straight, curved and cross-zone routes. The creature drops
combat at the far end and remains in range for the full return and another scan
at home. A target first seen in combat must produce zero points and zones.
A target observed before the pursuit must retain just its original point, time
and zone. The test uses the map renderer's geometry to check for shading.

`test_location_prototype.py` covers automatic target, mouseover and nameplate writes,
soft targets without nameplates or a selected unit,
walking into range, reused tokens, failed checks without page creation,
positive 40-yard and shorter checks, fixed-radius diagonal/intermediate coverage,
missing/secret/error rejection without retries, stationary cache and movement,
map hierarchies/scales, identity changes, locked snapshots, optional pause/report
commands, storage limits, first-qualified notices, movement/time work limits
and independent kill and observation recording. Mocks cannot establish the
client's actual range or terrain-boundary accuracy.

### Existing locations acceptance

Live evidence supplied on 2026-10-06 at the western Duskwood/Westfall edge:
the first snapshot resolved the player's centre to Westfall but the +25-yard
eastward column to Duskwood, while both range checks passed. Further inland,
the centre and +/-25-yard samples resolved to Duskwood; only the -50-yard
westward column resolved to Westfall, with the 35-yard item check still passing.
Further inland again, every map sample resolved to Duskwood, while both range
checks failed for the selected creature. These show usable, position-dependent
classifications and independent range rejection. They do not establish the
distance between the UI-map dividing line and the actual terrain zone border,
or a full live recording pass. The first centre discrepancy remains relevant.
Later snapshots around Duskwood 13.43, 40.15 showed the same five N-50 samples
unavailable on both zone and continent lookups. The other 20 resolved to Duskwood.
This suggests shared lookup coverage rather than a query-map-specific issue.
Revision 2 confirmed literal nil returns for those five points. Its selected-zone
bypass returned nil for all 25 points, and automatic world-to-map conversion
returned only Eastern Kingdoms for all 25. The supplied map places the player
inland at Raven Hill, suggesting a false exclusion rather than a terrain border.
The continent-map bypass remains unverified in the live client.

Revision 4 live evidence shows actual inland writes at Duskwood 30.52, 37.55
and a readable Elwynn classification across the N-40 row at 37.73, 24.54.
A later report at 57.63, 13.40 passes all 25 samples on both query maps despite
the supplied screenshot showing the player beside the river with Elwynn nearby.
The calculated N-40 point is 57.63, 11.18; neither the actual zone-change distance
nor the UI lookup's transition distance at this position has been established.
This raises a possible false-pass concern independent of nil-gap handling.
Revision 5's unconditional bypass comparisons and wider probes investigate it;
agreement between query maps is not independent proof of terrain accuracy.

`nil` here means no result from a UI-map lookup, not a confirmed zone boundary.
Blizzard's [map navigation code](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_MapCanvas/Blizzard_MapCanvas.lua)
uses this API to choose the map to open on a click and handles a missing result.
Its [generated API declaration](https://github.com/Gethe/wow-ui-source/blob/c6e89983189e4f626f549204a23c2d2bea93080a/Interface/AddOns/Blizzard_APIDocumentationGenerated/MapDocumentation.lua)
explicitly permits no return; it provides no diagnostic explanation from the
native lookup. The five north samples are inside normalized map bounds. Their
shared failure across query maps suggests a navigation-data gap or region edge,
but the precise underlying data defect is not established.

Revision 6 replaces the adaptive/gap-filling prototype with the operator's
simpler <=40-yard proximity AND all-42-yard-samples agreement rule. Recording is
now automatic after reload. The earlier live reports document limitations of the
lookup data; they do not validate the new rule. The new rule rejects missing
samples directly and performs no interpolation or diagnostic comparisons.

1. After `/reload`, open an old creature's Locations tab. Compare the
   map orientation, labels, explored terrain and aspect with Shift+M. Old kill
   totals must not create markers. Existing index filtering must still work.
   From Locations, select a creature without any recorded zones. Verify that
   Recorded Abilities opens and selecting a creature with a known zone restores
   Locations. Repeat from Damage and confirm Damage stays open. Under Options
   → Journals → Bestiary tabs, turn off the default and verify the empty map
   stays open. Check that the same option in WoW's AddOns settings stays in sync.
2. Click a distant creature or stand near mixed/unavailable map samples. Its
   entry must appear without a location. Move to a passing range/map position
   while keeping the living target: a cyan point and zone should appear with
   New Location Observed (when creature announcements are enabled). Repeated
   observations in that zone must not repeat the notice.
3. Observe different individuals of the same creature at two nearby positions.
   A third individual observed off the line can produce a cyan triangle. Confirm no
   rectangular fill or stretching, including larger groups and their boundaries.
4. Observe another group of the same creature far away in the zone. It must remain separate
   without a broad shaded bridge. Collinear positions may remain dots.
5. Observe a different individual of the same creature in another zone with passing checks. Verify the new
   zone notice, zone buttons, map art and cyan markers. Kill it with credit
   while viewing observations. Switch to the sword and check the violet
   marker and its tooltip. If the client hides the creature's position,
   check for an approximate marker at your position when the creature died.
   Repeat with a pet kill and with failed range and border checks. Check that
   an uncredited corpse and duplicate notifications add no points or kills.
6. Adjust Map brightness from 20% to 100%: base tiles and explored terrain should
   change together, while dots, violet fill and the soft boundary glow stay bright.
   Internal triangle seams must not glow. Close/reopen and reload to check the
   saved slider value. Change UI brightness and confirm the map backing stays
   greyscale and 66% darker than the rest of the UI, independently of the map.
   At different UI and text sizes, switch zones directly, scroll a long list
   and check the active highlight. The first zone should align with the top of
   the map. The status and legend belong below the list. Check that your round
   portrait marks the current zone independently of the gold selection. A gold
   star should appear if the portrait is unavailable. The map should still show
   your directional arrow. Cross a border and confirm the portrait moves
   without changing the viewed map. The coordinates should disappear silently
   until the map shows your position again.
   Zoom with the mouse wheel over terrain and a marker. Verify the pointer
   stays on the same location and the player arrow keeps its size. Drag from
   both surfaces with the left button. Check all four edges for clipping.
   Releasing a drag must not navigate. Click a highlighted region while zoomed
   and check that the new zone opens at full extent. Repeat while expanded.
   Open a creature from the Atlas level graph and verify the selected zone.
   Use the up arrow inside the top-right corner of the map to expand it.
   Its top edge should align with the top of the model and loot row. The
   creature portrait, name, kills, summary and header buttons should stay
   visible. Check a creature with a long summary and verify that the map moves
   down to fit all lines. The creature name should appear only in the header.
   Check that the map eases between sizes, with markers following the terrain
   as the zone list fades and moves. Click again during the animation to reverse
   it. Open another tab or close the book mid-transition and check that the
   compact map returns at normal scale and opacity. Open Rumours or Pickpocket
   Loot from the expanded header and verify the requested panel is visible.
   Check marker alignment, tracking mode and player position. The arrow should now
   point down. The zones should form one vertical list below the map with the
   legend to its right. The selected zone should stay visible after resizing.
   Check that the down arrow has a yellow bevel only while expanded. The map's
   thin bronze border should match the creature preview at both sizes.
   Select another personally encountered creature with a known zone. Its
   portrait should update before you minimise. Verify the loaded model, loot,
   map and tabs return. Reopen the book after closing it with the map expanded
   and confirm Locations opens in the compact view. Brightness should stay at
   the left of the footer, with Combat Log on the right. The sword should stay
   beside the resize arrow at both sizes. Switching tabs hides both map buttons.
7. `/reload`, switch account/character tracking, and backup/export/import/restore.
   Verify locations persist in the chosen scope and through backups. Restore an
   old backup with no locations and open Locations manually. Check that the
   heading and guide are centred together across the full panel and explain
   targeting, range, combat and zone borders. The book artwork should run
   uninterrupted behind the text. Check for any seam at the former map edge.
   The map controls, zone list, status and legend should all be hidden.
   Record a location and check that the guidance disappears and the controls
   return. If terrain is unavailable for a known zone, check that its message
   leaves the artwork visible and you can still select another zone.
8. Check that the sword floats over the terrain without a background or border.
   It starts grey with observations in cyan. Click it to see violet kill
   positions and a soft oval gold glow along the blade from top left to bottom right. Switch tabs
   and creatures and check that the kill layer stays visible. Hover for the current
   mode and click again to return to cyan observations.
   Target, hover and use the mouseover-open binding: only qualified living
   observations may add cyan points/zones. Credited kills should add violet
   markers without changing the existing cyan points or zone levels.
   Follow one creature while it moves, retarget it and hover over it. Verify it
   adds no trail, even across a border. A first encounter during combat should
   still add the entry and allow kill credit without adding a cyan point.
   On another individual, keep targeting it as it drops combat and returns
   home. No point or zone should appear.
   Confirm a different peaceful individual with the same creature ID can still
   add a point and that an earlier observation survives the fight unchanged.
   Switch layers, zones and creatures and verify the layer selection.

`test_locations.py` and `test_observation_tracking.py` cover the real addon event
paths, storage, secrecy, independent recording, deduplication, scopes,
backups, distance filtering, triangulation area, layer palettes/tooltips and mocked
window controls. Mock widgets cannot validate native map textures, alpha blending,
vertex winding, font fit, or Forever's live coordinate availability.
