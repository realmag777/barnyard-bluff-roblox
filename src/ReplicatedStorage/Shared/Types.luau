-- Types
-- Two things live here:
--   1. Constant names (roles, kinds, round phases, remote names) so every
--      script spells them the same way. A typo like "Seker" becomes an error
--      instead of a silent bug.
--   2. Luau type descriptions of the main data shapes (Participant, Brain,
--      Ability...). They do nothing at runtime; they document the shapes and
--      let Studio's script editor warn about mistakes.

local Types = {}

-- Constants ----------------------------------------------------------------

Types.Role = {
	Seeker = "Seeker",
	Hider = "Hider",
	Spectator = "Spectator",
}

Types.Kind = {
	Player = "Player",
	Bot = "Bot",
}

Types.RoundPhase = {
	Lobby = "Lobby",
	MapVote = "MapVote",
	Hide = "Hide",
	Seek = "Seek",
	RoundEnd = "RoundEnd",
}

Types.Ability = {
	Blaster = "Blaster",
	Taunt = "Taunt",
}

-- Names of the RemoteEvents in ReplicatedStorage/Remotes.
Types.Remote = {
	-- Client -> Server: requests. The server validates every one of them.
	RequestMapVote = "RequestMapVote",
	RequestChooseDisguise = "RequestChooseDisguise",
	RequestUseAbility = "RequestUseAbility",
	-- Server -> Client: notifications for UI and effects.
	RoundStateChanged = "RoundStateChanged",
	RoleChanged = "RoleChanged",
	AbilityFeedback = "AbilityFeedback",
	RoundResults = "RoundResults",
}

-- Type descriptions --------------------------------------------------------

export type Role = "Seeker" | "Hider" | "Spectator"
export type Kind = "Player" | "Bot"
export type RoundPhase = "Lobby" | "MapVote" | "Hide" | "Seek" | "RoundEnd"

-- A Participant is anyone taking part in a round: a real player or a bot.
-- Round, role, scoring and hit logic only ever work with Participants.
export type Participant = {
	Id: string,
	DisplayName: string,
	Kind: Kind,
	Player: Player?, -- set only when Kind == "Player"
	Character: Model?,
	Role: Role?, -- nil while waiting in the lobby
	Species: string?, -- set while disguised as an animal
	Alive: boolean,
	Health: number,
	Score: number,
	BrainName: string?, -- set only for bots
}

-- Anything that has a brain: an NPC herd animal now, bots later.
-- BrainService keeps the list; ActionService acts on it.
export type Entity = {
	Id: string,
	Kind: "Herd" | "Bot",
	Model: Model,
	Humanoid: Humanoid,
	Root: BasePart,
	Species: string?,
	HerdId: string?, -- herd animals of one herd share this id
	Participant: Participant?, -- set for bots (stage 4+)
}

-- What a brain wants to do. A brain returns an Intent only when it wants
-- to change what it is doing; nil means "keep going".
export type Intent = {
	Action: "MoveTo" | "Stop" | "Jump" | "ChooseDisguise" | "UseAbility",
	Position: Vector3?,
	Species: string?,
	AbilityName: string?,
	Params: { [string]: any }?,
}

-- Something a seeker-like threat: where it is and how we know about it.
export type ThreatInfo = {
	Position: Vector3,
	Distance: number,
	Seen: boolean, -- in view cone, in range, line of sight clear
	Heard: boolean, -- footsteps within hearing radius
}

export type SoundInfo = {
	Kind: string, -- "Shot", "Taunt"
	Position: Vector3,
	Distance: number,
	Age: number, -- seconds since it happened
}

-- What an entity may legitimately know (built by PerceptionService).
export type Perception = {
	Position: Vector3,
	LookVector: Vector3,
	Speed: number,
	Role: Role?,
	Phase: RoundPhase?,
	TimeLeft: number?,
	Health: number?,
	HerdMates: { { Position: Vector3, IsMoving: boolean } },
	Threats: { ThreatInfo },
	Heard: { SoundInfo },
}

-- Every brain module returns a table with this shape.
export type Brain = {
	Tick: (self: Brain, perception: Perception, dt: number) -> Intent?,
	OnEvent: (self: Brain, event: { Name: string, [string]: any }) -> (),
	Destroy: (self: Brain) -> (),
}

-- Every ability module in ServerStorage/Abilities returns this shape.
export type AbilityDefinition = {
	Name: string,
	AllowedRoles: { Role },
	AllowedSpecies: { string }?, -- nil means any species
	AllowedPhases: { RoundPhase },
	CooldownSeconds: number,
	-- context: services an ability may use (Participants, Perception,
	-- Seekers, SendFeedback), passed in by AbilityService.
	Validate: (participant: Participant, params: { [string]: any }, context: any) -> boolean,
	Execute: (participant: Participant, params: { [string]: any }, context: any) -> (),
}

return Types
