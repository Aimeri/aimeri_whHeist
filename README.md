# aimeri_whHeist — v2.0.2

Keeps the original warehouse, door, four boxes, two safes, eleven NPC guard positions,
thermite mechanic and police alerts. Players use their own ox_inventory
interface and bridge notification/progress/target providers.

## v2.0.2 — restart-safe stash cleanup

The stop handler no longer loads unloaded stashes or calls RemoveInventory
(which can trigger an awaited oxmysql save during resource unloading). It
locks the native stash registrations, clears only confirmed loaded stashes
in memory, and closes loot viewers. The full cleanup still runs during normal
startup and cooldown reset, before fresh loot is available. This preserves the
five-hour shared storage lifecycle without relying on expiring temporary
stashes. Existing configuration and Bridge v1.0.8 remain compatible.

For the first upgrade from v2.0.1, the old stop handler can still emit its
previous error once; subsequent warehouse restarts use the new handler.
Avoid restarting while a heist is in the middle of its initialization,
loot-seeding or reset database operations. Mock tests cover the normal idle
and active shutdown paths; test against your installed ox_inventory fork.

## v2.0.1 — side access for loot props

Loot target zones now enclose the outer faces of the original boxes and safes,
rather than relying on aiming through the collision mesh. Targets are expanded
on all sides, including downwards, and selection resolves overlapping ox_target
zones by the closest aimed container. Door targets, stash coordinates, access
distance, rewards, server validation and cooldown are unchanged. Bridge v1.0.8
is recommended for independent resource restarts.

If a custom MLO crate needs more coverage, use Config.Debug = true to see the
zones. Adjust Config.Loot.targetPadding (metres per side) and targetOffset
(world-axis offset). Both can be overridden on an individual container.
For exact manual placement, set targetSize to the final world-axis-aligned
dimensions and targetOffset to the desired offset from the stash coordinates.
For example, to enlarge only box_1 without changing its stash coordinates:

    targetSize = vector3(3.0, 3.0, 3.0),
    targetOffset = vector3(0.0, 0.0, -0.3),

Retaining a customized v2.0.0 config.lua works: the client uses these defaults
when the new fields are absent. Test each crate from every unobstructed side
at normal interaction distance, including the adjacent crates and elevated
box_2. Install v2.0.2 with the old warehouse stopped; restarting the warehouse
will reset the ongoing heist as before.

## Installation (Qbox / QBCore)

1. Stop/remove the old f-warehouseheist from server.cfg. Do not run both resources at the
   same warehouse. Extract this ZIP into your resources directory, keeping the folder
   name **aimeri_whHeist** exactly as supplied.
2. Use the attached **aimeri_bridge v1.0.7** or a compatible newer version. This resource
   imports the existing bridge; it does not replace or modify it.
3. Requirements: OneSync enabled; Qbox or QBCore; ox_lib, ox_inventory (with shared
   registered stashes and openInventory/swapItems hooks); ox_target or qb-target;
   and bl_ui for Untangle. Start the dispatch resource you select, if any.
   The bridge's inventory provider must be ox_inventory (auto or explicit).
   qb-inventory is deliberately not supported by this heist: the supplied bridge
   only abstracts player-item operations and this implementation needs shared,
   hook-protected stashes. Do not configure both inventories for the same player.
4. Check the item names in **server/config.lua** against your ox_inventory/data/items.lua
   and data/weapons.lua. Native ox weapon names and ammo-9 are used by default.
   The required thermite item must exist or the heist won't become available.
   Missing optional reward items are logged and excluded; missing safe cash is skipped.
   Merge ONLY missing definitions from install/ox_items_examples.lua if needed.
   Do not paste the example's return wrapper into an existing items table.
5. Keep the rest of your framework's existing start order. Example for a Qbox city:

       ensure oxmysql
       ensure ox_lib
       ensure qbx_core
       ensure ox_inventory
       ensure ox_target
       ensure bl_ui
       ensure kartik-mdt
       ensure aimeri_bridge
       ensure aimeri_whHeist

   For QBCore substitute qb-core and use your configured target/dispatch provider.
   The normal ox_inventory database setup must already be installed.
   No new heist-specific SQL or UI build is required.
6. Restart the server or start the resource. Check the console for the message
   "v2.0.2 ready" and any missing item or provider warnings. Use the test checklist below.

## Config

| File | Settings |
| --- | --- |
| config.lua | Warehouse locations, door model/coordinates, target sizes, optional prop models, NPC positions/difficulty, cooldown, loot search duration, hack settings, police count, dispatch providers |
| server/config.lua | Shared stash capacity, reward tables, chances, cash/marked bills metadata, admin reset command |

Reward weights are relative; equal weights give an equal chance. The old actual
60% weapon chance is preserved, with one random supply entry per crate and
two-times supply quantities per safe. Each safe also has a cash/marked bills
reward; the previously unused 22,000–27,500 cash range is now used. Individual
quantities are rolled at each breach rather than at resource startup. Adjust
for your economy. If your money item is named differently, change both
moneyItem and the corresponding supplies entry.

The original maps' boxes and first safe are treated as existing world props
(their original targets are preserved). Safe #2 is a local static visual created
on each nearby player's client so no duplicate networked safe can spawn. This
prop is tied to the same server stash for all clients. Add a `prop` field to
any container if it needs a visual object:

    prop = { model = 'prop_box_wood02a_pu', coords = vector4(x,y,z,heading) }

Confirm offsets and original positions in your MLO. Disable another doorlock
entry for this exact warehouse door to prevent competing scripts controlling it.
The script uses a server-published lock phase, enforced on nearby clients, and
separate server stash access checks. It does not depend on a doorlock resource.
Additional warehouses can be added to Config.Warehouses using distinct IDs and
distinct physical locations; each has independent state, loot and cooldown.

## Export-based dispatch

Config.Dispatch.providers is an array of independently enabled provider entries.
Kartik MDT is enabled by default, preserving the original CustomAlert payload;
PS Dispatch and LB Tablet are included as disabled presets, plus a custom export
example. Set enabled=false for unused providers. Enable more than one only
if you explicitly want each system to receive the same alert.

Each entry specifies side ('server' or 'client'), resource, export, and an
arguments function producing the positional export arguments. The server
decides whether and when dispatch occurs; it never accepts arbitrary coordinates
or event names from players. Client exports are called only on the initiating
player, so a disconnected player or tampered client may suppress those alerts.
Use a server-side provider for stronger reliability. Provider errors are logged
and never invalidate the heist. PS Dispatch variants differ: check your installed
release and add a matching warehouse Config.Blips entry if the version uses
codeName. LB Tablet uses its server AddDispatch export. No other dispatch script
is hard-required. Customize job labels to your server.

## Admin and validation

Server console or a bridge-authorized admin: `whheistreset docks`.
For a new warehouse substitute its configuration ID. This discards the current
loot and resets the warehouse, including a pending breach. Use with care.

Server state is the source of truth. Client targeting is convenience only.
Open and swap inventory hooks enforce active cycle, proximity, living/loaded
character, shared routing bucket, authorization following server-timed search,
and player-owned transfer destination. The addon has no reward-granting client
event. Native ox_inventory handles simultaneous transfers and item limits.
A client-side third-party minigame cannot provide cryptographic proof of
success; the server can enforce the attempt lifecycle, item consumption,
elapsed time and position but not attest bl_ui's result absolutely. Likewise
NPC AI ownership and map-door visuals are client-side; a compromised client can
tamper with local presentation. Test with the exact installed provider versions.