# Trade-Resource Audit — Tsardoms 2.0

**Audited file:** `...\mods\Fall_of_Constantinople_2.0 m2ex\data\world\maps\campaign\imperial_campaign\descr_strat.txt`
**Map data:** `world\maps\base\map_regions.tga` (641 × 450) + `world\maps\base\descr_regions.txt`
**Period:** summer 1448 – winter 1530 (the mod's declared campaign window)
**Read on:** 5 December 2026. Line numbers are from the live file as read; they will move if the file is edited.
**Patched (post-audit):** 5 December 2026 — restored the `dyes` definition in `descr_sm_resources.txt`, and fixed six `wyvadlsaw` → `wyvadslaw` faction-persona typos in `descr_strat.txt`. Items below marked **FIXED** reflect that patch.

---

## 0. Bottom line

1. **The resource file is two layers, not one.** The old block (lines 98–1437) contains **575** trade nodes; the “NEW RESOURCES — TSARDOMS 2.0 OVERHAUL” block (lines 1438–2416) adds **396**. The new block is substantially better georeferenced: **5.3%** of its nodes sit outside their labelled region, against **43.7%** in the old block.
2. **Most old-block “errors” are label drift, not gross misplacement.** Of 251 old-block mismatches, 185 are border/region-reassignment drift (within 15 px of the labelled region), 35 use stale or misspelled region headers, 24 are 15–40 px misplaced, 4 are >40 px gross, and 3 are invalid water pixels. The headline is therefore **“the old block's headers are stale”**, not “half the resources are in the sea”.
3. **`sugar` is defined but never placed.** `descr_sm_resources.txt` gives it trade value 15 (lines 332–335), but `descr_strat.txt` contains **zero** sugar nodes. This is the largest single historical omission: Cyprus, Crete, Egypt and the Levant were major sugar exporters in this period.
4. **`dyes` was placed but never defined — now FIXED.** Line 2068 has `resource dyes, 5, 319` at Montpellier, but the mod's `descr_sm_resources.txt` had no `type dyes` entry. This produced a real load-time `resource_db.cpp(198)` link error and the node was dropped. The base-game `dyes` block (trade 8, `resource_dye.CAS`, `resource_dyes.tga`) has since been restored to the mod file, so the node now resolves. Montpellier is a historically sensible dye/woad gateway.
5. **Six `regional_capital` regions receive zero trade nodes:** Constantinople, Smederovo, Pozsony, Milan, Mantova and Stuttgart. Constantinople (13-pixel region) and Milan are the serious cases; both have labelled nodes that land in neighbouring regions.
6. **Tin is historically wrong.** The three tin nodes are at Cagliari, Oristano and Kutná Hora. Sardinia has lead/zinc/silver but no significant tin; Kutná Hora is a silver district. Period tin came from Cornwall (off-map), the Erzgebirge (Chemnitz/Chomutov on this map) and Brittany/Iberia (off-map). This is the clearest “wrong resource in the wrong geology” case in the file.
7. **Two resources are post-start discoveries.** Tolfa alum (line 2403, Viterbo) is dated 1461; Idrija mercury (line 1980, Laibach) is dated 1490. Both are in-window, but both are visible from the 1448 start. The mod's own design notes already recommend handling Tolfa through a survey/investment chain rather than a start-state node (`mechanics/resource-gating.md` §4).
8. **Natron at Angora is anachronistic.** The Beypazarı trona deposit was identified in the 20th century. Period natron is Wadi Natrun (Egypt) and Lake Van, with Maghreb salt-lake sources; the mod already has plausible nodes at Damanhur/Rashid/Gabes.
9. **Several famous sources are missing:** Safranbolu saffron (Kastamonu), Fabriano paper (Ancona), Constantinople silk, and sugar anywhere. These are high-value, high-recognition additions that would improve both history and gameplay.
10. **There are obvious copy/paste artefacts:** Kyiv wool at Bonifacio's coordinates (line 1163), a Wurzburg saffron header over a Nalout coordinate (line 2413), triple-stacked Novo Brdo silver at one pixel, and several exact duplicate resource pixels in Genoa and Bonifacio.

---

## 1. Method and conventions

- Parsed every `resource <type>, <x>, <y>` statement in lines 98–2416.
- Excluded the four non-trade “monastery” resource types (`orthodox_monastery`, `catholic_monastery_central_european`, `catholic_monastery_italian`, `vlach_monastery`). That leaves **1,089 resource statements = 118 monastery nodes + 971 trade nodes**.
- The section label for each node is the nearest preceding `;Region_Name` header. The true region is read from the TGA at `(x, 449 − y)` and matched to the RGB block in `descr_regions.txt`. The Y-flip is not an assumption: with the flip, 72.2% of labels agree with the pixel region; without it, 3.1%.
- “Mismatch” means the pixel region differs from the section header. It does **not** by itself mean the coordinate is wrong: the header may be stale while the coordinate is intentionally in a neighbouring mining district.
- Distance is the minimum pixel distance from the node to the labelled region. This separates **drift** (≤15 px), **misplacement** (15–40 px), and **gross** (>40 px).
- Historical exporters are the principal sources within or adjacent to the map, not an exhaustive list. The bibliography is at the end.

---

## 2. What the file contains

| Layer | Lines | Trade nodes | Outside labelled region | Gross (>40 px) | Invalid pixel |
|---|---:|---:|---:|---:|---:|
| OLD block | 98–1437 | 575 | 251 (43.7%) | 4 | 3 |
| NEW block | 1438–2416 | 396 | 21 (5.3%) | 1 | 0 |
| **Total** | **98–2416** | **971** | **272 (28.0%)** | **5** | **3** |

Status breakdown of all 971 trade nodes:

| Status | Nodes | Meaning |
|---|---:|---|
| OK | 699 | Pixel region matches the header (including harmless suffix names). |
| DRIFT | 204 | Wrong header, but within 15 px of the labelled region — border/region-reassignment drift. |
| STALE_LABEL | 35 | Header names a region/settlement that no longer exists or is misspelled. |
| MISPLACED | 25 | 15–40 px from the labelled region. |
| GROSS | 5 | More than 40 px from the labelled region. |
| INVALID_PIXEL | 3 | Coordinate is water/non-region. |
| **Total** | **971** | |

Only **521 of 728** map regions receive at least one trade node; 207 receive none. That is not automatically wrong (many regions are poor or tiny), but it explains why some capitals are bare.

---

## 3. Systemic findings

### 3.1 The old block is a legacy layer with stale headers

The old block was built when the map had different region names and borders. Many of its headers still use the old names — `Cyprus`, `Smyrna`, `Philadelphia`, `Prilep`, `Debrezun`, `Balic_Hisar`, `Uskudar`, `Prizen` — while the TGA now returns `Nicosie_Region`, `Smyrna_Region`, `Alasehir_Region`, `Monastir_Region`, `Debrecen_Region`, `Balik_Hisar_Region`, `Iznikmid_Region`, `Zvecan_Region`. These 35 stale labels account for a large share of the mismatch count without necessarily being bad coordinates.

The genuinely bad old-block coordinates are few:

| Line | Resource | Header | True region | Distance | Comment |
|---:|---|---|---|---:|---|
| 987 | carpets | Milas | Konya_Region | 76.5 px | Milas carpets are real; coordinate is in Konya. |
| 1158 | grain | Kyiv_Region | Krzemieniec_Region | 56.4 px | Border/region drift, not a different economy. |
| 1163 | wool | Kyiv_Region | Corte_Region (Corsica) | 342.6 px | Exact copy of Bonifacio's wool coordinate. |
| 904 | wine | La_Canea_Region | water | — | Duplicate of the fish pixel at 249,195. |
| 898 | fish | Corfu_Region | water | — | Same water pixel; Corfu's real fish node should be on Corfu. |
| 425 | grain | Oleski_Region | Chortyca_Region | 40.2 px | Border drift on the lower Dnieper. |

The new block has one gross error: **line 2413**, saffron under a `Wurzburg_Region` header at `(101,71)`, which is in `Nalout_Region` (Jebel Nafusa, Libya), 361 px away.

### 3.2 Defined-but-unplaced and placed-but-undefined

| Resource | In `descr_sm_resources.txt` | Nodes in `descr_strat.txt` | Consequence |
|---|---|---:|---|
| `sugar` | Yes — trade value 15, lines 332–335 | **0** | A defined trade good that merchants can never work. Cyprus/Crete/Egypt sugar is the obvious missing chain. |
| `dyes` | **Yes (patched)** — trade 8, restored from base game | **1** (line 2068, Montpellier) | Definition now resolves and the node loads. |

This is the single most important data-integrity finding after the stale headers. `sugar` is also absent from `descr_regions.txt` and from the EDB, so the “sugar extraction overlay” described in the design notes is not currently backed by map data either.

### 3.3 Invalid pixels and duplicate stacks

**Invalid pixels (3):**

- `fish, 249, 195` — line 898, header Corfu; water.
- `wine, 249, 195` — line 904, header La Canea; water, and the same pixel as the fish. La Canea already has a valid wine node at line 903 `(299,149)`.
- `silk, 135, 348` — line 574, header Venezia; water. Venezia's only two land pixels are `(133,349)` and `(135,349)`; glass already uses `(135,349)`.

**Exact duplicate coordinate stacks (10 pixels):**

| Pixel | Resources / lines | Assessment |
|---|---|---|
| `(249,195)` | fish 898, wine 904 | Both invalid water. |
| `(254,298)` | silver 175, 176, 177 (Novo Brdo) | Triple-stacked same resource; either intentional richness or a copy error. |
| `(76,278)` | wool 258, 892 (Bonifacio), wool 1163 (Kyiv) | Clear copy/paste bug for Kyiv. |
| `(79,333)` | silk 252, 609 (Genoa) | Exact duplicate. |
| `(87,331)` | copper 253, 610 (Genoa) | Exact duplicate. |
| `(74,333)` | wine 254, 611 (Genoa) | Exact duplicate. |
| `(81,274)` | livestock 257, 891 (Bonifacio) | Exact duplicate. |
| `(425,227)` | grain 949 (Kangri), 953 (Angora) | Same pixel under two headers; one is redundant. |
| `(23,306)` | fish 2041, olive_oil 2042 (Marseille) | Different resources; acceptable but visually crowded. |
| `(384,424)` | wool 410, furs 411 (Bratzlav) | Different resources; acceptable. |

Duplicate same-resource pixels waste merchant slots and should be cleaned up even where the location is historically fine.

### 3.4 Zero-node regional capitals

68 regions carry the `regional_capital` flag. Six have no trade node at all:

| Region | Settlement | Why it matters | Current labelled nodes that land elsewhere |
|---|---|---|---|
| `Constantinople_Region` | Constantinople | The largest city and silk/textile entrepôt of the map. Region is only 13 pixels. | livestock 449, textiles 450, wine 451 → all in Selymbria. |
| `Milan_Region` | Milan | Major textile/armour manufacturing city. | silver 603 → Ivrea; textiles 604 → Novara; iron 605 → Casale; weapons 606 → Pavia. |
| `Pozsony_Region` | Pozsony | Regional capital and Danube trade town. | gold 249 → Kremnica (header error); silver 1050 → Lucenec; iron 1051 → Kremnica. |
| `Stuttgart_Region` | Stuttgart | Württemberg capital. | timber 841 → Göppingen; livestock 842 → Göppingen; weapons 843 → Ingolstadt. |
| `Smederovo_Region` | Smederovo | Danube fortress/trade town. | No resource section at all. |
| `Mantova_Region` | Mantova | Po-plain city. | Section marked `;Mantova_Region REMOVED` at line 587. |

The first two are the important fixes. Two region-data details support them: `Milan_Region` carries the `mines` hidden resource, and `Constantinople_Region` carries `silkroad` (`descr_regions.txt` lines 1151 and 32). Pozsony, Stuttgart, Smederovo and Mantova are lower priority but easy to give one plausible local resource each.

### 3.5 Post-start discoveries

| Line | Resource | Place | Historical date | Problem |
|---:|---|---|---|---|
| 2403 | alum | Viterbo (Tolfa) | 1461 (Corneto document 1461; Pius II's *Commentaries* 1462) | Visible from 1448, 13 years early. The mod's design notes already propose a survey chain instead (`resource-gating.md` §4). |
| 1980 | mercury | Laibach (Idrija) | 1490 (some sources 1492/1497) | Visible from 1448, ~42 years early. |

The audit does not recommend deleting either: both are legitimately in-window and both are important strategic resources. It recommends **documenting them as alt-history start states**, or gating them behind the existing discovery/investment mechanic.

### 3.6 Density and the old/new overlap

Only 79 regions have nodes in both layers, and only 9 resource+region pairs are duplicated across the layers. So the new block is mostly an additive gap-filler, not a second full pass. The densest regions are:

| Region | Nodes |
|---|---:|
| Suceava_Region | 11 |
| Tarnovo_Region | 7 |
| Lecce_Region | 7 |
| Palermo_Region | 7 |
| Caltanissetta_Region | 7 |
| Konya_Region | 6 |
| Cetatea_Alba_Region | 6 |
| Bacau_Region | 6 |
| Bari_Region | 6 |
| Catania_Region | 6 |
| Angora_Region | 6 |
| Kastamonu_Region | 6 |
| Cagliari_Region | 6 |

Suceava's 11 nodes are high but historically defensible for a Moldavian trade node (copper, silver, livestock, furs, wine, wool, salt ×2, potash, wax, horses). Cagliari's 6 and Caltanissetta's 7 are more questionable as a mix of mineral and agricultural exports; they are not necessarily wrong, but they flatten the difference between a mining district and a grain district.

---

## 4. Resource-by-resource audit

Verdict key: **Strong** = geography matches the historical record; **Good** = broadly right with local fixes; **Mixed** = some sound, some weak; **Weak** = mostly entrepôt/unsupported; **Broken** = fundamentally wrong or undefined.

### 4.1 Bulk food and rural staples

#### grain — 95 nodes — **Good**
Principal exporters: Egypt (Nile), Sicily, Apulia/Naples, Ottoman Rumelia and Thrace, Wallachia–Moldavia, Poland (Vistula), Anatolia.
Placement is broad and plausible; Egypt, Sicily, Apulia, the Danube and the Black Sea are all represented. 32 nodes are outside their header, but almost all are border drift (e.g., Chilia→Cetatea Alba, Targu Neamt→Bacau, Varad→Gyula). No gross error except the lower-Dnieper drift at line 425. The only structural gap is that Constantinople has no grain node despite being the largest consumer; that is covered by its Selymbria nodes functionally, but the region itself remains bare.

#### wine — 93 nodes — **Good**
Principal exporters: Crete (Malvasia), Cyprus (Commandaria), the Morea and Aegean Greece, Italy (Tuscany, Apulia, Sicily, Veneto), France (Burgundy, Languedoc, Provence), Hungary, Ottoman Anatolia and the Levant.
The distribution is one of the best in the file: Crete, Cyprus, Greece, Italy, France and the Danube are all present. Fix the water node at line 904 (delete it; La Canea already has valid wine at 299,149) and the Constantinople header problem (lines 449–451). Moravia/Bohemia nodes are marginal but historically defensible (Moravian wine existed).

#### livestock — 69 nodes — **Good**
Principal exporters: the Balkans, Anatolia, Hungary, Italy and the Maghreb; mostly local subsistence and transhumance rather than long-distance export.
Broadly plausible. 26 nodes are outside their header, again mostly border drift. Constantinople's livestock node sits in Selymbria; move it into the city region if the city is meant to be self-supplied.

#### horses — 56 nodes — **Strong**
Principal exporters: Hungary (royal and noble studs), Poland–Lithuania, the Ukrainian steppe, Anatolia (Turkmen), Syria/Arabia, the Barbary states, Sicily/Naples, and the heavy-horse regions of France/Flanders.
One of the strongest distributions in the file: Hungary, the steppe, Anatolia, Syria, Barbary, Sicily and Apulia are all covered. Only three border errors: Constantine→Setif (line 1689), Kairouan→Gammouda (line 1887), Tarabulis→Jefara (line 2308). The Sicilian/Apulian nodes correctly reflect the period's horse export.

#### timber — 52 nodes — **Good**
Principal exporters: Poland–Lithuania and the Baltic, the Carpathians, the Alps, Dalmatia, the Black Sea coast and Anatolia, and the Apennines.
Broadly correct. 21 nodes are outside their header, mostly border drift. The Stuttgart nodes (841–843) are the notable case: all three land in Göppingen/Ingolstadt and Stuttgart itself has zero. Venice's timber supply is represented through Dalmatia and the Alps, which is right.

#### olive_oil — 52 nodes — **Strong**
Principal exporters: Crete, the Morea and Aegean Greece, Apulia, Sicily, Tuscany/Liguria, the Levant, the Maghreb and the Aegean coast of Anatolia.
Excellent coverage. 12 nodes are outside their header, mostly border drift (e.g., Chios→Samos, Athens→Livadeia). No gross errors. This is a model distribution for a Mediterranean export.

#### salt — 50 nodes — **Strong**
Principal exporters: Dalmatia (Pag, Ston), Albania/Greece, North Africa (Sfax, Tozeur, Mahdia), Egypt (Mariout/Wadi Natrun), Crimea (Perekop), Wallachia–Moldavia (Ocna), Poland (Wieliczka/Bochnia), Austria (Salzburg/Hallstatt), Anatolia (Tuz Gölü), Cyprus.
Strong overall. The main errors are header/coordinate drift: the Pag node (line 165) lands in Senj; Gafsa/Sfax are cross-labelled (lines 1804, 2230); Tozeur's salt lands in Chott el Jerid (line 2342, actually a defensible salt-lake location); Alexandria's salt lands in Wadi Natrun (line 1477, also defensible as the natron/salt district). The historical salt geography is otherwise well captured.

#### fish — 48 nodes — **Good**
Principal exporters: the Mediterranean and Black Sea fisheries (Sardinia, Sicily, the Aegean, the Adriatic, the Black Sea), plus the Atlantic fisheries off-map; inland nodes represent curing and long-distance trade.
Broadly plausible. The water error is line 898 (Corfu) at `(249,195)`; line 904's wine node shares that pixel and is also invalid. Inland nodes such as Augsburg, Siena and Rome are not fisheries, but they are defensible as cured-fish markets.

#### cheese — 9 nodes — **Good**
Principal exporters: the Alpine dairies (Switzerland, Savoy), Italian Parmesan/Pecorino districts, the Balkans, Anatolia and the Low Countries (off-map).
Plausible. Only one border error: Constantine→Setif (line 1688). The Cagliari pecorino, Candia cheese and Alpine nodes are all historically sound.

### 4.2 Fibres, forest and rural industry

#### wool — 35 nodes — **Good**
Principal exporters: England and Flanders (off-map), Tuscany and Apulia, the Balkans, Anatolia and the Maghreb.
Broadly correct. The one gross error is line 1163: Kyiv wool is placed at Bonifacio's exact coordinate `(76,278)`, 343 px from Kyiv. Move it to Kyiv `(388,435)`. The other 12 mismatches are border drift. The Balkan and Anatolian nodes are historically sound.

#### textiles — 31 nodes — **Strong**
Principal exporters: Flanders (Cambrai, Arras), Brabant, Italy (Florence, Milan, Lucca, Venice), Germany (Augsburg, Nuremberg), France (Reims, Troyes), the Ottoman cities (Bursa, Salonica), Egypt and Syria.
Strong distribution. The glaring gap is Constantinople: its textile node (line 450) lands in Selymbria, so the city itself has zero. Milan's textile node (604) lands in Novara. Both should be moved into their city regions. The Flemish/French and Italian nodes are otherwise well chosen.

#### cotton — 15 nodes — **Strong**
Principal exporters: Egypt (Nile Delta), Syria (Aleppo, Damascus, Hama), Cilicia/Adana, Anatolia (Kayseri, Konya, Ayntab, Urfa, Tokat, Sivas, Malatya), Cyprus.
Zero mismatches. This is the cleanest resource distribution in the file. The Cilician, Syrian and Egyptian nodes match the historical cotton belt exactly.

#### hemp — 7 nodes — **Good**
Principal exporters: Russia, Poland–Lithuania, Ukraine, Hungary/Romania, northern Italy (Bologna, Modena, Parma) and Burgundy.
Plausible and well spread. No mismatches. The Italian hemp nodes support the naval/sailcloth chain, which is historically appropriate.

#### potash — 13 nodes — **Good**
Principal exporters: the forest zones of Russia, Poland–Lithuania, the Carpathians, Germany, France and Anatolia; potash is a by-product of hardwood ash.
Plausible. No mismatches. The distribution follows the forest belts rather than political borders, which is the right logic.

#### cork — 8 nodes — **Strong**
Principal exporters: Iberia (off-map), the Maghreb, Sardinia and Corsica.
Strong. One border error: Bejaia→Setif (line 1580). The Sardinian/Corsican and Maghrebi nodes match the cork-oak zone.

### 4.3 Minerals, metals and strategic materials

#### iron — 43 nodes — **Strong**
Principal exporters: Elba/Piombino, Styria and Carinthia, Lorraine, Franconia/Swabia, Brescia/Bergamo, Bosnia/Serbia, Anatolia and the Carpathians.
Strong. The Pisa node lands in Piombino (line 653), which is exactly the Elba iron district, so the geography is right even though the header is not. 16 nodes are outside their header, mostly border drift. Milan's iron node (605) lands in Casale; move it into Milan if the city is meant to have its own supply.

#### silver — 27 nodes — **Strong**
Principal exporters: Kutná Hora (Bohemia), Freiberg/Chemnitz (Saxony), Schwaz (Tyrol), Carinthia, Novo Brdo (Serbia), Srebrenica (Bosnia), Sardinia, Tuscany (Montieri) and Hungary (Nagybánya/Selmec).
Strong distribution, with two caveats. First, several nodes are correctly located but wrongly headed: line 787 (Innsbruck header, Schwaz pixel), line 785 (Innsbruck header, Sterzing pixel), lines 1145/1152 (Prague/Brunn headers, Kutná Hora pixels), line 1050 (Pozsony header, Lucenec pixel). These need header/comment fixes, not coordinate moves. Second, lines 175–177 are three identical silver nodes at `(254,298)` in Novo Brdo; either keep one or spread them around the district.

#### gold — 9 nodes — **Good**
Principal exporters: Hungary (Kremnica, Nagybánya, Transylvania), Bohemia (Jílové), Silesia (Zlaté Hory), Serbia (Novo Brdo) and Georgia (Caucasus).
Good, but the labels are messy. Line 249 is headed Pozsony but is correctly at Kremnica and even carries the comment `;Kremnica [checked: 228, 416]`; fix the header, not the coordinate. Line 310 is headed Beszterce but lands in Nagybánya (historically correct for the mining district). Line 1100 is headed Prizen/Prizren but lands in Zvecan (Novo Brdo), which is a different gold district. Line 1143 is headed Prague but is in Prague itself, which is fine. The six mismatches are mostly label drift, not bad geology.

#### copper — 21 nodes — **Good**
Principal exporters: Hungary (Neusohl/Besztercebánya), Tyrol, Salzburg/Styria, Serbia/Bosnia, Tuscany (Montecatini), Liguria, Anatolia (Ergani, Kastamonu), Cyprus (Skouriotissa) and the Caucasus (Kapan).
Good. The Genoa copper nodes at lines 253 and 610 are exact duplicates at `(87,331)`; remove one or move it to a different Ligurian/Tuscan district. The Cyprus and Anatolian nodes are historically sound. 14 mismatches are mostly border/header drift.

#### lead — 13 nodes — **Strong**
Principal exporters: Serbia/Bosnia (Novo Brdo, Srebrenica, Prizren), Sardinia, Carinthia/Styria, Saxony/Bohemia, Anatolia (Balıkesir, Kütahya) and England (off-map).
Strong. Only two mismatches: Beszterce→Huszt (line 309) and Wien→Wiener Neustadt (line 767). The lead nodes follow the silver districts, which is historically correct because the ores were mined together.

#### tin — 3 nodes — **Broken**
Principal exporters: Cornwall (off-map), the Erzgebirge (Saxony/Bohemia), Brittany (off-map) and Iberia (off-map).
All three nodes are wrong, and the comments show the intent. Line 1973 says `;Bohemian tin — Krušné Hory`, but the coordinate `(176,429)` is Kutná Hora, roughly 40 px south of the actual tin belt. Lines 1623/2123 claim Sardinian tin in Sulcis, but Sulcis is a lead/zinc/silver district, not a tin district. The correct on-map location is the **Erzgebirge**: place tin at **Chemnitz (144,442)** and **Chomutov (160,440)**, and delete or convert the Kutná Hora tin node. This is the single clearest geological error in the audit.

#### mercury — 2 nodes — **Good (date caveat)**
Principal exporters: Almadén (off-map), Idrija (from 1490) and Mount Amiata (Tuscany).
The Laibach node (line 1980) is Idrija, the correct location but 42 years before its discovery. The Sankt Veit node (line 2210) is weaker; Carinthian mercury is not a major period source. Keep Idrija with a date note; consider moving the second node to Mount Amiata/Siena if a second source is wanted.

#### sulfur — 8 nodes — **Strong**
Principal exporters: Sicily (Agrigento/Caltanissetta, Etna), Naples/Pozzuoli, the Aegean volcanic islands (Santorini, Milos), Anatolia (Van, Kars, Erzurum) and the Caucasus.
Strong. No mismatches. The Sicilian nodes are the major medieval source and are correctly placed.

#### saltpeter — 9 nodes — **Mixed**
Principal exporters: India (off-map), Egypt, Syria and Iraq; European nitre beds in France, Germany and Italy become important later in the period.
The eastern nodes (Aleppo, Baghdad, Cairo) are defensible. The Central European nodes (Brunn, Buda, Debrecen, Prague, Temesvar) are speculative for 1448–1530; large-scale saltpeter farming in Central Europe is mostly a 16th–17th-century development. Keep them if the gunpowder chain needs them, but document them as a design choice rather than a documented export.

#### natron — 4 nodes — **Mixed**
Principal exporters: Wadi Natrun (Egypt), Lake Van (eastern Anatolia) and the Maghreb salt lakes.
The Damanhur node (line 1720) lands in Wadi Natrun, which is correct; Rashid and Gabes are plausible. The Angora node (line 1486) is the problem: Beypazarı trona was identified in the 20th century. Move it to **Wadi Natrun (365,66)** or **Lake Van (596,227)**, or delete it.

#### alum — 3 nodes — **Strong (date caveat)**
Principal exporters: Tolfa (from 1461), Phocaea (Genoese until 1455–56), Kütahya/Gediz, Ischia and Melos.
The three nodes — Viterbo/Tolfa (line 2403), Smyrna/Phocaea (line 2270) and Kütahya (line 1967) — are the correct trio. The only issue is the start date: Tolfa is visible from 1448 although it was discovered in 1461, and the line's own comment says `;Tolfa alum — 1461 discovery, broke Ottoman monopoly`. The mod's design notes already recommend a survey chain; treat the node as an alt-history start state or gate it.

#### marble — 10 nodes — **Good**
Principal exporters: Carrara (Lucca/Pisa), Greece (Paros, Naxos, Penteli, Thasos), Anatolia (Afyon/Kütahya), Italy (Verona, Ravenna), Dalmatia (Brač/Split) and North Africa (Chemtou).
Good. The Nasso marble node (line 294) lands in Andros, not Naxos; move it to the Nasso_Region pixel. The Gyulafehervar and Kara Hisar nodes are plausible for Transylvanian and Afyon marble. Four mismatches, all local.

#### weapons — 10 nodes — **Good**
Principal exporters: Milan/Brescia, Nuremberg/Augsburg, Innsbruck, Passau, Solingen (off-map), Damascus and Toledo (off-map).
Good. The Milan weapons node (line 606) lands in Pavia; move it into Milan. The Stuttgart node (line 843) lands in Ingolstadt, which is a long way from Württemberg; move it to Stuttgart if a weapons node there is intended. The Nuremberg/Augsburg and Innsbruck nodes are sound.

### 4.4 Manufactures, crafts and luxuries

#### silk — 23 nodes — **Good**
Principal exporters: Constantinople, Bursa, the Aegean (Andros, Chios), Italy (Lucca, Florence, Venice, Genoa, Como, Modena, Bologna), Sicily/Calabria, Persia (Tabriz, Gilan), Georgia, the Levant (Beirut, Tripoli) and Greece (Thessaloniki, Mistra).
Good distribution, but the two most important fixes in the whole file are here. **Constantinople has no silk node**, despite being the period's great silk entrepôt and weaver; add one at `(373,262)`. **Venice's silk node is on water** at `(135,348)`; move it to `(133,349)`. Genoa's silk is duplicated at `(79,333)` (lines 252 and 609); remove one. The Bursa, Lucca, Florence and Persian nodes are all correct.

#### textiles — 31 nodes — see 4.2. Constantinople and Milan are the gaps; the rest is strong.

#### carpets — 15 nodes — **Good**
Principal exporters: Anatolia (Uşak, Kula, Gördes, Bergama, Konya, Karaman, Kayseri), Persia (Tabriz, Kashan, Isfahan), and the Cairo/Damascus markets.
Good. The Milas node (line 987) is at `(444,193)` in Konya, 76 px from Milas; move it to `(362,186)`. The Chilia node is an entrepôt rather than a production centre, but it is historically defensible because Moldavian trade carried Ottoman carpets north. The Bergama and Ozu-Cale nodes are local header/drift issues.

#### glass — 5 nodes — **Mixed**
Principal exporters: Venice/Murano, Bohemia (Krušné Hory), Germany (Nuremberg/Spessart), France (Normandy/Lorraine), Syria (Damascus), Egypt (Cairo) and Altare (Liguria).
Mixed. Venice, Bohemia (the Prague node lands in Chomutov, which is the right district) and Siena are plausible; Krakow is marginal; **Kyiv is weak** — Kyiv was a glass importer, not a major producer. Move the Kyiv node (line 1162) to **Genoa/Altare (78,336)** or **Nuremberg (128,432)**, or delete it.

#### paper — 6 nodes — **Good**
Principal exporters: Fabriano (the Marche), Amalfi, Germany (Nuremberg), Syria (Damascus), Egypt (Cairo) and Spain (Játiva, off-map).
Good but incomplete: **Fabriano is missing**, and its region (`Ancona_Region`) has zero nodes. Add `paper` at **Ancona (144,314)**. The Cairo, Damascus, Freiburg and Strassburg nodes are sound; Florence and Genoa are plausible as paper markets.

#### shipbuilding — 7 nodes — **Good**
Principal exporters: Dalmatia (Senj, Korčula, Trsat), the Black Sea (Sukhumi, Trebizond), Anatolia (Kastamonu) and the Levant (Latakia).
Good. No mismatches. The distribution matches the timber and pitch nodes, which is the right coupling.

#### mastic — 1 node — **Strong**
Principal exporter: Chios (the Genoese Maona monopoly).
Perfect: one node, on Chios, exactly where it belongs.

#### saffron — 7 nodes — **Good**
Principal exporters: Castile (off-map), Safranbolu (Anatolia), Aquila (Abruzzo), Kastoria (Macedonia), Persia (Tabriz/Erevan), Syria (Homs) and Germany (Würzburg; minor).
Mostly good, but two problems. **Safranbolu is missing**: the famous saffron town is in `Kastamonu_Region`, which currently has wax, copper and shipbuilding but no saffron. Add saffron at **Kastamonu (431,260)**. **Line 2413** is internally inconsistent: a `Wurzburg_Region` header over a `Nalout_Region` coordinate and a `;Nalout saffron` comment. Decide whether the line is Würzburg (move to 86,437) or Nalout (re-label the section); do not leave it as is.

#### coral — 15 nodes — **Strong**
Principal exporters: the Maghreb (Annaba, Bizerte, Bejaïa), Sardinia (Alghero, Cagliari), Sicily (Trapani, Messina), Naples, Provence and the Aegean (Rhodes, Chios).
Strong. Three border errors: Annaba→Constantine (line 1492), Bejaia→Setif (line 1581), Bizerte→El Kef (line 1597). The rest matches the Mediterranean coral fishery.

#### dates — 12 nodes — **Good**
Principal exporters: the North African oases (Biskra, Tozeur, Ghadames, Siwa, Fezzan), Egypt (Fayyum), Arabia (Medina/Aqaba) and Iraq (Basra/Baghdad).
Good. Three border errors (Hit, Tozeur, Aqaba). The Ceyanpinar (Cilicia) node is marginal — dates are not a Cilician staple — but it is not impossible as an oasis/irrigation garden.

#### luxury_goods — 11 nodes — **Good**
Principal exporters: the great entrepôts — Venice, Constantinople, Caffa, Ragusa, Buda, Vienna.
Good as a generic high-value trade marker. Constantinople's node is missing (like its other resources); add one if the city is meant to be a luxury market.

#### slaves — 7 nodes — **Strong**
Principal exporters: the Crimea (Caffa), the Black Sea (Cetatea Albă, Chilia, Brăila), the Balkans (Blagaj) and the steppe (Kyiv, Oleski).
Strong. This matches the Genoese/Tatar slave trade of the period. Three border errors (Oleski, Caffa→Cembalo, Blagaj→Makarska) are local.

#### amber — 5 nodes — **Weak**
Principal exporters: the Baltic (Sambia/Prussia, Lithuania, Latvia), Poland and Volhynia (Rivne); Black Sea/Crimea nodes are entrepôts, not sources.
Weak. Lwow, Halicz, Hotin, Cetatea Albă and Qirim are all trade-route points, not amber-producing regions. If amber is meant to represent the Baltic trade carried south, the nodes are defensible as markets; if it is meant to be a source, they are wrong. Consider moving at least one node to a Baltic region (not on this map) or re-labelling the resource as a luxury trade good.

#### caviar — 7 nodes — **Strong**
Principal exporters: the Volga/Caspian (Astrakhan, Sarai), the Azov/Don, the Danube and the Black Sea.
Strong. One border error (Astrakhan→Saray). The distribution matches the sturgeon fisheries.

#### rice — 7 nodes — **Strong**
Principal exporters: Egypt (Nile Delta), Iraq (Euphrates/Tigris), Syria (Hama/Ghab) and Persia (Gilan/Mazandaran, off-map).
Strong. One border error (Hillah→Shithatha). The Egyptian and Iraqi nodes are exactly right.

#### naphtha — 6 nodes — **Good**
Principal exporters: Iraq (Hit, Kirkuk, Baghdad), the Caucasus (Baku/Ganja) and Persia (Tabriz); Aleppo is marginal.
Good. One border error (Hit→Badiyat al-Iraq). The Caucasus and Iraq nodes are the period's classic naphtha sources.

#### wax — 15 nodes — **Good**
Principal exporters: the Balkans, Poland–Lithuania, Russia, Anatolia and the Caucasus.
Good. Three border errors (Qirim→Perekop, Nandorfehervar→Sabac, Drastar→Shumen). The distribution follows the forest/beekeeping belts.

#### furs — 18 nodes — **Good**
Principal exporters: Russia/Ukraine, Lithuania/Poland, the Balkans, Hungary, Anatolia/Armenia and the Caucasus.
Good. Eight border errors, but the overall belt (north/east → Balkan and Anatolian markets) is right.

#### potash, hemp, pitch — see 4.2. All are plausible forest/ naval-supply distributions with no gross errors.

### 4.5 Summary verdict table

| Resource | Nodes | Verdict | Single most important fix |
|---|---:|---|---|
| grain | 95 | Good | Border drift only; no structural fix. |
| wine | 93 | Good | Delete water node line 904. |
| livestock | 69 | Good | Move Constantinople node into the city. |
| horses | 56 | Strong | Three border errors only. |
| timber | 52 | Good | Move Stuttgart nodes into Stuttgart. |
| olive_oil | 52 | Strong | Border drift only. |
| salt | 50 | Strong | Pag node (165) into Zadar. |
| fish | 48 | Good | Water node line 898 into Corfu. |
| iron | 43 | Strong | Move Milan node into Milan. |
| wool | 35 | Good | Fix Kyiv wool line 1163. |
| textiles | 31 | Strong | Move Constantinople and Milan nodes. |
| silver | 27 | Strong | Fix Schwaz/Kutná Hora headers. |
| silk | 23 | Good | Add Constantinople; fix Venice water. |
| copper | 21 | Good | De-duplicate Genoa. |
| furs | 18 | Good | Border drift only. |
| wax | 15 | Good | Border drift only. |
| carpets | 15 | Good | Move Milas node out of Konya. |
| cotton | 15 | Strong | None. |
| coral | 15 | Strong | Three border errors only. |
| lead | 13 | Strong | Two border errors only. |
| potash | 13 | Good | None. |
| dates | 12 | Good | Three border errors only. |
| luxury_goods | 11 | Good | Add Constantinople node. |
| marble | 10 | Good | Move Nasso node to Naxos. |
| weapons | 10 | Good | Move Milan node into Milan. |
| cheese | 9 | Good | One border error only. |
| saltpeter | 9 | Mixed | Document Central European nodes as speculative. |
| gold | 9 | Good | Fix Kremnica/Pozsony header. |
| pitch | 8 | Good | None. |
| cork | 8 | Strong | One border error only. |
| sulfur | 8 | Strong | None. |
| caviar | 7 | Strong | One border error only. |
| rice | 7 | Strong | One border error only. |
| hemp | 7 | Good | None. |
| slaves | 7 | Strong | Three border errors only. |
| shipbuilding | 7 | Good | None. |
| saffron | 7 | Good | Add Safranbolu; fix line 2413. |
| naphtha | 6 | Good | One border error only. |
| paper | 6 | Good | Add Fabriano/Ancona. |
| glass | 5 | Mixed | Move Kyiv glass to Altare/Nuremberg. |
| amber | 5 | Weak | Re-label as trade goods or move to a source. |
| natron | 4 | Mixed | Move Angora node to Wadi Natrun/Van. |
| alum | 3 | Strong (date) | Gate Tolfa to 1461 or document. |
| tin | 3 | Broken | Move to Chemnitz/Chomutov; delete Kutná Hora. |
| mercury | 2 | Good (date) | Gate Idrija to 1490 or document. |
| mastic | 1 | Strong | None. |
| dyes | 1 | Fixed | Definition restored (trade 8); still thin — add woad/madder/kermes nodes. |
| **sugar** | **0** | **Missing** | Add Cyprus/Crete/Egypt nodes. |

---

## 5. Priority fixes

### P0 — data integrity and top historical omissions

| # | Line(s) | Current | Problem | Recommended fix |
|---:|---|---|---|---|
| 1 | 2068 | `resource dyes, 5, 319` | **FIXED** — `type dyes` was missing from `descr_sm_resources.txt`, dropping the node. | Definition restored from the base-game block (trade 8, `resource_dye.CAS`, `resource_dyes.tga`). |
| 2 | none | `sugar` has zero nodes | Defined (trade 15) but never placed. | Add sugar at Kolossi `(443,134)`, Candia `(316,144)`, Dumyat `(420,65)`; optional Paphos `(438,136)`, Famagusta `(455,142)`, El Mahallah `(410,62)`. |
| 3 | 574 | `silk, 135, 348` | Water; Venezia region is only `(133,349)` and `(135,349)`. | Move to `(133,349)`. |
| 4 | 898, 904 | `fish, 249, 195` / `wine, 249, 195` | Both water; wine is also a duplicate of La Canea's valid wine. | Move fish to Corfu `(244,227)`; delete wine 904 (valid wine is line 903 at `299,149`). |
| 5 | 1163 | `wool, 76, 278` under Kyiv | Exact copy of Bonifacio's wool pixel, 343 px from Kyiv. | Move to Kyiv `(388,435)`. |
| 6 | 2413 | `saffron, 101, 71` under Wurzburg | Header and comment disagree; coordinate is Nalout, Libya. | Decide: Würzburg `(86,437)` or re-label as Nalout. Better still, add Safranbolu at Kastamonu `(431,260)`. |
| 7 | 1623, 2123, 1973 | tin at Cagliari, Oristano, Kutná Hora | Sardinia and Kutná Hora have no significant tin; the comments claim “Sardinian tin” and “Bohemian tin — Krušné Hory” but the coordinates are in Sulcis and Kutná Hora. | Move two nodes to Chemnitz `(144,442)` and Chomutov `(160,440)`; delete/convert the third. |
| 8 | 2403 | alum at Viterbo/Tolfa | Tolfa discovered 1461; node visible from 1448 (the line's own comment admits “1461 discovery”). | Gate behind the survey chain (`resource-gating.md` §4) or document as alt-history. |
| 9 | 1980 | mercury at Laibach/Idrija | Idrija discovered 1490; node visible from 1448. | Gate/document; keep the location. |
| 10 | 1486 | natron at Angora | Beypazarı trona is a 20th-century identification. | Move to Wadi Natrun `(365,66)` or Lake Van `(596,227)`. |

### P1 — zero-node capitals and famous missing sources

| # | Target | Current | Recommended fix |
|---:|---|---|---|
| 11 | Constantinople | livestock 449 `(366,265)`; textiles 450 `(369,263)`; wine 451 `(364,264)` — all Selymbria | Move to `(371,262)`, `(372,262)`, `(371,263)`; add silk at `(373,262)`. |
| 12 | Milan | silver 603 `(72,359)`; textiles 604 `(77,352)`; iron 605 `(73,346)`; weapons 606 `(84,351)` | Move to `(80,364)`, `(81,363)`, `(79,362)`, `(80,362)`; or at least move textiles and weapons into the city. |
| 13 | Pozsony | gold 249 is Kremnica; silver 1050 is Lucenec; iron 1051 is Kremnica; 0 true nodes | Fix the 249 header to Kremnica; add wine at `(207,418)` if Pozsony should have a local resource. |
| 14 | Stuttgart | timber 841 `(103,414)`; livestock 842 `(113,417)`; weapons 843 `(127,424)` | Move timber/livestock to `(87,434)`/`(88,433)`; move weapons or delete it. |
| 15 | Smederovo | No resource section | Add grain or wine at `(259,335)`. |
| 16 | Mantova | Section marked REMOVED at line 587 | Add grain/livestock at `(107,348)`. |
| 17 | Ancona / Fabriano | 0 nodes; fish/livestock labelled Ancona land in Urbino/Ascoli | Add paper at `(144,314)`; optionally move one fish node to Ancona. |
| 18 | Kastamonu / Safranbolu | No saffron node | Add saffron at `(431,260)` or `(428,265)`. |

### P2 — duplicates, gross errors and label clean-up

| # | Line(s) | Issue | Fix |
|---:|---|---|---|
| 19 | 252, 609 | Genoa silk duplicated at `(79,333)` | Remove one. |
| 20 | 253, 610 | Genoa copper duplicated at `(87,331)` | Remove one. |
| 21 | 254, 611 | Genoa wine duplicated at `(74,333)` | Remove one. |
| 22 | 258, 892 | Bonifacio wool duplicated at `(76,278)` | Remove one. |
| 23 | 257, 891 | Bonifacio livestock duplicated at `(81,274)` | Remove one. |
| 24 | 175–177 | Novo Brdo silver triple-stacked at `(254,298)` | Keep one or spread around the district. |
| 25 | 949, 953 | Grain duplicated at `(425,227)` under Kangri/Angora | Remove one. |
| 26 | 987 | Carpets at `(444,193)`, Milas header, true Konya | Move to Milas `(362,186)`. |
| 27 | 165 | Salt at `(172,332)`, Zadar header, true Senj | Move to Zadar `(176,322)`. |
| 28 | 1162 | Glass at Kyiv | Move to Altare/Genoa `(78,336)` or Nuremberg `(128,432)`. |
| 29 | 249, 787, 785, 1050, 1051, 1145, 1152 | Label-only mining errors: Kremnica under Pozsony; Schwaz/Sterzing under Innsbruck; Lucenec under Pozsony; Kutná Hora under Prague/Brunn | Fix the headers/comments; the coordinates are in the right mining districts. |
| 30 | 35 stale labels | `Cyprus`, `Smyrna`, `Philadelphia`, `Prilep`, `Debrezun`, `Balic_Hisar`, `Uskudar`, `Prizen` etc. | Re-label to the current region names (`Nicosie`, `Smyrna`, `Alasehir`, `Monastir`, `Debrecen`, `Balik_Hisar`, `Iznikmid`, `Zvecan`). |

### P3 — optional historical polish

- **Dyes (now defined):** add woad in Languedoc/Thuringia/Lombardy, madder in Anatolia/the Low Countries, kermes in Anatolia/Armenia, and Polish cochineal in Red Ruthenia. One Montpellier node is too thin for a 15th-century cloth economy.
- **Glass:** add a Bohemian node at Chomutov and an Altare/Genoa node; keep Venice/Murano as the high-end centre.
- **Amber:** either accept the current nodes as trade-route markers and say so in the comments, or move one to a Baltic source (off-map).
- **Saltpeter:** keep the eastern nodes; treat the Central European nodes as a gameplay concession and document it.
- **Sugar:** if added, consider a small sugar chain (Cyprus/Crete/Egypt → Venetian/Genoese refineries) because the resource already has a trade value and a placeholder model.

---

## 6. Historical basis and caveats

This audit uses the map's own region names and the mod's period (1448–1530). The historical judgements are based on the standard economic histories already in the research corpus, especially:

- Eliyahu Ashtor, *Levant Trade in the Later Middle Ages* (Princeton, 1978) and *A Social and Economic History of the Near East in the Middle Ages* (1976) — Levant and Mamluk trade.
- Angeliki Laiou (ed.), *The Economic History of Byzantium* (Dumbarton Oaks, 2002) and Laiou & Morrisson, *The Byzantine Economy* (2007) — Constantinople, silk, grain and the Aegean.
- Halil İnalcık & Donald Quataert (eds.), *An Economic and Social History of the Ottoman Empire, 1300–1914* (CUP, 1994), and İnalcık, “Bursa and the Silk Trade” — Bursa silk, Anatolian cotton, Ottoman provisioning.
- Michel Balard, *La Romanie génoise* (1978) and “The Black Sea: Trade and Navigation (13th–15th c.)” — Caffa, Chios, Phocaea, alum/mastic, Black Sea slaves and grain.
- Peter Spufford, *Money and its Use in Medieval Europe* (CUP, 1988) — silver, gold and mining districts.
- Hannah Barker, *That Most Precious Merchandise: The Mediterranean Trade in Black Sea Slaves, 1260–1500* (Penn, 2020) — slave nodes.
- Steven Epstein, *An Economic and Social History of Later Medieval Europe, 1000–1500* (CUP, 2009) — general trade and industry.
- The mod's own design notes: `mechanics/resource-gating.md` (strategic-resource sourcing and the Tolfa device), `mechanics/mechanic-suggestions.md` (Tolfa 1461, Idrija 1490, Schwaz), `economic-models.md` (Kutná Hora, Schwaz, Novo Brdo), and `source-material/Genoa/Balard_Romanie_Genoise_Notes.md` (mastic/alum Maona).

Caveats:

1. **The map is not the economy.** A resource node means “this region exports or markets the good”, not “the only production site”. Entrepôts (Chilia carpets, Caffa amber, Kyiv glass) can be defensible as trade nodes even when they are not sources.
2. **Several resources are generic or design-driven.** `luxury_goods`, `saltpeter`, `dyes` and `amber` do not have a single “correct” geography; the audit flags only clear mismatches and undefined types.
3. **The period is 82 years long.** A node that is anachronistic in 1448 (Tolfa, Idrija) is legitimate by 1530. The report treats these as date-gating issues, not placement errors.
4. **Line numbers will drift.** The file was being edited on the audit date; use the CSV's `Line` and `X/Y` columns to relocate any node after an edit.
5. **The old block's 43.7% mismatch rate overstates the problem.** Most of it is stale headers and border drift; the genuinely bad coordinates are a short list (lines 425, 574, 898, 904, 987, 1158, 1163, 2413).

---

## 6.1 Terrain (ground-type) verification

The region-pixel audit proves region ownership, not passability. A follow-up pass checked all 26 fix-plan destinations and the 971 live nodes against `map_ground_types.tga`, `map_heights.tga` and `map_features.tga` (all in `data/world/maps/base/`; the ground map is 2× the region map and bottom-up).

- **Proposed destinations:** 10 were nudged off a water, `mountains_high`, river or swamp tile — natron, glass, two saffron, three sugar nodes, weapons, textiles and mastic. After the nudge none is on `mountains_high`; fish stays on a coastal sea tile by design; Kyiv (wool), Pozsony and Stuttgart (wine) stay on river pixels because those are river towns; caviar is river-adjacent by design. Details in `RESOURCE_FIX_PLAN.md`, Appendix A.1.
- **Live nodes:** 94/971 sit exactly on a river pixel (river trade is common and tolerated by the engine), and 9 are majority-water. Fish 623/878, coral 1993 and mastic 1681 are plausible sea resources; **horses 2127 (115,199), horses 2145 (432,418), sulfur 2213 (329,167), pitch 1722 (172,331) and wine 2412 (84,436) are almost certainly misplaced on water** and should be relocated in a later batch.
- **Mountains:** 13 live nodes sit on `mountains_high` and 29 on `mountains_low`; mines are normally placed on mountains, so this is expected rather than an error.

---

## 7. Deliverables

- `TRADE_RESOURCE_AUDIT.md` — this report.
- `trade_resources_verified.csv` — all 971 trade nodes with `Line`, `Section`, `Resource`, `X`, `Y`, `Label`, `TrueRegion`, `Status` (`OK`/`DRIFT`/`STALE_LABEL`/`MISPLACED`/`GROSS`/`INVALID_PIXEL`), `DistancePx`, and the original comment. Filter `Status != OK` for the 272 nodes that need review.
- `RESOURCE_FIX_PLAN.md` — proposed position moves, deletions, new placements and tweaks, with every coordinate verified against `map_regions.tga`.
- `resource_fix_plan.csv` — the same 36 actions in machine-readable form.
- The report files are copied beside `descr_strat.txt` in the `imperial_campaign` folder for convenience.

---

*End of audit.*
