--!strict
-- Pieces of the Roblox engine that Lune's `roblox` library leaves out, for specs running
-- inside Lune.
--
-- The rule for everything here: a spec that passes in Lune is never rechecked in Studio,
-- while one that fails is. So a missing API is safe and a plausible-but-wrong one is not.
-- Only add behaviour that can be reproduced exactly from the data model (plain values,
-- containers, bookkeeping). Physics, rendering, layout and input stay missing on purpose:
-- they error here and the spec falls back to the real engine.

local DateTime = require("@lune/datetime")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local Enum = (roblox :: any).Enum

-- Datatypes are plain tables here; typeof() below reports their Roblox name.
local function datatype(name: string, methods: { [string]: any }?): any
	return { __type = name, __index = methods or {} }
end

local function typeofRoblox(value: any): string
	if type(value) == "table" then
		local meta = getmetatable(value)
		if type(meta) == "table" and type(meta.__type) == "string" then
			return meta.__type
		end
	end
	return typeof(value)
end

-- TweenInfo: read-only, compared by value like in Roblox.
local tweenInfoMeta = datatype("TweenInfo")
tweenInfoMeta.__newindex = function(_, key)
	error(`{key} cannot be assigned to`, 2)
end
tweenInfoMeta.__eq = function(a, b)
	for _, key in { "Time", "EasingStyle", "EasingDirection", "RepeatCount", "Reverses", "DelayTime" } do
		if a[key] ~= b[key] then
			return false
		end
	end
	return true
end
local TweenInfo = {
	new = function(time: number?, style: any, direction: any, repeatCount: number?, reverses: boolean?, delayTime: number?)
		-- Fields live on the metatable-less inner table so __newindex guards every write.
		local fields = {
			Time = time or 1,
			EasingStyle = style or Enum.EasingStyle.Quad,
			EasingDirection = direction or Enum.EasingDirection.Out,
			RepeatCount = repeatCount or 0,
			Reverses = reverses or false,
			DelayTime = delayTime or 0,
		}
		return setmetatable({}, {
			__type = "TweenInfo",
			__index = fields,
			__newindex = tweenInfoMeta.__newindex,
			__eq = tweenInfoMeta.__eq,
		})
	end,
}

-- RaycastParams / OverlapParams: only the containers. The queries that take them
-- (Raycast, GetPartBoundsInBox, ...) need the physics engine and stay missing.
local function filterParams(name: string, extra: { [string]: any })
	local meta = datatype(name, {
		AddToFilter = function(self: any, instances: any)
			local list = table.clone(self.FilterDescendantsInstances)
			if type(instances) == "table" then
				table.move(instances, 1, #instances, #list + 1, list)
			else
				table.insert(list, instances)
			end
			self.FilterDescendantsInstances = list
		end,
	})
	return {
		new = function()
			local params = {
				FilterDescendantsInstances = {},
				FilterType = Enum.RaycastFilterType.Exclude,
				CollisionGroup = "Default",
				RespectCanCollide = false,
				BruteForceAllSlow = false,
			}
			for key, value in extra do
				params[key] = value
			end
			return setmetatable(params, meta)
		end,
	}
end

-- Random: same ranges and determinism as Roblox's, but not the same numbers for a seed.
-- A spec that asserts exact seeded values fails here and is decided by the real engine.
local randomMeta = datatype("Random")
local function nextFloat(self: any): number
	-- xorshift32
	local x = self.state
	x = bit32.bxor(x, bit32.lshift(x, 13))
	x = bit32.bxor(x, bit32.rshift(x, 17))
	x = bit32.bxor(x, bit32.lshift(x, 5))
	self.state = x
	return x / 4294967296
end
randomMeta.__index = {
	NextNumber = function(self: any, min: number?, max: number?): number
		local low, high = min or 0, max or 1
		return low + nextFloat(self) * (high - low)
	end,
	NextInteger = function(self: any, min: number, max: number): number
		if type(min) ~= "number" or type(max) ~= "number" then
			error("Argument 1 missing or nil", 2)
		end
		return min + math.floor(nextFloat(self) * (max - min + 1))
	end,
	NextUnitVector = function(self: any): any
		local z = nextFloat(self) * 2 - 1
		local angle = nextFloat(self) * 2 * math.pi
		local r = math.sqrt(1 - z * z)
		return (roblox :: any).Vector3.new(r * math.cos(angle), r * math.sin(angle), z)
	end,
	Shuffle = function(self: any, list: { any })
		for i = #list, 2, -1 do
			local j = 1 + math.floor(nextFloat(self) * i)
			list[i], list[j] = list[j], list[i]
		end
	end,
	Clone = function(self: any): any
		return setmetatable({ state = self.state }, randomMeta)
	end,
}
local Random = {
	new = function(seed: number?): any
		local state = bit32.bxor(math.floor(seed or os.clock() * 1e6) % 4294967296, 0x9E3779B9)
		return setmetatable({ state = if state == 0 then 1 else state }, randomMeta)
	end,
}

-- Properties Lune knows about but has no default for: reading them errors until set.
-- Only values that never depend on anything else belong here (Position follows CFrame,
-- so it is not listed).
local DEFAULTS: { [string]: { [string]: any } } = {
	Humanoid = { Health = 100 },
}

local Instance = table.clone((roblox :: any).Instance)
Instance.new = function(className: string, parent: any): any
	local instance = (roblox :: any).Instance.new(className)
	local defaults = DEFAULTS[className]
	if defaults then
		for property, value in defaults do
			instance[property] = value
		end
	end
	if parent then
		instance.Parent = parent -- Lune's own Instance.new ignores this argument
	end
	return instance
end

-- Methods with no dependence on physics, rendering or the network. `realm` says whether
-- the calling thread is acting as the server or the client.
local function implementMethods(realm: () -> string)
	local implement = roblox.implementMethod

	-- A place opened from a local file has no DataStores: the real engine throws these
	-- from GetDataStore, which is what libraries like ProfileStore look for before
	-- switching to their in-memory mode.
	for _, method in { "GetDataStore", "GetGlobalDataStore", "GetOrderedDataStore" } do
		implement("DataStoreService", method, function()
			error(
				if realm() == "client"
					then "DataStore can't be accessed from client"
					else "You must publish this place to the web to access DataStore.",
				0 -- engine errors carry no script position
			)
		end)
	end
	implement("DataStoreOptions", "SetExperimentalFeatures", function() end)

	implement("Debris", "AddItem", function(_, item: any, lifetime: number?)
		task.delay(lifetime or 10, pcall, item.Destroy, item) -- already destroyed is fine
	end)

	implement("HttpService", "GenerateGUID", function(_, wrapInCurlyBraces: boolean?)
		local guid = string.gsub("xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx", "[xy]", function(c)
			return string.format("%x", if c == "x" then math.random(0, 15) else math.random(8, 11))
		end)
		return if wrapInCurlyBraces == false then guid else `\{{guid}}`
	end)

	implement("Workspace", "GetServerTimeNow", function()
		return DateTime.now().unixTimestampMillis / 1000
	end)

	-- Emitting particles changes nothing a script can read back.
	implement("ParticleEmitter", "Emit", function() end)
	implement("ParticleEmitter", "Clear", function() end)

	implement("Keyframe", "AddMarker", function(self: any, marker: any)
		marker.Parent = self
	end)
	implement("Keyframe", "RemoveMarker", function(_, marker: any)
		marker.Parent = nil
	end)
	implement("Keyframe", "GetMarkers", function(self: any)
		local markers = {}
		for _, child in self:GetChildren() do
			if child:IsA("KeyframeMarker") then
				table.insert(markers, child)
			end
		end
		return markers
	end)

	-- In a play session this is false on the server and true on a client that has joined.
	implement("DataModel", "IsLoaded", function()
		return realm() == "client"
	end)
	-- Callbacks only run when a server shuts down, which a test run never reaches.
	implement("DataModel", "BindToClose", function()
		if realm() == "client" then
			error("BindToClose can only be called on the server.", 0)
		end
	end)
end

return function(game: any, realm: () -> string): { [string]: any }
	implementMethods(realm)
	-- What a place opened from a local file reports, which is how the Studio run sees it.
	game.PlaceId = 0
	game.GameId = 0
	game.JobId = ""
	game.CreatorId = 0
	game.PlaceVersion = 0
	game.PrivateServerId = ""
	game.PrivateServerOwnerId = 0

	return {
		Instance = Instance,
		TweenInfo = TweenInfo,
		Random = Random,
		RaycastParams = filterParams("RaycastParams", { IgnoreWater = false }),
		OverlapParams = filterParams("OverlapParams", { MaxParts = 0 }),
		typeof = typeofRoblox,
	}
end
