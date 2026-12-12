--!strict
-- Nuagio : accès aux RemoteEvents (créés par le serveur au démarrage).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES = {
	"LobbyRequest", -- client -> serveur : quick / create / join / leave / addBot / removeBot / start
	"LobbyUpdate", -- serveur -> client : liste des tables et table actuelle
	"GameAction", -- client -> serveur : actions de jeu
	"GameUpdate", -- serveur -> client : état de la partie (vue filtrée) + événements
	"Notify", -- serveur -> client : petit message (erreur, info)
	"Profile", -- serveur -> client : profil (points de classement, dos de cartes)
	"Leaderboard", -- serveur -> client : top 10 du mode classé
	"Feedback", -- serveur -> client (admin) : liste des idées et bugs
	"Emote", -- serveur -> client : émote d'un joueur de la table
	"Invite", -- serveur -> client : invitation d'un joueur du serveur à rejoindre sa table
}

local Remotes = {}

function Remotes.get(): { [string]: RemoteEvent }
	local folder: Instance
	if RunService:IsServer() then
		local existing = ReplicatedStorage:FindFirstChild("NuagioRemotes")
		if existing then
			folder = existing
		else
			folder = Instance.new("Folder")
			folder.Name = "NuagioRemotes"
			folder.Parent = ReplicatedStorage
		end
		for _, name in NAMES do
			if not folder:FindFirstChild(name) then
				local remote = Instance.new("RemoteEvent")
				remote.Name = name
				remote.Parent = folder
			end
		end
	else
		folder = ReplicatedStorage:WaitForChild("NuagioRemotes")
	end
	local result = {}
	for _, name in NAMES do
		result[name] = folder:WaitForChild(name) :: RemoteEvent
	end
	return result
end

return Remotes
