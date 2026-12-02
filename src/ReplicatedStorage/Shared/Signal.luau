-- Signal
-- A tiny event object for our own modules (like a RemoteEvent, but inside
-- one side only). One service fires it, any number of others listen.
--
--   local MapLoaded = Signal.new()
--   local connection = MapLoaded:Connect(function(map) ... end)
--   MapLoaded:Fire(map)
--   connection:Disconnect()

local Signal = {}
Signal.__index = Signal

function Signal.new()
	return setmetatable({ Handlers = {} }, Signal)
end

function Signal:Connect(handler)
	local entry = { Handler = handler, Connected = true }
	table.insert(self.Handlers, entry)
	local handlers = self.Handlers
	return {
		Disconnect = function()
			entry.Connected = false
			local index = table.find(handlers, entry)
			if index then
				table.remove(handlers, index)
			end
		end,
	}
end

-- Calls every handler in its own thread, so one slow or broken handler
-- cannot stop the others.
function Signal:Fire(...)
	for _, entry in ipairs(table.clone(self.Handlers)) do
		if entry.Connected then
			task.spawn(entry.Handler, ...)
		end
	end
end

return Signal
