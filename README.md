<div align="center">

# 🐉 DragonUI — MoP 5.4.8

**A complete Retail / Dragonflight-inspired UI overhaul natively adapted for World of Warcraft 5.4.8 (Mists of Pandaria).**

`WoW 5.4.8 (Build 18414)` • `Full Retail Reskin` • `10 Locales` • `MIT License`

[📥 Download](#-download--installation) • [🎨 Full Reskin](#-full-retail-reskin) • [✨ Highlights](#-standout-features--details) • [🔧 Commands](#-commands) • [🙏 Credits](#-credits-and-references)

<br>

<!-- HERO SCREENSHOT: Replace .github/readme/cover.jpg with a MoP 5.4.8 full-UI screenshot -->
<kbd><img alt="DragonUI MoP 5.4.8 in game" src=".github/readme/cover.jpg" width="100%"></kbd>

</div>

---

Based on [NeticSoul/DragonUI](https://github.com/NeticSoul/DragonUI), **DragonUI548** goes far beyond a simple API port. It brings a cohesive **full Retail reskin** across almost every Blizzard window and popular MoP addons, paired with **modernized nameplates, combat indicators, a Retail Auction House, and dozens of quality-of-life details** built specifically for **Mists of Pandaria 5.4.8 (build 18414)**.

> **Looking for WotLK 3.3.5a?** Visit the original upstream project at [NeticSoul/DragonUI](https://github.com/NeticSoul/DragonUI).

---

## 🌟 Why DragonUI for MoP 5.4.8?

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>🛠️ Native MoP 5.4.8 Adaptation</h3>
      Built for interface <code>50400</code> (build 18414): Monk support, 5.4.8 CLEU &amp; power APIs, <code>OverrideActionBar</code>, <code>StanceButton</code>, Extra Action Button in Edit Mode, native <code>ActionButtonUseKeyDown</code> two-way sync, and MoP DBC fog-of-war data.
    </td>
    <td width="50%" valign="top">
      <h3>🎨 Full Retail UI Reskin</h3>
      Unified dark Dragonflight chrome across Character, Inspect, Spellbook, Talents/Glyphs, Professions &amp; Archaeology, Collections, Dressing Room, Auction House, Social, Guild, LFG, PvP, Quest Log, Dungeon Journal, Achievements, Mail, Bags, and more.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>⚔️ Next-Gen Nameplates &amp; Combat</h3>
      Advanced aura tracking with Spellbook Per-Spell Overrides, Blizzard-accurate Proc glows, Radial (No Glow) swipes, enemy cooldowns, interruptible vs. uninterruptible castbar contrast, target class resources, and Portrait CC icons.
    </td>
    <td width="50%" valign="top">
      <h3>✨ Handcrafted QoL Details</h3>
      Pulsing combat halos on World Map party/raid pins, click-outside-to-unfocus in the Auction House, freely draggable windows everywhere, Quick Setup wizard, BoE bag tags, and seamless Auctionator, Details!, DBM &amp; Zygor integrations.
    </td>
  </tr>
</table>

---

## 🎨 Full Retail Reskin

Every major interface window shares the same dark, crisp Retail visual language — with **Dark Mode** support and **free window dragging** across both Blizzard and DragonUI panels.

<!-- REPLACE src WITH YOUR IMAGE OR GIF (e.g. .github/readme/showcase-reskin.png) -->
<p align="center">
  <kbd><img alt="Full Retail Reskin Showcase" src=".github/readme/placeholder-reskin.svg" width="100%"></kbd>
</p>

| Category | Reskinned Windows & Integrations |
| --- | --- |
| **Character & Progression** | **Character Panel** (MoP stats, spec-linked equipment sets, Honor/Conquest currencies) • **Inspect Frame** (race backdrops, even in shapeshift forms) • **Spellbook** (spec Core Abilities, off-spec/future spells, Professions tab) • **Spec, Talents & Glyphs** • **Professions & Archaeology** (favorites, filters, search) |
| **Collections & Style** | **Collections** (Mounts, Pets, Transmogrification) • **Dressing Room** (unified Retail chrome with race backdrop fallback) |
| **World, PvE & PvP** | **World Map** (windowed chrome + Quest Log side panel) • **Quest Log** • **Dungeon Journal** (Encounter Journal) • **Group Finder** (`PVEFrame` / LFG) • **PvP Window** • **Achievements** • **Quest Dialogs** • **Flight Map** |
| **Social & Economy** | **Auction House** (full Retail Buy/Sell/Auctions shell) • **Social / Friends** • **Guild** (centered tabard crest + reliable dragging) • **Merchant / Vendor** • **Mailbox** • **Loot & Loot Rolls** |
| **Inventory & HUD** | **Bags / Bagster** (all-in-one bag + sorting & slot locking) • **Minimap** (round or square, SexyMap borders, addon collector, Farm Mode) • **Objective Tracker** • **Action Bars, Unit Frames, Castbars, Micro Menu, Chat & Game Menu** |
| **Third-Party Addons** | **Auctionator / AuctionatorRemastered** (embedded directly inside DragonUI's Auction House tabs, including Deals & Logs) • **Details!** (matching DragonUI skin) • **DBM 5.4.10** (Boss Timers integrated with Edit Mode) • **Zygor** (World Map pin click-to-waypoint & zoom overlay sync) |

---

## ✨ Standout Features & Details

### 🏷️ Nameplates, Auras, Glows & Castbars

Built from the ground up for MoP's `NamePlate%d+` two-child (`barFrame` / `nameFrame`) architecture, with full native bar suppression (including tapped/gray units) and configurable **fade-in / fade-out** animations.

<!-- REPLACE src WITH YOUR IMAGE OR GIF (e.g. .github/readme/showcase-nameplates.gif) -->
<p align="center">
  <kbd><img alt="Nameplates, Auras, Glows and Castbars" src=".github/readme/placeholder-nameplates.svg" width="100%"></kbd>
</p>

- **Advanced Aura Tracking & Enemy Cooldowns:** Dedicated aura presets, bottom enemy cooldown row, and **Per-Spell Overrides** featuring a built-in **Spellbook dropdown** (with optional Spell ID fallback), **1–20 priority ordering**, and **Mine vs. All** display mode.
- **Revamped Glows & Cooldown Swipes:** Multiple glow styles including a **Proc** glow matching Blizzard's native action bar (`IconAlertAnts` with exact animation layers), plus **Border**, **Pixel**, **Shine**, and **Button** styles with live combat/dispel sync. Includes **Radial (No Glow)** cooldown swipe and configurable decimal countdown threshold.
- **Clearer Enemy Castbars:** Unified Modern castbar with left icon, centered spell name, and distinct darkened background & border tinting so **interruptible** vs. **uninterruptible / immune** casts stand out instantly.
- **Class Resources on Target Nameplate:** Display combo points / class resources directly on your target's nameplate, alongside threat coloring, quest/rare icons, and name-only friendly plates.

---

### 🏛️ Retail Auction House & Auctionator Embed

A full Retail-inspired Auction House experience designed for MoP 5.4.8, whether you use the built-in shell or pair it with **Auctionator / AuctionatorRemastered**.

<!-- REPLACE src WITH YOUR IMAGE OR GIF (e.g. .github/readme/showcase-auctionhouse.png) -->
<p align="center">
  <kbd><img alt="Retail Auction House and Auctionator Embed" src=".github/readme/placeholder-auctionhouse.svg" width="100%"></kbd>
</p>

- **Multi-Page Aggregated Browse:** Scans pages up front, groups listings by item, supports **unit-price sorting**, rarity/level/usable filters, and one-click drill-down to individual auctions.
- **Native Auctionator Integration:** Automatically embeds **Auctionator** and **AuctionatorRemastered** tabs (including **Deals** and **Logs** panels) inside the unified 840px DragonUI window with matching inputs, scrollbars, and mousewheel scrolling.
- **Click-Outside-to-Unfocus:** Clicking anywhere outside a search, filter, or price input immediately clears focus without swallowing your click — no more typing WASD into the search bar.

---

### 🗺️ World Map & Navigation

A clean windowed Retail World Map with a collapsible Quest Log side panel and rich MoP-specific data.

<!-- REPLACE src WITH YOUR IMAGE OR GIF (e.g. .github/readme/showcase-worldmap.gif) -->
<p align="center">
  <kbd><img alt="World Map Features" src=".github/readme/placeholder-worldmap.svg" width="100%"></kbd>
</p>

- **Live Combat Indicator on Map Pins:** Party and raid members currently in combat display a smooth **pulsing red/orange combat halo** directly on their map blip.
- **MoP Undiscovered Area Reveal:** Uses native **5.4.8 (build 18414) DBC fog-of-war data** to reveal unexplored areas at full brightness without dark tinting.
- **Zoom, Pan & Zygor Sync:** Smooth scroll-wheel zoom and drag-pan with clean overlay clipping, plus **Zygor** pointer integration (clicking map pins forwards waypoints directly to Zygor).
- **Updated MoP Map Data:** Includes a **Pet Tamers** filter, refreshed MoP dungeon entrances, flight points, zone level ranges, and proper `MEDIUM`-strata layering so the player cursor (`WorldMapPlayerUpper`/`Lower`) never bleeds over your Spellbook or other panels.

---

### 💚 Unit Frames, Portrait CC & Action Bars

<!-- REPLACE src WITH YOUR IMAGE OR GIF (e.g. .github/readme/showcase-unitframes.gif) -->
<p align="center">
  <kbd><img alt="Unit Frames and Portrait CC" src=".github/readme/placeholder-unitframes.svg" width="100%"></kbd>
</p>

- **Portrait CC Icons:** Shows active crowd control icons neatly tucked under the portrait ring, with configurable timer font size (`12–44`) and color.
- **Unit Frames & Layers:** Retail HD or WoW Forever styles for player, target, focus, party, pet, ToT, ToF, and boss frames — with **Fat Health Bar** (mana bar cleanly attached underneath by default), elite dragon decoration, class/race portraits, **heal prediction**, **absorb shields**, and **animated health loss**.
- **MoP-Ready Action Bars:** Configurable grids, visibility rules, stance/pet/vehicle/`OverrideActionBar` support, **Extra Action Button** movable in Edit Mode, and **Key Press** bound directly to MoP's native `ActionButtonUseKeyDown` CVar (synced in both directions with Blizzard's Interface panel).

---

### 🧰 Everyday Quality of Life & Little Details

- **Quick Setup Wizard:** First-run setup window to pick your theme, nameplate aura preset, and layout in seconds.
- **Edit Mode & Layout Presets:** Move nearly every UI element with live X/Y coordinates and pixel-by-pixel nudges; save, load, import, and export full layouts via shareable strings.
- **Freely Draggable Windows:** Drag any Blizzard or DragonUI panel anywhere on screen — no more locked frames.
- **Smart Bags & Bagster:** Configurable **BoE indicators** on item slots, auto-hiding of Normal/Trade subtabs in Bagster when no profession bag is equipped, plus bag/bank/guild-bank sorting with slot locking.
- **Dark Mode & Custom UI Scale:** Three Dark Mode presets + custom color picker, and custom UI scaling from `0.40` to `1.15`.
- **Utility Suite:** Enhanced tooltips (class borders, item levels, Spell IDs, per-character item counts), chat skins/URL copy/class colors, automation (auto-repair, sell junk, cross-realm invite auto-accept, max-level auto greed/disenchant), Personal Resource Display, and swing timers.

<details>
<summary><strong>📸 More Screenshots (Edit Mode, Alternative Layout, Settings)</strong></summary>

<br>

<!-- Existing screenshots — replace anytime with updated MoP 5.4.8 captures -->
<kbd><img alt="Edit Mode" src=".github/readme/editor-mode.jpg" width="100%"></kbd>

<kbd><img alt="Alternative Layout" src=".github/readme/layout.jpg" width="100%"></kbd>

<kbd><img alt="Settings Panel" src=".github/readme/settings.jpg" width="100%"></kbd>

</details>

---

## 🌍 Localization

Fully localized across **10 languages** (including all new MoP reskins, nameplate options, and Auction House strings):

`English (enUS)` • `Français (frFR)` • `Deutsch (deDE)` • `Español (esES / esMX)` • `Português (ptBR)` • `Русский (ruRU)` • `한국어 (koKR)` • `简体中文 (zhCN)` • `繁體中文 (zhTW)`

---

## 📥 Download & Installation

1. Clone or download this repository from [alan-rep/DragonUI548](https://github.com/alan-rep/DragonUI548.git) (using Git or GitHub's **Code → Download ZIP** button).
2. Extract the archive and copy both `DragonUI` and `DragonUI_Options` into:
   ```text
   World of Warcraft/Interface/AddOns/
   ```
3. Launch **WoW 5.4.8** and make sure both addons are enabled in the AddOns list.
   - If you use DragonUI's **Nameplates** module, disable other nameplate addons (such as TidyPlates) to avoid frame conflicts.
4. Open the settings panel in game with `/dui`.

<details>
<summary><strong>Upgrading from an older version?</strong></summary>

1. Delete the old `DragonUI` and `DragonUI_Options` folders from `Interface/AddOns/`.
2. Install the new version using the steps above.
3. In game, type `/dui`, open **Profiles**, and click **Reset Profile** if you want to start from the latest defaults (note: this resets your saved positions and settings).

</details>

---

## 🔧 Commands

| Command | Action |
| --- | --- |
| `/dui` | Open the settings panel |
| `/dui edit` | Toggle Edit Mode |
| `/dui farm` | Toggle Minimap Farm Mode |
| `/dui help` | List all available commands |
| `/sort` | Sort your bags |
| `/tt <message>` | Whisper your current target |
| `/rl` | Reload the UI |

---

## 💬 Community

Join the upstream DragonUI Discord to share setups, get help, and follow the broader DragonUI community:

<a href="https://discord.gg/C9PDJEr2uh"><img alt="Join the DragonUI Discord" src="https://discord.com/api/guilds/381471631643639820/widget.png?style=banner2"></a>

---

## 🙏 Credits and References

DragonUI548 is a MoP 5.4.8 port and expansion of [NeticSoul/DragonUI](https://github.com/NeticSoul/DragonUI). It builds on original work, adapted code, and ideas from these addon authors and projects — full licenses are listed in [`THIRD_PARTY_NOTICES.md`](DragonUI/THIRD_PARTY_NOTICES.md).

<details>
<summary><b>Addons and references (16)</b></summary>

| Project | Author | Contribution |
|---|---|---|
| [Dragonflight UI (Classic)](https://github.com/Karl-HeinzSchneider/WoW-DragonflightUI) | Karl-HeinzSchneider | Primary design reference; code snippets and textures adapted (MIT) |
| [New Era](https://www.curseforge.com/wow/addons/new-era-retail-ui-in-classic) | Ashgaroth | Upstream of DragonUI_NewEra; design reference for the talents, spellbook, merchant, character panel, world map and retail nameplates; talent textures obtained via it (Blizzard art) |
| [DragonUI_NewEra](https://github.com/ghbset/DragonUI_NewEra) | ghbset, [LoneBrownie](https://github.com/LoneBrownie), contributors | Art and geometry reference for the character panel, talents, merchant, collections, auction house and world map; Blizzard textures obtained via it |
| [pretty_actionbar](https://github.com/s0h2x/pretty_actionbar) / [pretty_minimap](https://github.com/s0h2x/pretty_minimap) | s0h2x | Original inspiration for the action bars and minimap; some textures obtained via them (Blizzard art) |
| [RetailUI](https://github.com/a3st/RetailUI) | a3st (Dmitriy) | Minimap, buff frame and API helper code and textures adapted (MIT) |
| [KPack](https://github.com/bkader/KPack) | bkader | Chat mods code adapted (MIT/X); source of the Combuctor code in Bagster and of the GearScoreLite formula |
| [Combuctor](https://github.com/Jaliborc/Combuctor) | Jason Greer (Tuller), João Cardoso (Jaliborc) | Bagster code adapted from Combuctor 4.2 via KPack (MIT) |
| [NotPlater](https://github.com/RichSteini/NotPlater) | RichSteini | Options panel spell-filter dialog code adapted (MIT) |
| [SexyMap](https://github.com/funkydude/SexyMap) | funkydude | Minimap border presets and rotation helper, used with permission |
| [GearScore / GearScoreLite](https://www.wowinterface.com/downloads/info14865-GearScoreLite.html) | Mirrikat45 | Character panel gear score formula |
| [BankStack](https://github.com/kemayo/wow-bankstack) | kemayo | Inspiration for the bag sort |
| [UnitFrameLayers](https://github.com/RomanSpector/UnitFrameLayers) | RomanSpector | Inspiration for the heal/absorb overlays; layer textures obtained via it (Blizzard art) |
| [SnowfallKeyPress](https://www.wowinterface.com/downloads/info15078-SnowfallKeyPress.html) | Dayn | Inspiration for casting on key down |
| [oGlow](https://github.com/haste) | haste | Item quality border concept |
| [ElvUI-WotLK](https://github.com/ElvUI-WotLK/) | ElvUI team | Pattern reference: load-on-demand options, slash commands, combat queue |
| [Quartz](https://github.com/Nevcairiel/Quartz) | Hendrik Leppkes | Latency indicator concept |

</details>

<details>
<summary><b>Upstream Contributors (20)</b></summary>

| Contributor | Name | Contribution |
|---|---|---|
| [PentSec](https://github.com/PentSec) | PentSec | Collaborator: Bagster rework, low HP alert and level-up modules, UI language override, version check, chat copy and pet pane fixes; original drafts of the loot skin, world map, spellbook, talents and merchant modules and the portrait-off unit frames; the spellbook artwork |
| [dadec666](https://github.com/dadec666) | dadec666 | Addon manager, square minimap style, flight map and mail skins |
| [tje3d](https://github.com/tje3d) | Moein Porkamel | Auto repair and sell junk, auto greed/disenchant, auto accept invites, minimap farm mode, tooltip cursor offsets, global cooldown indicator |
| [Andyk10](https://github.com/Andyk10) | Andyk | Spell IDs and per-character item counts in tooltips, equipped repair cost, automatic item comparison, loot window auto-hide, alt gold and channel tick fixes |
| [sorcerer-merlin](https://github.com/sorcerer-merlin) | Sorcerer Merlin | Auto-loot rows in the loot window, minimap addon button distance, minimap editor clamp fix |
| [manatactical](https://github.com/manatactical) | Manatactical | Only-target nameplate filter |
| [CrimsonHollow](https://github.com/CrimsonHollow) | CrimsonHollow | Fat Health Bar contribution |
| [RovBot](https://github.com/RovxBot) | RovBot | Action bar grid/preset system |
| [Marrow](https://github.com/MarrowB83) | Marrow (Pexie) | Micro menu, cast bar and unit frame contributions |
| [Andrew Kawula](https://github.com/akawula) | Andrew Kawula | Capture bar positioning fix |
| [WYPanda](https://github.com/1825679767) | WYPanda | Chinese localization; minimap addon-button collector, LFG and party glow fixes |
| [Štefan](https://github.com/Stefan2102) | Štefan | Default profile for new characters, chat link tooltips, nameplate fixes |
| [yetanotherneuron](https://github.com/yetanotherneuron) | yetanotherneuron (yan) | Player buff layout options and aura source tooltips; nameplate name fix |
| [ZephZae](https://github.com/thezephyrsong) | ZephZae | AbsorbsMonitor zone and scaling fixes, collections micro button; reference for bank stacking |
| [WillScarlettOhara](https://github.com/WillScarlettOhara) | WillScarlettOhara | Cast bar event matching fixes |
| [Ambitosis](https://github.com/Ambitosis) | Ambitosis | Questie compatibility fix |
| [5Buttons](https://github.com/5Buttons) | 5Buttons | Atlas system restructure |
| [Chill Guy](https://github.com/Chill-Guy-Hub) | Chill Guy | Always-hidden option for the micro menu and bag bar |
| [Raz0r](https://github.com/Raz0r1337) | Raz0r (St0ny) | German localization |
| [nadugi](https://github.com/nadugi) | nadugi | Korean localization |

</details>

---

## 📜 License

DragonUI's own code is released under the [MIT License](LICENSE). Bundled libraries, fonts and code adapted from other projects keep their own licenses, and the SexyMap border presets are included with their author's permission — see [`THIRD_PARTY_NOTICES.md`](DragonUI/THIRD_PARTY_NOTICES.md) and [`LICENSES/`](DragonUI/LICENSES/) (both ship inside the `DragonUI/` addon folder). World of Warcraft game artwork included in the addon (most textures under `DragonUI/Textures/`) is © Blizzard Entertainment, is not covered by the MIT License, and is included only for use with the game.

## 📎 Disclaimer

DragonUI is a free, fan-made addon. No content is sold and no in-game advantages are provided. Donations are entirely voluntary. Not affiliated with or endorsed by Blizzard Entertainment.
