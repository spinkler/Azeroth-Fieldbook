# Gathering world-map visibility

## Minimap rings

The shared renderer in `NodeMapPins.lua` sets each ring to the minimap's own
frame level on the background layer. A lower frame level could put the entire
marker behind the terrain. The [Forever minimap widget API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/MinimapFrameAPIDocumentation.lua)
does not provide a separate tracking blip frame. The centre of each ring stays
transparent regardless of how the client composites its markers.

`Artwork/MinimapRings.png` has two 64-pixel cells displayed at 16 UI units.
The first is solid around the rim and the second is dashed for GatherMate2.
Both have a dark edge for pale ground. Rings pass clicks through and respond
to hover only while Shift is held.

In Forever, compare live herb and ore markers on snowy and dark terrain with
Fieldbook rings toggled on and off. Check rotation, zoom, cursor tooltips and
the opacity slider at 0%, 65% and 100%. Confirm that the native marker remains
visible with a ring directly on it. Repeat with an imported position and a
Treasure Journal find. The Lua tests check frame settings and interaction.
Only the game can verify the final native draw order.

## Resource icon transparency

The world map draws one RGBA texture with normal blending and a white tint.
The separate runtime mask left only a border in the Forever client, and
additive blending washed out the icons on light terrain. Keep the transparency
in `Artwork/GatheringIcons.png`. The 512×512 sheet has eight 64px cells per row.
`iconSlots` in `GatheringLocationsWindow.lua` indexes them from zero by the
client's texture file ID. Each pin samples the central 56px, with a transparent
four-pixel gutter on all sides.

Slots 0–40 cover 43 items in Forever 1.60.1.71619. Slots 41–42 cover the
profession icons. Each cell retains the original RGB values and uses the lower
of the source alpha and the corresponding opacity in the development sheet
`Artwork/Sources/GatheringIconMasks.png`. Unknown file IDs and explicit texture
load failures fall back to the native icon, which can have a square background.
The drawer rows continue to use native icons.

For live verification, compare the colours of Copper Ore, Iron Ore and
Silverleaf against the drawer on light and dark terrain. Check overlapping
pins and several zoom levels. Change the drawer selection, then return to
dots and verify the dots have their full border and colour.

## Original investigation (0.12.10)

### Confirmed rendering-order defect

The user repeatedly observed a working gathering tooltip with no visible dot.
The old renderer placed frames above the canvas, then changed to
`PIN_FRAME_LEVEL_DEFAULT` in 0.12.7. Neither clears the world map's explored
terrain and fog artwork. Changing the marker image, masking or size cannot fix
that ordering.

The installed `WowB.exe` reports **1.60.1.70009**. Its matching Blizzard UI source
is mirrored at commit `bd2470aed543f72697a044e989285b6c83e63f73`:

- [WorldMapMixin layer registration](https://github.com/Gethe/wow-ui-source/blob/bd2470aed543f72697a044e989285b6c83e63f73/Interface/AddOns/Blizzard_WorldMap/Blizzard_WorldMap.lua)
  adds exploration and fog above DEFAULT, and AREA_POI above both.
- [Pin frame-level manager](https://github.com/Gethe/wow-ui-source/blob/bd2470aed543f72697a044e989285b6c83e63f73/Interface/AddOns/Blizzard_MapCanvas/MapCanvas_PinFrameLevelsManager.lua)
  starts DEFAULT at 2000 and allocates subsequent ranges above it.
- [Exploration provider](https://github.com/Gethe/wow-ui-source/blob/bd2470aed543f72697a044e989285b6c83e63f73/Interface/AddOns/Blizzard_SharedMapDataProviders/MapExplorationDataProvider.lua)
  draws explored map tiles on `PIN_FRAME_LEVEL_MAP_EXPLORATION`.
- [Fog provider](https://github.com/Gethe/wow-ui-source/blob/bd2470aed543f72697a044e989285b6c83e63f73/Interface/AddOns/Blizzard_SharedMapDataProviders/FogOfWarDataProvider.lua)
  uses `PIN_FRAME_LEVEL_FOG_OF_WAR`.

Executing the native level manager with the native world-map registrations gives:

| Layer | Initial frame level |
| --- | ---: |
| DEFAULT (old gathering marker) | 2000 |
| MAP_EXPLORATION | 2002 |
| FOG_OF_WAR | 2006 |
| AREA_POI (corrected gathering marker) | 2023 |

These are verification values, not constants to put in the renderer. The addon
queries the current AREA_POI level on refresh so later layer insertions are
respected. The ordinary icon layer keeps the dots above map imagery, without
raising them to a separate window strata or bypassing map clipping.

The earlier tests checked texture colour, scale, coordinates and a generic pin
level. They did not model the higher exploration/fog frames and therefore could
not detect occlusion. The new regression builds those levels, exercises the
working tooltip, then checks that the dots draw above both overlays. It fails
against 0.12.9 and passes after the layer change. The native 69977 and 70009
managers/registrations were also checked directly from the external research
cache; the permanent suite does not require network access or that cache.

## Remaining live verification

The widget host does not render WoW. After `/reload`, check an explored zone with
recorded herb and mineral points, including the reported Copper Vein at 31.6,
55.6 and Peacebloom at 28.5, 14.4. Confirm visible green/gold dots and tooltips,
then pan, zoom, close/reopen the map and toggle world-map nodes off/on. This
change does not alter the minimap or Compendium's own location map.
