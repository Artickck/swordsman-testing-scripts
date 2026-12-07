# RPG Content Editor (Studio plugin)

Dockable Studio window (toolbar **RPG Content > Content Editor**) for world content of Swordsman Testing:
World & Zones, Enemy Spawns, Encounters, Loot Tables, Enemy Levels, NPCs, Dialogue, Quests, Validation.

It edits the game's existing data only:
- Config modules in `ReplicatedStorage.Shared.Config` (LootConfig, QuestConfig, DialogueConfig, NPCConfig,
  EnemyConfig, EnemyLevelConfig) by surgical source patches. Every write is re-loaded and compared with the
  expected data before it is applied, backed up to `ServerStorage.Backups.ContentEditor_<date>`, and undoable.
- Workspace content the services read (Encounter folders and their spawn points, zone parts, NPCSpawn markers,
  checkpoints). Backups of those strip CollectionService tags (kept in attribute `EditorTags`).

Viewport markers are adornments in CoreGui (never saved or published). No DataStore access, no publishing.

Build: `python3 build.py src rbxmx RPGContentEditor.rbxmx`, copy to `%LOCALAPPDATA%\Roblox\Plugins`.

## Developing without restarting Studio
Studio only reads local plugins at startup. The loader (`src/init.server.luau`) runs the `Editor` folder, or
`ServerStorage.RPGContentEditorDev` when that exists, and exposes `CoreGui.RPGContentEditorTest` (BindableFunction):
`export` (copy Editor to ServerStorage.RPGContentEditorDev), `reload`, `compile`, `unexport`, `patchtest`,
`writetest`, `validate`, `open(tab, id)`, `status`, `run(fn)`. Edit the dev copy, `reload`, then copy the changes
back into `src/Editor` and `unexport` before saving the place.


## Story Stages tab (stage manager)

Lists every StoryConfig stage with what moves players into it: TriggerConfig triggers with a `SetStoryStage` action (quest completed, checkpoint/place discovered, zone entered/left, NPC talk, object used, encounter cleared, scene finished) and dialogue choices with `SetStoryStage`. It also shows AutoStart, stage rules, `Requires`, and every quest/dialogue/NPC/world state/gate/trigger condition that tests the stage. "Add a way into this stage" writes a one-action trigger to `TriggerConfig.Triggers` through `Store.write` (backed up, undoable); "Remove" deletes such a trigger. Stage definitions stay in StoryConfig (ids are saved in player profiles). The Validation tab warns about stages with no way in and errors on triggers naming unknown stages or quests. Dialogue's action picker gains "Set story stage".
