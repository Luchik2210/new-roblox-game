# Rap Empire

A Roblox simulator game: start as a SoundCloud nobody, grind tracks and shows,
beef with rivals, and climb to Legend — then rebirth and do it all again with a
permanent multiplier.

**Core loop:** record tracks (studio rhythm minigame) → perform shows (crowd
hype minigame) → earn Clout + Cash → unlock higher career ranks and bigger
venues → prestige ("Go Independent Again").

## Getting started (Rojo)

This project uses [Rojo](https://rojo.space) to sync source files into Roblox
Studio.

1. **Install Rojo** (pick one):
   - With [aftman](https://github.com/LPGhatguy/aftman): `aftman install`
     (uses the pinned version in `aftman.toml`)
   - Or grab a release from https://github.com/rojo-rbx/rojo/releases
   - Also install the **Rojo plugin** in Roblox Studio (Plugins →
     Manage Plugins, or via the Rojo CLI: `rojo plugin install`)
2. **Serve the project** from the repo root:
   ```sh
   rojo serve
   ```
3. **Connect from Studio**: open a place (a Baseplate is fine), click the Rojo
   plugin toolbar button → Connect (default `localhost:34872`). The `src/`
   tree syncs live into the place.
4. **Enable DataStores for testing**: Game Settings → Security →
   *Enable Studio Access to API Services* (requires the place to be published).
   Without it, DataService falls back to throwaway in-memory data in Studio
   (progress won't save) and kicks players on live servers.
5. Press **Play** (or *Clients and Servers* with 2+ players to test collabs).

## Project structure

```
default.project.json      Rojo mapping (folders -> Roblox services)
src/
  shared/                 -> ReplicatedStorage.Shared (ModuleScripts, both sides)
    Config.lua            All balance numbers: ranks, venues, payouts, cooldowns
    RankSystem.lua        Rank thresholds + CollectionService "Rank_<n>Plus" tag checks
    Remotes.lua           Creates/fetches every RemoteEvent & RemoteFunction
    CloutService.lua      Per-player state (Clout/Cash/Rank/Tracks/Rebirths); server-only mutation
  server/                 -> ServerScriptService.Server
    Main.server.lua       Bootstrap (init order)
    DataService.lua       DataStore wrapper: retries, session locking, autosave, BindToClose
    StudioService.lua     Recording minigame validation & payout
    PerformanceService.lua Venue gating + server-side hype simulation
    RivalBeefService.lua  NPC diss battles (weighted rolls, Clout steal)
    CollabService.lua     2-4 player feature sessions, invites, split payouts
    ShopService.lua       Gamepasses/dev products (ProcessReceipt) + Cash items
    RebirthService.lua    Max-rank prestige reset
  client/                 -> StarterPlayer.StarterPlayerScripts.Client
    Main.client.lua       Client bootstrap
    UI/                   Placeholder UI (HUD, minigames, shop, popups)
```

## Security model (read before editing)

- **Server-authoritative rewards.** Clients only ever send *inputs*: raw key
  timestamps (studio), prompt ids (performance), category picks (beef), item
  keys (shop), venue ids. Scores, payouts, and currency are computed and
  validated server-side. See the header comments in each server service for
  the specific exploit each check blocks.
- **Session-locked saves.** DataService refuses to load a profile that another
  live server holds, preventing dupe/rollback exploits.
- **Purchases** are granted only via `ProcessReceipt` / re-verified gamepass
  ownership — never from client-fired events.

## TODOs to finish in Studio (things code can't see)

- **Gamepass & dev product ids**: create them on the Roblox website, then fill
  the `Id = 0` placeholders in `Config.Shop`.
- **Venue areas**: build the actual stages/doors and tag gated models with
  CollectionService tags `Rank_2Plus` … `Rank_8Plus` (use the Tag Editor).
  Server checks go through `RankSystem.CanAccess`.
- **Rival NPC models**: place rival characters in the world; wire a
  ProximityPrompt to open the Beef UI if you want world-based interaction
  (currently opened from the HUD).
- **Real art pass**: all UI is functional placeholder styling built in code
  (`src/client/UI/`), sized for desktop; replace with proper layouts,
  UICorner/UIStroke, sounds, and mobile scaling.
- Sounds/music for beats, crowd, rank-ups.

## Suggested playtest order

1. **Data**: join, check the HUD shows defaults; leave and rejoin — stats
   persist (needs Studio API access + published place).
2. **Studio minigame**: record a track, verify quality/cash/clout payouts and
   the recording cooldown.
3. **Rank-ups**: grind Clout past 100 (Local Buzz) — rank popup should fire
   exactly at the threshold.
4. **Performances**: verify locked venues are refused by the server (click a
   locked one deliberately), then clear an Open Mic and watch the payout.
5. **Beef**: fight MC Static a few times; verify win steals scale with his
   clout pool and losses cost 25 Clout, plus the rematch cooldown.
6. **Shop**: buy the Cash upgrade item; test gamepass prompts once real ids
   are in Config.
7. **Collab** (needs 2+ Studio test clients): invite flow, 30s expiry,
   decline-cancels, shared score + split payout, and the pair cooldown
   blocking an immediate second collab.
8. **Rebirth**: cheat your Clout to 200k temporarily (server console:
   `require(game.ReplicatedStorage.Shared.CloutService).AwardClout(game.Players.X, 200000)`),
   rebirth, confirm the wipe + kept RebirthCount + bigger payouts.
9. **Autosave/shutdown**: play, wait 2+ minutes, hard-stop the session, rejoin
   and confirm nothing rolled back.
