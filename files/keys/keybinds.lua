if savedata.options.bindings.utilitools == nil then savedata.options.bindings.utilitools = {} end

local gameKeys = savedata.options.bindings
local keybinds = {}
local categories = {}
for category, data in pairs(gameKeys) do
	for keyId, _ in pairs(data) do
		if keyId:sub(1, #"utilitools_") ~= "utilitools_" then
			categories[keyId] = category
		end
	end
end

local function saveControls()
	if keybinds.register then keybinds.register.registered = false end
	sdfunc.save()
	updateControls()
	utilitools.config.save(mod)
end

local keys

if savedata.utilitools and savedata.utilitools.bindings then
	mod.config.bindings = savedata.utilitools.bindings
	savedata.utilitools = nil
	saveControls()
	modlog(mod, "keybinds: Moving modded keybinds from main.sav to mod configs")
end

keys = mod.config.bindings or {}


keybinds = {
	raw = {},
	mod = {
		lastPressed = false,
		keyBindsPressed = {},
		held = {}
	},
	register = { registered = false },
	listening = {
		listening = false,
		finished = false,
		category = "",
		keyId = "",
		keysPressed = {}
	},
	text = {
		replace = {
			["key:escape"] = "Esc",
			["key:+"] = "Plus",
			["key:-"] = "Minus",
			["key:."] = "Period",
			["key:,"] = "Comma",
			["key:/"] = "Slash",
			["key:return"] = "Enter",
			["bind:mouse1"] = "LMB",
			["bind:mouse2"] = "RMB",
			["bind:mouse3"] = "MMB"
		}
	},
	ready = false
}

function keybinds.loaded(mod, file, reload)
	if reload then
		modlog(mod, "keybinds.loaded: reloaded keybinds")
		keybinds.ready = true
	end
end

function keybinds.raw.getKeys(category)
	return assert(gameKeys[category], "keybinds.raw.getKeys: no category: " .. tostring(category))
end
function keybinds.raw.getKeybinds(category, keyId)
	return assert(keybinds.raw.getKeys(category)[keyId], "keybinds.raw.getKeys: no key: " .. tostring(category) .. " " .. tostring(keyId))
end

function keybinds.raw.setKey(category, keyId, binds, dontSave)
	keybinds.raw.getKeys(category)[keyId] = binds
	if not dontSave then saveControls() end
end

function keybinds.raw.addKeybind(category, keyId, bind, dontSave)
	if keybinds.raw.getKeys(category)[keyId] == nil then keybinds.raw.getKeys(category)[keyId] = {} end
	if not helpers.hasValue(keybinds.raw.getKeybinds(category, keyId), bind) then
		table.insert(keybinds.raw.getKeybinds(category, keyId), bind)
	end
	if not dontSave then saveControls() end
end
function keybinds.raw.removeKeybind(category, keyId, bind, dontSave)
	local keyBindings = keybinds.raw.getKeybinds(category, keyId)
	for i = #keyBindings, 1, -1 do if keyBindings[i] == bind then table.remove(keyBindings, i) end end
	if not dontSave then saveControls() end
end



function keybinds.mod.getCategory(mod) return "utilitools_" .. mod.id end
function keybinds.mod.getId(mod, keyId) return mod.id .. "_" .. keyId end

function keybinds.mod.getKeys(mod)
	return assert(keys[keybinds.mod.getCategory(mod)], "keybinds.mod.getKeys: no category: " .. tostring(mod))
end
function keybinds.mod.getKeybinds(mod, keyId)
	return assert(keybinds.mod.getKeys(mod)[keybinds.mod.getId(mod, keyId)], "keybinds.mod.getKeybinds: no key: " .. tostring(mod) .. " " .. tostring(keyId))
end

function keybinds.mod.sameKeybind(mod, keyId, bind, multiple)
	local matches = {}
	local binds = keybinds.mod.getKeybinds(mod, keyId)
	for i = #binds, 1, -1 do
		local v = binds[i]
		local same = true
		for k, _ in pairs(v[1]) do
			if bind[1][k] == nil then same = false break end
		end
		for k, _ in pairs(bind[1]) do
			if v[1][k] == nil then same = false break end
		end
		if same and v[2] == bind[2] then table.insert(matches, i) if not multiple then break end end
	end
	return #matches > 0 and matches or nil
end
function keybinds.mod.addKeybind(mod, keyId, bind, dontSave)
	if not keybinds.mod.sameKeybind(mod, keyId, bind, false) then table.insert(keybinds.mod.getKeybinds(mod, keyId), bind) end

	for k, _ in pairs(bind[1]) do
		keybinds.raw.setKey("utilitools", "utilitools_" .. k, { k }, true)
	end
	keybinds.raw.setKey("utilitools", "utilitools_" .. bind[2], { bind[2] }, true)

	if not dontSave then saveControls() end
end
function keybinds.mod.removeKeybind(mod, keyId, bind, dontSave)
	local matches = keybinds.mod.sameKeybind(mod, keyId, bind, true)
	if matches then
		for _, i in ipairs(matches) do
			table.remove(keybinds.mod.getKeybinds(mod, keyId), i)
		end
		if not dontSave then saveControls() end
	end
end

function keybinds.mod.singleKeyPressed(key, hold)
	if keybinds.isBind(key) then
		key = keybinds.bindIdToName(key)
	else
		key = "utilitools_" .. key
	end
	if not controltable[key] then modlog(mod, "keybinds.mod.singleKeyPressed: key doesnt exist", key, hold, keybinds.ready) return false end
	if hold then
		return maininput:down(key)
	else
		return maininput:pressed(key)
	end
end
function keybinds.mod.pressed(mod, keyId, hold, getKeys)
	for _, v in ipairs(keybinds.mod.getKeybinds(mod, keyId)) do
		local holding = true
		for k, _ in pairs(v[1]) do
			if not keybinds.mod.singleKeyPressed(k, true) then
				holding = false
				break
			end
			if getKeys then getKeys[k] = true end
		end
		if holding and keybinds.mod.singleKeyPressed(v[2], hold) then
			if getKeys then getKeys[v[2]] = true end
			return true, utilitools.table.tableAmount(v[1])
		end
	end
	return false, 0
end

function keybinds.mod.checkBindsStart()
	keybinds.mod.keyBindsPressed = {}
	keybinds.mod.held = {}
end
function keybinds.mod.checkBinds(mod, binds)
	if type(binds) ~= "table" then return end
	if not keybinds.ready then return end
	if project.useImgui and imgui.love.GetWantCaptureKeyboard() then return end
	if keybinds.listening.listening then return end

	for key, func in pairs(binds) do
		if type(func) == "function" then
			local pressed, amount = keybinds.mod.pressed(mod, key, key == keybinds.mod.lastPressed, keybinds.mod.held)
			if pressed then
				table.insert(keybinds.mod.keyBindsPressed, key == keybinds.mod.lastPressed and 1 or #keybinds.mod.keyBindsPressed + 1, { key = key, amount = amount, func = func, mod = mod })
			end
		end
	end
end
function keybinds.mod.checkBindsEnd()
	if not keybinds.ready then return end
	if project.useImgui and imgui.love.GetWantCaptureKeyboard() then return end
	if keybinds.listening.listening then return end

	if #keybinds.mod.keyBindsPressed == 0 then keybinds.mod.lastPressed = false return end
	if keybinds.mod.keyBindsPressed[1] and keybinds.mod.keyBindsPressed[1].key == keybinds.mod.lastPressed then return end

	local highest = keybinds.mod.keyBindsPressed[1]
	for i, keybind in ipairs(keybinds.mod.keyBindsPressed) do
		if i ~= 1 then
			if keybind.amount > highest.amount then
				highest = keybind
			elseif keybind.amount < highest.amount then
				-- nothing
			else
				if keybind.key > highest.key then highest = keybind end
				modlog(highest.mod, "keybinds.mod.checkBindsEnd: Key conflict.", keybind.key, "overlaps with", highest.key, "Both have", highest.amount, "held keys")
			end
		end
	end

	local culled = {}
	for keyId, _ in pairs(keybinds.mod.held) do
		local add = true
		for i = #culled, 1, -1 do
			local keyId2 = culled[i]
			if keybinds.isKey(keyId) and keybinds.isBind(keyId2) and keybinds.bindHasKey(keyId2, keyId) then table.remove(culled, i) end
			if keybinds.isBind(keyId) and keybinds.isKey(keyId2) and keybinds.bindHasKey(keyId, keyId2) then add = false break end
		end
		if add then table.insert(culled, keyId) end
	end
	local amount = utilitools.table.tableAmount(culled)
	if amount ~= highest.amount + 1 then
		-- modlog(highest.mod, "keybinds.mod.checkBindsEnd: Key failed.", highest.key, "has", highest.amount + 1, "held keys instead of", amount)
		return
	end

	highest.func()
	keybinds.mod.lastPressed = highest.key
end

function keybinds.register.newKey(mod, keyId, binds, override)
	keys[keybinds.mod.getCategory(mod)] = keys[keybinds.mod.getCategory(mod)] or {}
	if not keybinds.mod.getKeys(mod)[keybinds.mod.getId(mod, keyId)] or override then
		keybinds.mod.getKeys(mod)[keybinds.mod.getId(mod, keyId)] = helpers.copy(binds)
		keybinds.register.registered = true
	end
	binds = keybinds.mod.getKeybinds(mod, keyId)
	for check, _ in pairs({ ctrl = true, alt = true, shift = true }) do
		local i = 1
		while binds[i] do
			local bind = binds[i]
			if bind[1]["key:l" .. check] and not bind[1]["key:r" .. check] then
				local bind2 = helpers.copy(bind)
				bind2[1]["key:l" .. check] = nil
				bind2[1]["key:r" .. check] = true
				local matches = keybinds.mod.sameKeybind(mod, keyId, bind2, true)
				if matches then
					keybinds.register.registered = true
					for _, j in ipairs(matches) do
						table.remove(keybinds.mod.getKeybinds(mod, keyId), j)
					end
					bind[1]["key:l" .. check] = nil
					bind[1]["bind:" .. check] = true
					modlog(mod, "Merging", check, "of", keyId, #matches)
				end
			end
			i = i + 1
		end
	end

	local function checkKey(key)
		if controltable["utilitools_" .. key] then return end
		modlog(mod, "keybinds.register.newKey: adding utilitools key", key, keyId, override)
		keybinds.raw.setKey("utilitools", "utilitools_" .. key, { key }, true)
		keybinds.register.registered = true
	end
	for _, bind in ipairs(binds) do
		for k, _ in pairs(bind[1]) do checkKey(k) end
		checkKey(bind[2])
	end
end
function keybinds.register.finish() if keybinds.register.registered then saveControls() end keybinds.ready = true end



function keybinds.isKey(keyId) return keyId:sub(1, #"key:") == "key:" end
function keybinds.isBind(keyId) return keyId:sub(1, #"bind:") == "bind:" end
function keybinds.bindIdToName(keyId) return keybinds.isBind(keyId) and keyId:sub(#"bind:" + 1) or keyId end
function keybinds.getKeybinds(category, keyId, modded)
	if modded then
		return keybinds.mod.getKeybinds(category, keyId)
	else
		if category ~= "controltable" then
			return keybinds.raw.getKeybinds(category, keyId)
		else
			keyId = keybinds.bindIdToName(keyId)
			return assert(controltable[keyId], utilitools.string.concat("keybinds.getKeybinds: no key", category, keyId)), nil
		end
	end
end
function keybinds.bindHasKey(bindId, keyId)
	if not keybinds.isBind(bindId) or not keybinds.isKey(keyId)  then return false end
	for _, keyId2 in ipairs(keybinds.getKeybinds("controltable", keybinds.bindIdToName(bindId), false)) do if keyId == keyId2 then return true end end
	return false
end



function keybinds.listening.listen(category, keyId, modded)
	if category == "controltable" then return end

	keybinds.listening.finished = false
	keybinds.listening.listening = true
	keybinds.listening.category = category
	keybinds.listening.keyId = keyId
	keybinds.listening.keysPressed = {}

	---@diagnostic disable-next-line: duplicate-set-field
	function love.keypressed(key)
		if project.useImgui then
			imgui.love.KeyPressed(key)
		end
		if keybinds.listening.listening then
			if modded then
				keybinds.listening.keysPressed["key:" .. key] = true
			else
				keybinds.listening.finish("key:" .. key, modded)
			end
		end
	end
	---@diagnostic disable-next-line: duplicate-set-field
	function love.keyreleased(key)
		if project.useImgui then
			imgui.love.KeyReleased(key)
		end
		if modded then
			keybinds.listening.finish("key:" .. key, modded)
		end
	end
end
function keybinds.listening.finish(bind, modded)
	if not keybinds.listening.listening then return end
	local justPressed
	if modded then
		if not keybinds.listening.keysPressed[bind] then return end

		keybinds.listening.keysPressed[bind] = nil
		local formattedKey = { keybinds.listening.keysPressed, bind }
		keybinds.mod.addKeybind(keybinds.listening.category, keybinds.listening.keyId, formattedKey)
		justPressed = keybinds.mod.pressed(keybinds.listening.category, keybinds.listening.keyId, false)
	else
		local bindName = bind
		if keybinds.isBind(bindName) then
			bindName = keybinds.bindIdToName(bindName)
		end
		keybinds.raw.addKeybind(keybinds.listening.category, keybinds.listening.keyId, bindName)
		justPressed = utilitools.keybinds.mod.singleKeyPressed(bind, false)
	end
	-- need to prevent bug where setting the keybind will press the keybind, not good, will have to make a better hackyfix later
	keybinds.listening.finished = true
	if not justPressed then
		keybinds.listening.listening = false
		if utilitools.prompts.listening then utilitools.prompts.close() end
	end
end
function keybinds.listening.stop() keybinds.listening.listening = false keybinds.listening.keysPressed = {} end



function keybinds.text.keyLabel(keyId, dontZoom)
	if keybinds.text.replace[keyId] then
		return keybinds.text.replace[keyId]
	elseif keybinds.isKey(keyId) then
		return utilitools.string.capitalise(keyId:sub(#"key:" + 1))
	elseif keybinds.isBind(keyId) then
		local name = keybinds.bindIdToName(keyId)
		local keybind = controltable[name]
		if not dontZoom and keybind and #keybind == 1 then
			return keybinds.text.keyLabel(keybind[1], true)
		end
		if categories[name] then
			return utilitools.string.capitalise(loc.get(name))
		end
		return utilitools.string.capitalise(name)
	end
	return keyId
end
function keybinds.text.generate(category, keyId, modded, group, sum)
	if not modded and category == "controltable" and ({ ctrl = true, alt = true, shift = true })[keyId] then
		return keybinds.text.keyLabel("bind:" .. keyId)
	end
	if not modded and sum then
		return keybinds.text.keyLabel("bind:" .. keyId)
	end
	local keyLabel = ""
	local amount = 0
	for _, v in ipairs(keybinds.getKeybinds(category, keyId, modded)) do
		if keyLabel ~= "" then keyLabel = keyLabel .. " or " end
		if modded then
			local first = true
			for k, _ in pairs(v[1]) do
				keyLabel = keyLabel .. (first and "" or " + ") .. keybinds.text.keyLabel(k)
				first = false
			end
			keyLabel = keyLabel .. (first and "" or " + ") .. keybinds.text.keyLabel(v[2])
		else
			keyLabel = keyLabel .. keybinds.text.keyLabel(v)
		end
		amount = amount + 1
	end
	if group and amount > 1 then keyLabel = "(" .. keyLabel .. ")" end
	return keyLabel
end

return keybinds