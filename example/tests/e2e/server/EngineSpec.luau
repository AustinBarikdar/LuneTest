--!strict
local Debris = game:GetService("Debris")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local expect = require(ReplicatedStorage.LuneTest).expect

-- Engine behaviour LuneTest reproduces inside Lune. Every test here must pass both in
-- Lune and in Studio (`fallback = false`): that is how the emulation is kept honest.
return {
	["a local test place has no ids"] = function()
		expect(game.PlaceId).toBe(0)
		expect(game.GameId).toBe(0)
		expect(game.JobId).toBe("")
		expect(game.CreatorId).toBe(0)
		expect(game.PlaceVersion).toBe(0)
		expect(game.PrivateServerId).toBe("")
		expect(game.PrivateServerOwnerId).toBe(0)
		game:BindToClose(function() end) -- allowed on the server
		expect(game:IsLoaded()).toBe(false) -- true only on a client
	end,

	["DataStores refuse an unpublished place"] = function()
		local DataStoreService = game:GetService("DataStoreService")
		for _, get in
			{
				function()
					return DataStoreService:GetDataStore("LuneTest")
				end,
				function()
					return DataStoreService:GetOrderedDataStore("LuneTest")
				end,
				function()
					return DataStoreService:GetGlobalDataStore()
				end,
			}
		do
			local ok, message = pcall(get)
			expect(ok).toBe(false)
			expect(tostring(message)).toBe("You must publish this place to the web to access DataStore.")
		end
	end,

	["Instance.new takes a parent and fills defaults"] = function()
		local folder = Instance.new("Folder")
		expect(Instance.new("Part", folder).Parent).toBe(folder)
		expect(Instance.new("Humanoid").Health).toBe(100)
	end,

	["TweenInfo"] = function()
		local info = TweenInfo.new()
		expect(typeof(info)).toBe("TweenInfo")
		expect(info.Time).toBe(1)
		expect(info.EasingStyle).toBe(Enum.EasingStyle.Quad)
		expect(info.EasingDirection).toBe(Enum.EasingDirection.Out)
		expect(info.RepeatCount).toBe(0)
		expect(info.Reverses).toBe(false)
		expect(info.DelayTime).toBe(0)
		expect(TweenInfo.new(2, Enum.EasingStyle.Linear) == TweenInfo.new(2, Enum.EasingStyle.Linear)).toBe(true)
		expect(TweenInfo.new(2) == TweenInfo.new(3)).toBe(false)
		expect(function()
			(info :: any).Time = 5
		end).toThrow()
	end,

	["RaycastParams and OverlapParams"] = function()
		local ray = RaycastParams.new()
		expect(typeof(ray)).toBe("RaycastParams")
		expect(ray.FilterType).toBe(Enum.RaycastFilterType.Exclude)
		expect(ray.FilterDescendantsInstances).toEqual({})
		expect(ray.IgnoreWater).toBe(false)
		expect(ray.CollisionGroup).toBe("Default")
		expect(ray.RespectCanCollide).toBe(false)
		local part = Instance.new("Part")
		ray:AddToFilter(part)
		ray:AddToFilter({ Instance.new("Part") :: Instance })
		expect(#ray.FilterDescendantsInstances).toBe(2)
		expect(ray.FilterDescendantsInstances[1]).toBe(part)

		local overlap = OverlapParams.new()
		expect(typeof(overlap)).toBe("OverlapParams")
		expect(overlap.MaxParts).toBe(0)
		expect(overlap.FilterType).toBe(Enum.RaycastFilterType.Exclude)
	end,

	["Random"] = function()
		local a, b = Random.new(42), Random.new(42)
		expect(typeof(a)).toBe("Random")
		for _ = 1, 50 do
			local n = a:NextNumber()
			expect(n).toBe(b:NextNumber())
			expect(n >= 0 and n < 1).toBe(true)
			local i = a:NextInteger(3, 5)
			expect(i).toBe(b:NextInteger(3, 5))
			expect(i >= 3 and i <= 5 and i % 1 == 0).toBe(true)
			local x = a:NextNumber(10, 20)
			b:NextNumber(10, 20)
			expect(x >= 10 and x <= 20).toBe(true)
		end
		expect(a:Clone():NextNumber()).toBe(a:NextNumber())
		expect(a:NextUnitVector().Magnitude).toBeCloseTo(1)
	end,

	-- The example place keeps the default SignalBehavior, where handlers run inside Fire.
	["BindableEvent runs handlers newest first, copies tables and drops unheard fires"] = function()
		local event = Instance.new("BindableEvent")
		event:Fire("nobody is listening")
		local got, order = {}, {}
		local first = event.Event:Connect(function(value)
			table.insert(got, value)
			table.insert(order, "first")
		end)
		event.Event:Connect(function()
			table.insert(order, "second")
		end)
		local sent = { n = 1 }
		event:Fire(sent)
		expect(order).toEqual({ "second", "first" })
		expect(#got).toBe(1)
		expect(got[1]).toEqual({ n = 1 })
		expect(got[1] == sent).toBe(false)
		first:Disconnect()
		event:Fire(sent)
		expect(order).toEqual({ "second", "first", "second" })
	end,

	["BindableFunction"] = function()
		local fn = Instance.new("BindableFunction")
		fn.OnInvoke = function(a, b)
			return a + b, "done"
		end
		expect(function()
			return (fn :: any).OnInvoke -- write-only in the real engine
		end).toThrow()
		local sum, word = fn:Invoke(2, 3)
		expect(sum).toBe(5)
		expect(word).toBe("done")
	end,

	["Debris destroys after the lifetime"] = function()
		local folder = Instance.new("Folder")
		local part = Instance.new("Part")
		part.Parent = folder
		Debris:AddItem(part, 0.05)
		local gone = Instance.new("Part")
		gone:Destroy()
		Debris:AddItem(gone, 0.05) -- must not raise when its time comes
		expect(part.Parent).toBe(folder)
		task.wait(0.3)
		expect(part.Parent).toBeNil()
	end,

	["GenerateGUID"] = function()
		local hex = string.rep("[0-9a-f]", 4)
		local pattern = `{hex}{hex}%-{hex}%-{hex}%-{hex}%-{hex}{hex}{hex}`
		expect(string.match(HttpService:GenerateGUID(false), `^{pattern}$`)).never.toBeNil()
		expect(string.match(HttpService:GenerateGUID(), `^\{{pattern}}$`)).never.toBeNil()
		expect(HttpService:GenerateGUID(false) == HttpService:GenerateGUID(false)).toBe(false)
	end,

	["Keyframe markers"] = function()
		local keyframe = Instance.new("Keyframe")
		local marker = Instance.new("KeyframeMarker")
		keyframe:AddMarker(marker)
		expect(marker.Parent).toBe(keyframe)
		expect(keyframe:GetMarkers()).toEqual({ marker })
		keyframe:RemoveMarker(marker)
		expect(marker.Parent).toBeNil()
		expect(#keyframe:GetMarkers()).toBe(0)
	end,

	["server clock and player lookup"] = function()
		expect(math.abs(workspace:GetServerTimeNow() - os.time()) < 5).toBe(true)
		expect(Players:GetPlayerFromCharacter(Instance.new("Model"))).toBeNil()
		local emitter = Instance.new("ParticleEmitter")
		emitter:Emit(5)
		emitter:Clear()
	end,
}
