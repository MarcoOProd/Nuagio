--!strict
-- Nuagio : point d'entrée du serveur.

local Remotes = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Remotes"))
local RoomManager = require(script.Parent:WaitForChild("RoomManager"))
local World = require(script.Parent:WaitForChild("World"))

-- Le jeu de cartes d'abord : une erreur dans le décor ne doit jamais l'empêcher de démarrer.
RoomManager.init(Remotes.get())

local ok, err: any = pcall(function()
	World.build()
end)
if not ok then
	warn("[Nuagio] Le décor n'a pas pu être construit entièrement :", err)
end

print("[Nuagio] Serveur prêt.")
