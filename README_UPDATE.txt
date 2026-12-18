FALL OF CONSTANTINOPLE 2.0 - UPDATE (2026-12-18)
Requires: Fall_of_Constantinople_2.0 m2ex (already installed)

IMPORTANT: start a NEW CAMPAIGN after installing this update.
Map, regions, buildings and start positions changed - old save games
will not work correctly with this version.

INSTALLATION:
1. Extract the whole archive into your existing
   mods\Fall_of_Constantinople_2.0 m2ex folder (overwrite when asked).
2. Run _cleanup_update.bat once - it deletes 25 obsolete files
   left over from 2.0 and earlier updates (see DELETE_THESE.txt).
3. Delete _cleanup_update.bat, DELETE_THESE.txt and this readme.

WHAT'S NEW (summary):
- New siege engines: tsd_crapaud, tsd_culverin, tsd_falconet,
  tsd_grand_basilisk, tsd_grand_mortar, tsd_houfnice, tsd_serpentine,
  tsd_spingarde, tsd_veuglaire (models, animations, unit cards)
- Old mortar/serpentine/ribault engines restored to vanilla behaviour
  (via the cleanup step)
- Campaign map, buildings, units, traits, guilds, AI and text updates
- (08-09.12) Campaign map rivers redrawn; region, settlement, garrison
  and diplomacy rework across the map; new faction script modules
  (Bejaia, Calabria expedition, Cyprus, Epirus, Poland-Lithuania,
  Ragusa, Turcoman hegemony and more); AI, building, trait, ancillary
  and advice text updates
- (10-11.12) Guild missions moved into the script framework (new missions
  module); Swiss pensions export muster; sugar estates retired into the
  EDB sugar_works chain; province ownership log; Landshut faction symbol;
  slavic interface page updates; settlement mechanics, farm and trade
  rebalance; trace logging disabled in the cfg; preferences/advice no
  longer overwritten by this update
- (11-12.12) Naval rework: ports are trade-only, medium shipyards at
  key centers, 9 new arsenals; mercenary system rework (mercenary camps,
  full companies hired through band logos on the camp card, winter
  reroll, piecemeal mercs restored region-locked, merged Italian pools,
  Orban cannon for the AI); millet system; government Reform/Subjugate/Reassert actions,
  fief reform and hired officials; rural estates consolidated into four
  archetypes; Cyprus commandery passes (Corycos granted automatically,
  marines swap, Lusignans capital-only); recruitment and agent cards
  for all factions; new faction-select fullscreen map plus hotseat
  support and retreat fix (eopData); victory conditions rework (nomads
  now need 80/40 regions); new sheep resource; many new script modules
- (13.12) Faction-select fullscreen map rework: faction flag overlays
  for all factions, dimmed region renders for the whole map, new and
  updated faction and region art (Sava, Savoy, Siena, Switzerland,
  Tyrol, Wurttemberg; Berat, Durazzo, Kruje, Prizren, Skadar); region
  and feature map edits with map.rwm regenerated; start position and
  diplomacy tweaks (Frankopans as Hungarian clients, Moldova as Polish
  clients, Zeta rework, Korcula/Hvar and Lezha fort moves); victory
  conditions pass; roster, building, trait, ancillary, mercenary and
  character data updates; interface panels refreshed, now with their HD
  texture set included (data/ui_hd, previously missing from the update
  package); script updates
  (government reform, historical heroes, mercenary camps and bands,
  regime choice, settlement names); previously missing text exports
  now included (ancillaries, historic events)
- (14-18.12) Campaign map extended east: new regions, settlements and
  start positions beyond the old map edge; all map TGAs and map.rwm
  regenerated - the update now also ships the map roughness, fog,
  trade routes, terrain, descr_events and radar map files that were
  missing from earlier update packages; 8 new factions with full
  symbol sets (menu buttons, faction symbols, loading screens):
  Alaiye, Gilan, Horde, Mushasha, Safavid, Samtskhe, Shirvanshah,
  Tatars; new script modules (ai_bridge with its lua IO sidecar,
  capture_turmoil, colony_fate, strategist, wall_upkeep); fs_map.lua
  updated (dossier work merged with the campaign-load fix); roster,
  trait, building (EDB), unit (EDU), standards, settlement
  mechanics, AI database, banner (symbols17) and text updates; the
  obsolete desert_regions.tga is removed from the mod - the cleanup
  step deletes it so the vanilla file applies
- Fixed: the mod's Lazarus font files and HD interface font config are
  now included (previously missing from the update package)
