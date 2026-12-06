--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local expect = require(ReplicatedStorage.LuneTest).expect

-- The simulated player gets the same containers a real one does, so this runs inside
-- Lune. Like EngineSpec, every test here must also pass in Studio.
return {
	["StarterGui is copied into PlayerGui"] = function()
		local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
		expect(playerGui:IsA("PlayerGui")).toBe(true)
		expect(playerGui:WaitForChild("Hud"):IsA("ScreenGui")).toBe(true)
	end,

	["StarterPack is copied into Backpack, not StarterGear"] = function()
		local player = Players.LocalPlayer
		expect(player:WaitForChild("Backpack"):WaitForChild("Sword"):IsA("Tool")).toBe(true)
		expect(player:WaitForChild("StarterGear"):FindFirstChild("Sword")).toBeNil()
	end,

	["the client is loaded and has no server-only APIs"] = function()
		expect(game:IsLoaded()).toBe(true)
		local okStore, storeError = pcall(function()
			return game:GetService("DataStoreService"):GetDataStore("LuneTest")
		end)
		expect(okStore).toBe(false)
		expect(tostring(storeError)).toBe("DataStore can't be accessed from client")
		local okClose, closeError = pcall(function()
			game:BindToClose(function() end)
		end)
		expect(okClose).toBe(false)
		expect(tostring(closeError)).toBe("BindToClose can only be called on the server.")
	end,
}
