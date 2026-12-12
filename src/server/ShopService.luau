--!strict
-- Nuagio : achats Robux (Developer Products) et passe de saison (Game Pass).
-- ProcessReceipt ne confirme un achat à Roblox qu'une fois l'objet sauvegardé :
-- si la sauvegarde échoue, Roblox réessaiera plus tard et le joueur ne perd rien.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Cosmetics"))
local ProfileStore = require(script.Parent:WaitForChild("ProfileStore"))

local ShopService = {}

local notify: (Player, string) -> () = function() end

local function checkPass(player: Player)
	local passId = Cosmetics.SEASON.passId
	if passId == 0 then
		return
	end
	local ok, owns = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
	end)
	if ok and owns then
		ProfileStore.setPass(player.UserId, true)
	end
end

local function processReceipt(receipt: any): Enum.ProductPurchaseDecision
	local item = Cosmetics.shopItemByProduct(receipt.ProductId)
	if not item then
		warn("[Nuagio] Produit inconnu :", receipt.ProductId)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if not player or not ProfileStore.get(receipt.PlayerId) then
		-- Le joueur n'est pas (encore) là : Roblox réessaiera à sa prochaine connexion.
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if ProfileStore.grantPurchase(receipt.PlayerId, item.id, tostring(receipt.PurchaseId)) then
		notify(player, "Merci ! « " .. Cosmetics.nameOf(item.id) .. " » est à toi. Équipe-le dans la boutique.")
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

-- À appeler quand un joueur arrive (après le chargement de son profil).
function ShopService.onPlayerReady(player: Player)
	checkPass(player)
end

-- Demande d'achat venant du client : on vérifie l'objet puis on ouvre la fenêtre Roblox.
function ShopService.prompt(player: Player, itemId: any)
	if ProfileStore.isTester(player.UserId) then
		notify(player, "Compte testeur : tous les objets sont déjà débloqués pour toi.")
		return
	end
	if itemId == "seasonPass" then
		if Cosmetics.SEASON.passId == 0 then
			notify(player, "Le passe de saison arrive bientôt !")
			return
		end
		MarketplaceService:PromptGamePassPurchase(player, Cosmetics.SEASON.passId)
		return
	end
	if type(itemId) ~= "string" then
		return
	end
	local item = Cosmetics.shopItem(itemId)
	if not item then
		return
	end
	local profile = ProfileStore.get(player.UserId)
	if profile and profile.owned[item.id] then
		notify(player, "Tu possèdes déjà cet objet.")
		return
	end
	if item.productId == 0 then
		notify(player, "Cet objet sera bientôt disponible.")
		return
	end
	MarketplaceService:PromptProductPurchase(player, item.productId)
end

function ShopService.init(notifyFn: (Player, string) -> ())
	notify = notifyFn
	MarketplaceService.ProcessReceipt = processReceipt
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
		if purchased and passId == Cosmetics.SEASON.passId and passId ~= 0 then
			ProfileStore.setPass(player.UserId, true)
			ProfileStore.refresh(player.UserId)
			notify(player, "Passe de saison premium activé ! Tes récompenses premium sont débloquées.")
		end
	end)
end

return ShopService
