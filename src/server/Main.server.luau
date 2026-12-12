--!strict
-- Nuagio : point d'entrée du serveur.

local Remotes = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Remotes"))
local RoomManager = require(script.Parent:WaitForChild("RoomManager"))
local World = require(script.Parent:WaitForChild("World"))

World.build()
RoomManager.init(Remotes.get())

print("[Nuagio] Serveur prêt.")
