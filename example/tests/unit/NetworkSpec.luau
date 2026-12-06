--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LuneTest = require(ReplicatedStorage.LuneTest)
local expect, network = LuneTest.expect, LuneTest.network

-- network simulates client <-> server remotes inside Lune, so packet flows test without Studio.
return {
	["client -> server -> client round trip"] = function()
		local remote = Instance.new("RemoteEvent")
		remote.Name = "Ping"
		remote.Parent = ReplicatedStorage

		network.server(function()
			remote.OnServerEvent:Connect(function(player, message)
				remote:FireClient(player, message .. " pong")
			end)
		end)

		local reply
		network.client(function()
			remote.OnClientEvent:Connect(function(message)
				reply = message
			end)
			remote:FireServer("ping")
		end)

		network.flush()
		expect(reply).toBe("ping pong")
		remote:Destroy()
	end,
	["handlers survive garbage collection"] = function()
		local folder = Instance.new("Folder")
		folder.Name = "GcRemotes"
		folder.Parent = ReplicatedStorage
		do -- scoped, so the spec holds no reference to the remote afterwards
			local created = Instance.new("RemoteFunction")
			created.Name = "Ask"
			created.Parent = folder
		end

		network.server(function()
			(folder :: any).Ask.OnServerInvoke = function()
				return "still here"
			end
		end)
		for i = 1, 300000 do
			local _ = { tostring(i) } -- enough garbage to make the collector run
		end
		local answer = network.client(function()
			return (folder :: any).Ask:InvokeServer()
		end)
		expect(answer).toBe("still here")
		folder:Destroy()
	end,
}
