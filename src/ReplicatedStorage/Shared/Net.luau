local remotes = game:GetService("ReplicatedStorage"):WaitForChild("Remotes")

return {
	Action = remotes:WaitForChild("CombatAction"), -- client -> server: (actionName, payload)
	Event = remotes:WaitForChild("CombatEvent"), -- server -> clients, reliable gameplay events
	Cue = remotes:WaitForChild("FxCue"), -- server -> clients, unreliable cosmetic cues
}
