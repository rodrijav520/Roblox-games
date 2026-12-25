-- Badges (ModuleScript)
-- Lugar en Studio: ServerScriptService > Modules > Badges
-- Insignias de Roblox (ids en Config.Badges). Cada una se intenta una sola vez por visita.

local BadgeService = game:GetService("BadgeService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Badges = {}
local done = {} -- [player] = {[clave] = true}

function Badges.Award(player, key)
	local id = Config.Badges[key]
	local mine = done[player]
	if not mine then
		mine = {}
		done[player] = mine
	end
	if not id or id == 0 or mine[key] then
		return
	end
	mine[key] = true
	if RunService:IsStudio() then
		print("[Badges] " .. player.Name .. ": " .. key)
		return
	end
	task.spawn(function()
		local ok, err = pcall(function()
			if not BadgeService:UserHasBadgeAsync(player.UserId, id) then
				BadgeService:AwardBadge(player.UserId, id)
			end
		end)
		if not ok then
			mine[key] = nil
			warn("[Badges] " .. key .. ": " .. tostring(err))
		end
	end)
end

game:GetService("Players").PlayerRemoving:Connect(function(player)
	done[player] = nil
end)

return Badges
