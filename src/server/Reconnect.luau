--!strict
-- Nuagio : mémoire partagée entre serveurs pour la reconnexion.
-- Quand un joueur se déconnecte en pleine partie, on note sur quel serveur il jouait
-- (MemoryStoreService, effacé tout seul après le délai). S'il revient sur un autre
-- serveur, on le renvoie vers sa partie.

local MemoryStoreService = game:GetService("MemoryStoreService")

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))

local Reconnect = {}

local map: MemoryStoreHashMap? = nil
pcall(function()
	map = MemoryStoreService:GetHashMap("NuagioReconnect_v1")
end)

local function key(userId: number): string
	return "u" .. userId
end

-- Note la partie du joueur (en arrière-plan, sans bloquer).
function Reconnect.mark(userId: number)
	local m = map
	if not m then
		return
	end
	task.spawn(function()
		local ok, err = pcall(function()
			m:SetAsync(key(userId), game.JobId, Config.RECONNECT_TIME + 5)
		end)
		if not ok then
			warn("[Nuagio] Reconnexion : mémoire partagée indisponible :", err)
		end
	end)
end

function Reconnect.clear(userId: number)
	local m = map
	if not m then
		return
	end
	task.spawn(function()
		pcall(function()
			m:RemoveAsync(key(userId))
		end)
	end)
end

-- Serveur où le joueur a une partie en attente (nil si aucune).
function Reconnect.lookup(userId: number): string?
	local m = map
	if not m then
		return nil
	end
	local ok, value = pcall(function()
		return m:GetAsync(key(userId))
	end)
	if ok and type(value) == "string" and value ~= "" then
		return value
	end
	return nil
end

return Reconnect
