--!strict
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LuneTest = require(ReplicatedStorage.LuneTest)
local expect, datastores = LuneTest.expect, LuneTest.datastores

-- datastores.use() swaps DataStoreService for in-memory stores you fill with a table and
-- read back as a table, so save/load code tests without Studio or a published place.
return {
	["loads what the table holds and saves back into it"] = function()
		local data = datastores.use({
			PlayerData = { Player_1 = { coins = 50 } },
		})
		local store = DataStoreService:GetDataStore("PlayerData")

		local profile = store:GetAsync("Player_1")
		expect(profile).toEqual({ coins = 50 })

		store:UpdateAsync("Player_1", function(old: { coins: number })
			old.coins += 10
			return old
		end)
		store:SetAsync("Player_2", { coins = 5 })
		expect(store:IncrementAsync("Visits")).toBe(1)

		expect(data.PlayerData.Player_1.coins).toBe(60)
		expect(data.PlayerData.Player_2).toEqual({ coins = 5 })
		expect(data.PlayerData.Visits).toBe(1)

		expect(store:RemoveAsync("Player_2")).toEqual({ coins = 5 })
		expect(data.PlayerData.Player_2).toBeNil()
		datastores.reset()
	end,

	["values are copies, and only plain data can be saved"] = function()
		local data = datastores.use()
		local store = DataStoreService:GetDataStore("Inventory", "season2")
		local items = { "sword" }
		store:SetAsync("Player_1", items)
		table.insert(items, "shield") -- changing the table afterwards doesn't change the save
		expect(data["Inventory/season2"].Player_1).toEqual({ "sword" })
		expect(function()
			store:SetAsync("Player_1", { part = Instance.new("Part") })
		end).toThrow("can't store")
		datastores.reset()
	end,

	["without use(), DataStores behave like an unpublished place"] = function()
		expect(function()
			DataStoreService:GetDataStore("PlayerData")
		end).toThrow("must publish")
	end,
}
