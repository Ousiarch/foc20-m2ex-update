# Resource Fix Plan — Tsardoms 2.0

**Companion to:** `TRADE_RESOURCE_AUDIT.md`
**Live file:** `...\campaign\imperial_campaign\descr_strat.txt` (resources at lines 98–2416)
**Map data:** `world\maps\base\map_regions.tga` (641 × 450) + `descr_regions.txt` (728 regions)
**Prepared:** 5 December 2026
**Status:** proposals only — nothing in this plan has been applied except the two items noted under "Already done".

---

## 0. How to read this plan

- Coordinates are `descr_strat` `(x, y)`. The map pixel is `(x, 449 − y)` on `map_regions.tga`.
- **Every proposed pixel in this plan was tested against the TGA and `descr_regions.txt`; all 26 pass** (Appendix A). No proposal lands in water or in the wrong region.
- **Line numbers are from the audit snapshot.** They shift after any insert/delete. Apply edits **bottom-up** (highest line first), or locate the line by its unique `resource` text and coordinates.
- Priority:
  - **P0** — data integrity: dropped nodes, water pixels, exact duplicates.
  - **P1** — historical/position corrections.
  - **P2** — missing content (new placements).
  - **P3** — cosmetic, asset and balance tweaks.

### Already done (not counted below)

| Item | Change |
|---|---|
| `dyes` definition | Restored to `descr_sm_resources.txt` (trade 8, `resource_dye.CAS`, `resource_dyes.tga`). The Montpellier node now resolves; the `resource_db.cpp(198)` link error is gone. |
| Faction persona typo | Six `wyvadlsaw` → `wyvadslaw` in `descr_strat.txt` (lines 2419, 4679, 11749, 11927, 12209, 12329). |

---

## 1. Summary

| Priority | Action | Count | Net effect |
|---|---|---:|---|
| P0 | Move (water/copy-paste) | 3 | Fixes 3 broken nodes |
| P0 | Delete (duplicates) | 10 | −10 nodes |
| P1 | Move (historical/position) | 9 | Fixes 9 misplaced nodes |
| P2 | Add (missing content) | 14 | +14 nodes |
| P3 | Stale header relabels | 35 | Comments only |
| P3 | Missing icons | 21 | Cosmetic |

**Node count:** 971 − 10 + 14 = **975** trade nodes (plus 118 monastery nodes unchanged).

**Coverage:** the 14 additions put nodes into **7 previously empty regions** — the six zero-node regional capitals (Constantinople, Smederovo, Pozsony, Milan, Mantova, Stuttgart) and Ancona.

**Headline historical wins:**
- A real **sugar chain** (Cyprus, Crete, Egypt) instead of zero nodes.
- **Tin** moves from Sardinia/Kutná Hora to the Erzgebirge.
- **Safranbolu** saffron goes to Kastamonu, not Kayseri; **Würzburg** saffron comes home.
- **Fabriano** paper at Ancona; **Constantinople** silk.
- No more triple-stacked Novo Brdo silver or duplicate Genoa/Bonifacio stacks.

---

## 2. P0 — Data integrity

### 2.1 Water and invalid pixels

| ID | Line | Resource | From | To | Target region | Note |
|---|---:|---|---|---|---|---|
| P0-M1 | 574 | silk | 135,348 | **135,349** | Venezia | Water → land. Venezia is only 2 px, and 135,349 already holds glass (line 573); two resources on one pixel is legal but visually stacked. |
| P0-M2 | 898 | fish | 249,195 | **247,224** | Corfu | Water → nearest valid Corfu pixel (29 px). |
| P0-R9 | 904 | wine | 249,195 | — | — | **Delete.** Invalid water pixel and a duplicate of the valid La Canea wine at line 903 (299,149). |

### 2.2 Exact duplicate stacks

| ID | Line(s) | Resource | Pixel | Action |
|---|---:|---|---|---|
| P0-R1/R2 | 175, 176, 177 | silver | 254,298 | Keep **175**; delete **176, 177**. Triple-stacked Novo Brdo silver. |
| P0-R3 | 252, 609 | silk | 79,333 | Keep **252**; delete **609** (Genoa). |
| P0-R4 | 253, 610 | copper | 87,331 | Keep **253**; delete **610** (Genoa). |
| P0-R5 | 254, 611 | wine | 74,333 | Keep **254**; delete **611** (Genoa). |
| P0-R6 | 257, 891 | livestock | 81,274 | Keep **257**; delete **891** (Bonifacio). |
| P0-R7 | 258, 892 | wool | 76,278 | Keep **258**; delete **892** (Bonifacio). |
| P0-R8 | 949, 953 | grain | 425,227 | Keep **953** (Angora); delete **949** (stale "Kangri" header). |
| P0-M4 | 1163 | wool | 76,278 | **Move** to Kyiv 388,435 — it is a copy of Bonifacio's wool, 343 px from Kyiv. |

Optional polish (not counted): two different resources share one pixel at Marseille (2041 fish + 2042 olive oil, 23,306) and Bratzlav (410 wool + 411 furs, 384,424). One-pixel offsets would de-clutter the map, but both are legal.

---

## 3. P1 — Position corrections

| ID | Line | Resource | From | To | Region at target | Why |
|---|---:|---|---|---|---|---|
| P1-M3 | 987 | carpets | 444,193 | **362,186** | Milas | Header says Milas, pixel is Konya (76.5 px). Milas is the better-known carpet town; Konya keeps line 279. |
| P1-M5 | 1486 | natron | 421,238 | **599,224** | Van | Beypazarı trona was identified in the 20th century. Lake Van natron is period-correct. |
| P1-M6 | 1162 | glass | 399,446 | **78,334** | Genova | Kyiv has no glass industry; Altare (Liguria) does. |
| P1-M7 | 1920 | saffron | 477,207 | **432,261** | Kastamonu | Comment says "Safranbolu" but the pixel is Kayseri. Safranbolu is in Kastamonu. |
| P1-M8 | 2413 | saffron | 101,71 | **97,432** | Würzburg | Header says Würzburg, pixel is Nalout, Libya (361 px). Würzburg saffron is documented. |
| P1-M9 | 1623 | tin | 72,228 | **144,443** | Chemnitz | Sardinia has lead/zinc/silver, not tin. The Erzgebirge does. |
| P1-M10 | 2123 | tin | 71,235 | **160,441** | Chomutov | Same correction; second Erzgebirge node. |
| P1-M11 | 165 | salt | 172,332 | **176,322** | Zadar | Label says Zadar, pixel is Senj (2.2 px drift). Zadar's salt pans are historical. |
| P1-M12 | 425 | grain | 454,401 | **431,368** | Oleski | 40 px gross error. **Low confidence:** Oleshky is steppe, not a grain district; consider converting this node to livestock instead of moving it. |

### P1 follow-up: header-only fixes

These are **not** moves — the coordinate is already in the region named, but the `;Header` is stale. Fixing the comment has no engine effect but keeps future audits honest. Full list in Appendix B.

- 1158 (grain) is labelled `Kyiv_Region` but sits in `Krzemieniec_Region`; Kyiv already has grain at line 1159. **Relabel** to Krzemieniec rather than move.
- 897 (fish) is labelled `Corfu_Region` but sits in `Cephalonia_Region`; keep the node and relabel.

---

## 4. P2 — New placements

All coordinates verified against the map. "Tier" marks the recommended core set vs. optional density.

| ID | Resource | Coord | Region | Tier | Historical basis |
|---|---|---|---:|---|---|
| P2-A1 | sugar | 443,134 | Kolossi | core | Cyprus sugar (Kolossi). |
| P2-A2 | sugar | 315,143 | Candia | core | Crete sugar (Candia). |
| P2-A3 | sugar | 420,66 | Dumyat | core | Egyptian sugar (Dumyat). |
| P2-A4 | sugar | 438,138 | Paphos | optional | Cyprus sugar. |
| P2-A5 | sugar | 455,141 | Famagusta | optional | Cyprus sugar. |
| P2-A6 | sugar | 411,61 | El Mahallah | optional | Nile Delta sugar. |
| P2-A7 | paper | 144,314 | Ancona | core | Fabriano paper, exported through Ancona. |
| P2-A8 | silk | 371,262 | Constantinople | core | Byzantine/Constantinopolitan silk; fills a zero-node capital. |
| P2-A9 | wine | 207,418 | Pozsony | core | Bratislava/Pozsony wine; fills a zero-node capital. |
| P2-A10 | weapons | 80,363 | Milan | core | Milanese armour and arms; fills a zero-node capital. |
| P2-A11 | textiles | 105,344 | Mantova | core | Mantuan wool/silk; fills a zero-node capital. |
| P2-A12 | caviar | 259,335 | Smederovo | core | Danube sturgeon; fills a zero-node capital. Alternative: fish. |
| P2-A13 | wine | 87,434 | Stuttgart | core | Württemberg wine; fills a zero-node capital. |
| P2-A14 | mastic | 330,211 | Chios | optional | Second Chios mastic node (Genoese monopoly). |

**Resulting resource totals:** sugar 0→6, paper 6→7, silk 23 (one added, one duplicate removed), wine 93 (two removed, two added), caviar 7→8, weapons 10→11, textiles 31→32, mastic 1→2. Deletions reduce silver 27→25, copper 21→20, livestock 69→68, wool 35→34, grain 95→94, tin 3→2.

### Optional Levant sugar

There is no `Acre_Region`; the Levant sugar belt would need `Nablus_Region` or `Tiberias_Region`. That is a further +1 node if wanted. Not counted above.

---

## 5. P3 — Tweaks

### 5.1 Trade values (optional balance)

| Resource | Current | Suggested | Rationale |
|---|---:|---:|---|
| dyes | 8 | 10 | Woad/madder were high-value mordants; the restored base value is conservative. |
| mastic | 11 | 13 | Chios monopoly, tiny supply, high unit value. |
| sugar | 15 | 15 | Already top-tier; keep. |
| alum | 16 | 16 | Keep. |
| tin | 10 | 10 | Keep. |

### 5.2 Missing icons (21)

These icons do not exist in either the mod or the base game, so the trade scroll will show a blank/placeholder:

`alum, caviar, cheese, coral, cork, dates, hemp, honey (wax), horses, livestock, mastic, mercury, naphtha, natron, paper, pitch, potash, rice, saffron, saltpeter, shipbuilding`

Suggested stopgap mapping from the 39 base-game icons (copy to `data/ui/resources/` under the target name):

| Missing | Reuse | Missing | Reuse |
|---|---|---|---|
| alum | `resource_salt.tga` | mastic | `resource_incense.tga` |
| caviar | `resource_fish.tga` | mercury | `resource_lead.tga` |
| cheese | `resource_pigs.tga` | naphtha | `resource_coal.tga` |
| coral | `resource_incense.tga` | natron | `resource_salt.tga` |
| cork | `resource_timber.tga` | paper | `resource_textiles.tga` |
| dates | `resource_grain.tga` | pitch | `resource_timber.tga` |
| hemp | `resource_textiles.tga` | potash | `resource_coal.tga` |
| honey (wax) | `resource_amber.tga` | rice | `resource_grain.tga` |
| horses | `resource_camels.tga` | saffron | `resource_spices.tga` |
| livestock | `resource_pigs.tga` | saltpeter | `resource_sulfur.tga` |
| | | shipbuilding | `resource_timber.tga` |

This is cosmetic only; it does not affect spawning.

### 5.3 Gating the two post-1448 sources

| Line | Resource | Historical date | Options |
|---:|---|---|---|
| 2403 | alum (Tolfa/Viterbo) | 1461 | (a) leave as alt-history; (b) show only after a 1461 event; (c) model Tolfa through the survey/investment chain in `mechanics/resource-gating.md` §4 and remove the start-state node. |
| 1980 | mercury (Idrija/Laibach) | 1490 | Same choice; the node is visible 42 years early. |

Both are inside the 1448–1530 window, so this is a start-date fidelity choice, not a historical error.

### 5.4 Sugar plumbing

`sugar` is defined in `descr_sm_resources.txt` but absent from `descr_regions.txt` and from the EDB. Adding map nodes makes it tradable, but if the "sugar extraction overlay" in the design notes is meant to work, check that the relevant building/resource references exist. The audit did not find them.

### 5.5 Dye diversification (optional)

Montpellier alone is thin for a 15th-century cloth economy. Candidate additions, if regions exist on the map: woad in Languedoc/Thuringia, madder in Anatolia/the Low Countries, kermes in Anatolia/Armenia, Polish cochineal in Red Ruthenia. Verify each pixel before adding.

### 5.6 Cleanup

- Six monastery/mausoleum types are defined but never placed (`melkite_monastery`, `assyrian_monastery`, `armenian_monastery`, `coptic_monastery`, `mamluk_mausoleum`, `caravanserai`). Keep for future content or prune; they are harmless today.
- `generic` is correctly unplaced (0 lines). Keep the "DO NOT ADD" comment.
- All `item` CAS paths resolve except `resource_dogs.CAS` (used only by `generic`, which is unplaced).

---

## 6. Recommended apply order

1. **Batch 1 — P0.** Delete the 10 duplicates/invalid nodes, then apply the 3 P0 moves. Re-parse and confirm 1,079 statements (1,089 − 10).
2. **Batch 2 — P1.** Apply the 9 historical moves bottom-up. Re-parse; confirm 1,079 statements and that each moved line's pixel region equals its header.
3. **Batch 3 — P2.** Insert the 14 additions (start with the core tier: A1–A3, A7–A13). Re-parse; confirm 1,093 statements / 975 trade nodes.
4. **Batch 4 — P3.** Header relabels (Appendix B), icon placeholders, optional trade values/gating.

After each batch: run the set-difference check (placed types vs. defined types), confirm no duplicate identical `resource+pixel` pairs remain, and check `system.log.txt` for `resource_db.cpp(198)`.

---

## 7. Validation and rollback

**Post-edit checks**

| Check | Expected |
|---|---|
| Resource statements in 98–2416 | 1,093 after all batches |
| Trade nodes (excl. 118 monastery) | 975 |
| Placed types without a definition | none |
| Identical resource+pixel duplicates | none (except intentional single-pixel pairs like Venezia silk+glass) |
| `system.log.txt` resource link error | absent |
| Campaign load | reaches strategy map |

**Rollback:** timestamped backups already exist:

- `data\descr_sm_resources.txt.bak-20261205-111310`
- `data\world\maps\campaign\imperial_campaign\descr_strat.txt.bak-20261205-111310`

Take a fresh backup before Batch 1 if further edits are made.

---

## Appendix A — Verified coordinates (all PASS)

| ID | Resource | Coord | Region |
|---|---|---|---|
| P0-M1 | silk | 135,349 | Venezia |
| P0-M2 | fish | 247,224 | Corfu |
| P0-M4 | wool | 388,435 | Kyiv |
| P1-M3 | carpets | 362,186 | Milas |
| P1-M5 | natron | 599,224 | Van |
| P1-M6 | glass | 78,334 | Genova |
| P1-M7 | saffron | 432,261 | Kastamonu |
| P1-M8 | saffron | 97,432 | Würzburg |
| P1-M9 | tin | 144,443 | Chemnitz |
| P1-M10 | tin | 160,441 | Chomutov |
| P1-M11 | salt | 176,322 | Zadar |
| P1-M12 | grain | 431,368 | Oleski |
| P2-A1 | sugar | 443,134 | Kolossi |
| P2-A2 | sugar | 315,143 | Candia |
| P2-A3 | sugar | 420,66 | Dumyat |
| P2-A4 | sugar | 438,138 | Paphos |
| P2-A5 | sugar | 455,141 | Famagusta |
| P2-A6 | sugar | 411,61 | El Mahallah |
| P2-A7 | paper | 144,314 | Ancona |
| P2-A8 | silk | 371,262 | Constantinople |
| P2-A9 | wine | 207,418 | Pozsony |
| P2-A10 | weapons | 80,363 | Milan |
| P2-A11 | textiles | 105,344 | Mantova |
| P2-A12 | caviar | 259,335 | Smederovo |
| P2-A13 | wine | 87,434 | Stuttgart |
| P2-A14 | mastic | 330,211 | Chios |

---

## Appendix A.1 — Terrain (ground-type) verification

The coordinate audit itself used `map_regions.tga` + `descr_regions.txt`. That proves a pixel belongs to the intended **region**, but not that it is dry, passable, non-river terrain. All 26 proposed destinations were therefore re-checked against `map_ground_types.tga`, `map_heights.tga` and `map_features.tga` (all in `data/world/maps/base/`).

**Method.** `map_ground_types.tga` is 1281×901, i.e. 2× the region map, and is bottom-up: a descr coordinate `(x,y)` samples the 2×2 block at `(2x .. 2x+1, 899−2y .. 898−2y)`. Palette (vanilla M2TW): `(0,128,128)` fertile_low, `(96,160,64)` fertile_medium, `(101,124,0)` fertile_high, `(0,0,0)` wilderness, `(196,128,128)` mountains_high, `(98,65,65)` mountains_low, `(128,128,64)` hills, `(0,64,0)` forest_dense, `(0,128,0)` forest_sparse, `(0,255,128)` swamp, `(64,0,0)` ocean, `(196,0,0)` sea_shallow, `(255,255,255)` beach. Rivers are the `(0,0,255)` pixels in `map_features.tga` (640×450, also bottom-up).

**Result after adjustment:** every proposed destination is on dry land or an intentional coastal fish tile, none sits on `mountains_high`, and the only exact-river placements are the three river towns (Kyiv, Pozsony, Stuttgart). Ten destinations were nudged off a bad tile:

| ID | Resource | Original | Adjusted | Reason |
|---|---|---|---|---|---|
| P1-M5 | natron | 596,227 | **599,224** | lake water + river pixel → 4/4 fertile_high on Van shore |
| P1-M6 | glass | 77,336 | **78,334** | 3/4 mountains_high → wilderness/forest/fertile |
| P2-A2 | sugar | 316,144 | **315,143** | 2/4 mountains_high → 4/4 forest |
| P2-A3 | sugar | 420,65 | **420,66** | 2/4 swamp → 3/4 fertile_high |
| P2-A4 | sugar | 438,137 | **438,138** | exact river pixel → hills (river 1 px away) |
| P2-A6 | sugar | 410,62 | **411,61** | 2/4 sea → delta swamp/fertile |
| P2-A11 | textiles | 107,348 | **105,344** | 4/4 swamp + river → 4/4 fertile_medium |
| P2-A14 | mastic | 325,212 | **330,211** | exact sea pixel → 3/4 wilderness |
| P1-M7 | saffron | 431,261 | **432,261** | exact river pixel → hills/forest 1 px away |
| P2-A10 | weapons | 80,364 | **80,363** | one ocean subpixel in block → forest 1 px away |

**Deliberately retained water/river placements.** `P0-M2 fish` at 247,224 is half shallow sea / half beach — fish is a sea resource and is normally placed on water. `P0-M4 wool` (Kyiv), `P2-A9 wine` (Pozsony) and `P2-A13 wine` (Stuttgart) remain on river pixels because those towns sit on the Dnieper/Danube/Neckar; river trade is the point.

**Baseline in the live file.** Of the 971 existing trade nodes: 94 sit exactly on a river pixel and 9 are majority-water. Rivers are clearly tolerated by the mod/engine (river ports). The 9 water nodes are mostly plausible sea resources — fish 623, fish 878, coral 1993, mastic 1681 — but five are almost certainly errors: **horses 2127 (115,199), horses 2145 (432,418), sulfur 2213 (329,167), pitch 1722 (172,331), wine 2412 (84,436)** should be relocated in a later batch. Mountains are also tolerated: 13 existing nodes sit on `mountains_high` and 29 on `mountains_low` (mine resources are expected there).

---

## Appendix B — Stale header corrections (35)

These are `;Region_Name` comments, not engine data. Correct to the actual pixel region shown.

| Line | Resource | Current header | Actual region |
|---:|---|---|---|
| 187 | copper | Branicevo_Region | Golubac_Region |
| 206 | timber | Tsepina_Region | Nevrokop_Region |
| 207 | wool | Tsepina_Region | Nevrokop_Region |
| 214 | grain | Lovets_Region | Nikopol_Region |
| 215 | timber | Lovets_Region | Pleven_Region |
| 216 | wool | Lovets_Region | Pleven_Region |
| 237 | grain | Karvuna_Region | Kalliakra_Region |
| 283 | grain | Philadelphia_Region | Alasehir_Region |
| 284 | wine | Philadelphia_Region | Alasehir_Region |
| 473 | grain | Christoupolis_Region | Komotini_Region |
| 474 | livestock | Christoupolis_Region | Dyrama_Region |
| 475 | grain | Christoupolis_Region | Komotini_Region |
| 476 | gold | Christoupolis_Region | Dyrama_Region |
| 488 | fish | Berroia_Region | Platamon_Region |
| 489 | wine | Berroia_Region | Giannitsa_Region |
| 679 | marble | Roma_Region | Rome_Province |
| 680 | livestock | Roma_Region | Viterbo_Region |
| 681 | fish | Roma_Region | Viterbo_Region |
| 682 | timber | Roma_Region | Castello_Caetani_Region |
| 683 | fish | Roma_Region | Gaeta_Region |
| 872 | wine | Siracusa_Region | Catania_Region |
| 873 | olive_oil | Siracusa_Region | Catania_Region |
| 874 | fish | Siracusa_Region | Catania_Region |
| 875 | grain | Siracusa_Region | Caltanissetta_Region |
| 878 | fish | Mdina_Region | Malta_Region |
| 937 | grain | Cyprus | Nicosie_Region |
| 938 | olive_oil | Cyprus | Nicosie_Region |
| 939 | copper | Cyprus | Nicosie_Region |
| 992 | fish | Uskudar | Iznikmid_Region |
| 1037 | grain | Balic_Hisar_Region | Balik_Hisar_Region |
| 1075 | grain | Debrezun_Region | Debrecen_Region |
| 1076 | livestock | Debrezun_Region | Debrecen_Region |
| 1100 | gold | Prizen_Region | Zvecan_Region |
| 1109 | iron | Prilep_Region | Monastir_Region |
| 1110 | grain | Prilep_Region | Monastir_Region |

Two further header fixes from the P1 notes: line 1158 → `Krzemieniec_Region`, line 897 → `Cephalonia_Region`.

---

## Appendix C — Historical basis

Placements follow the exporters used in the audit: Cyprus/Crete/Egypt sugar; Erzgebirge tin (Chemnitz, Chomutov/Krupka); Milas and Konya carpets; Safranbolu (Kastamonu) and Würzburg saffron; Fabriano paper via Ancona; Chios mastic; Tolfa alum (1461) and Idrija mercury (1490); Altare and Murano glass; Danube sturgeon (caviar). The supporting bibliography is `sources-bibliography.md`; the Tolfa survey-chain design is in `mechanics/resource-gating.md` §4.

---

## Appendix D — Machine-readable list

`resource_fix_plan.csv` contains the 36 actionable rows (12 moves, 10 deletes, 14 adds) with `ID`, `Priority`, `Action`, `Line`, `Resource`, `FromX/Y`, `ToX/Y`, `TargetRegion`, `Rationale`.
