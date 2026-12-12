--!strict
-- Nuagio : idées et signalements de bugs envoyés par les joueurs.
-- Les messages sont filtrés par Roblox (TextService), limités (anti-spam)
-- et sauvegardés dans un DataStore. Seuls les administrateurs peuvent les lire.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local FeedbackStore = {}

export type Entry = {
	id: string,
	kind: string, -- "idee" | "bug"
	text: string,
	userId: number,
	name: string,
	time: number,
	done: boolean,
}

local STORE_NAME = "NuagioFeedback_v1"
local KEY = "messages"
local MAX_ENTRIES = 300
local MAX_LENGTH = 500
local COOLDOWN = 60 -- secondes entre deux envois d'un même joueur
local MAX_PER_SESSION = 10

local store: DataStore? = nil
local memory: { Entry } = {} -- utilisé si les DataStores sont indisponibles
local lastSent: { [number]: number } = {}
local sentCount: { [number]: number } = {}

function FeedbackStore.init()
	local ok = pcall(function()
		store = DataStoreService:GetDataStore(STORE_NAME)
	end)
	if not ok then
		store = nil
	end
end

-- Administrateur : le créateur du jeu, les identifiants de Config.ADMIN_USER_IDS,
-- et toute personne qui teste dans Roblox Studio.
function FeedbackStore.isAdmin(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId then
		return true
	end
	return table.find(Config.ADMIN_USER_IDS, player.UserId) ~= nil
end

local function filter(text: string, userId: number): (boolean, string)
	local ok, result = pcall(function()
		local filtered = TextService:FilterStringAsync(text, userId)
		return filtered:GetNonChatStringForBroadcastAsync()
	end)
	if ok then
		return true, result
	end
	if RunService:IsStudio() then
		-- Le filtre peut échouer dans Studio : on garde le texte tel quel pour tester.
		return true, text
	end
	return false, tostring(result)
end

local function update(transform: ({ Entry }) -> { Entry }): boolean
	if store then
		local s = store :: DataStore
		local ok, err = pcall(function()
			s:UpdateAsync(KEY, function(old: any)
				local list = if type(old) == "table" then old else {}
				return transform(list)
			end)
		end)
		if ok then
			return true
		end
		warn("[Nuagio] Sauvegarde des avis impossible, on garde en mémoire :", err)
		store = nil
	end
	memory = transform(memory)
	return true
end

-- Envoi d'un avis. Renvoie (ok, message pour le joueur).
function FeedbackStore.submit(player: Player, kind: any, text: any): (boolean, string)
	if kind ~= "idee" and kind ~= "bug" then
		return false, "Choisis « Idée » ou « Bug »."
	end
	if type(text) ~= "string" then
		return false, "Message invalide."
	end
	local trimmed = string.gsub(text, "^%s+", "")
	trimmed = string.gsub(trimmed, "%s+$", "")
	if utf8.len(trimmed) == nil or #trimmed < 10 then
		return false, "Écris au moins quelques mots (10 caractères minimum)."
	end
	if (utf8.len(trimmed) :: number) > MAX_LENGTH then
		return false, "Message trop long (" .. MAX_LENGTH .. " caractères maximum)."
	end
	local now = os.time()
	local last = lastSent[player.UserId]
	if last and now - last < COOLDOWN then
		return false, "Attends " .. (COOLDOWN - (now - last)) .. " s avant d'envoyer un autre message."
	end
	if (sentCount[player.UserId] or 0) >= MAX_PER_SESSION then
		return false, "Merci ! Tu as déjà envoyé beaucoup de messages : reviens plus tard."
	end

	local okFilter, filtered = filter(trimmed, player.UserId)
	if not okFilter then
		return false, "Impossible de vérifier ton message pour l'instant, réessaie plus tard."
	end

	lastSent[player.UserId] = now
	sentCount[player.UserId] = (sentCount[player.UserId] or 0) + 1
	local entry: Entry = {
		id = tostring(now) .. "-" .. tostring(player.UserId) .. "-" .. tostring(math.random(1000, 9999)),
		kind = kind,
		text = filtered,
		userId = player.UserId,
		name = player.Name,
		time = now,
		done = false,
	}
	task.spawn(update, function(list)
		table.insert(list, 1, entry)
		while #list > MAX_ENTRIES do
			table.remove(list)
		end
		return list
	end)
	return true, if kind == "bug" then "Merci ! Ton signalement de bug a été envoyé." else "Merci ! Ton idée a été envoyée."
end

function FeedbackStore.list(): { Entry }
	if store then
		local s = store :: DataStore
		local ok, result = pcall(function()
			return s:GetAsync(KEY)
		end)
		if ok then
			return if type(result) == "table" then result else {}
		end
		warn("[Nuagio] Lecture des avis impossible :", result)
	end
	return memory
end

function FeedbackStore.setDone(id: any, done: any)
	if type(id) ~= "string" or type(done) ~= "boolean" then
		return
	end
	update(function(list)
		for _, entry in list do
			if entry.id == id then
				entry.done = done
			end
		end
		return list
	end)
end

function FeedbackStore.remove(id: any)
	if type(id) ~= "string" then
		return
	end
	update(function(list)
		for i = #list, 1, -1 do
			if list[i].id == id then
				table.remove(list, i)
			end
		end
		return list
	end)
end

Players.PlayerRemoving:Connect(function(player)
	lastSent[player.UserId] = nil
end)

return FeedbackStore
