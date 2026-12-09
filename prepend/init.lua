---@diagnostic disable: duplicate-set-field
utilitools = utilitools or {}

utilitools.mods = utilitools.mods or {}

utilitools.files = utilitools.files or {}
utilitools.fileData = utilitools.fileData or {}
utilitools.fileLoaders = utilitools.fileLoaders or {}

utilitools.dependencies = utilitools.dependencies or {}
utilitools.incompatibilities = utilitools.incompatibilities or {}
utilitools.modChecks = utilitools.modChecks or { general = false, dependencies = false, incompatibilities = false }

function utilitools.context(depth, stackSize, surroundingLines, lineNumbers, dumpVars, showPatches)
	if not utilitools then return "Contexts: error: utilitools not loaded" end

	depth = depth or 3
	if mods and mods.crash_context and mods.crash_context.enabled and mods.crash_context.config.context then
		stackSize, surroundingLines = stackSize or mods.crash_context.config.stackSize, surroundingLines or mods.crash_context.config.surroundingLines
		if lineNumbers == nil then lineNumbers = mods.crash_context.config.lineNumbers end
		if dumpVars == nil then dumpVars = mods.crash_context.config.dumpVars end
		if showPatches == nil then showPatches = mods.crash_context.config.showPatches end
	else
		stackSize, surroundingLines = stackSize or 3, surroundingLines or 2
		if lineNumbers == nil then lineNumbers = true end
		if dumpVars == nil then dumpVars = true end
		if showPatches == nil then showPatches = true end
	end

	local indentSize = 8
	local function simpleString(s)
		local types = {
			number = function() return utilitools.number.round(s, 1e-3) end,
			string = function() return "'" .. s .. "'" end,
			boolean = function() return s end
		}
		if types[type(s)] then return tostring(types[type(s)]()) else return "*" .. type(s) end
	end

	local success, text = xpcall(function()
		local function getSingleContext(depth2)
			depth2 = depth2 or 1
			local info = debug.getinfo(depth2 + 3)

			local success, abort, message = true, false, "error: no message"
			if not info then
				success, abort, message = false, true, "error: invalid depth (" .. depth2 .. ")"
				return success, abort, message
			end

			local asSelf, params, locals, internals, upvalues = {}, {}, {}, {}, {}
			do -- get vars
				do -- parameters (and self), local variables, internal variables
					local i = 1
					repeat
						local name, value = debug.getlocal(depth2 + 3, i)
						if name then
							if info.namewhat == "method" and i == 1 then asSelf[1] = { name = name, value = value }
							elseif i <= info.nparams then table.insert(params, { name = name, value = value })
							elseif name:sub(1, 1) == "(" then
								table.insert(internals, { name = name, value = value })
							else
								table.insert(locals, { name = name, value = value })
							end
							i = i + 1
						end
					until not name
				end
				for i = 1, info.nups do -- upvalues
					local name, value = debug.getupvalue(info.func, i)
					table.insert(upvalues, { name = name, value = value })
				end
			end

			local fileType, file, realPath, dumped, internal, isModule
			do -- file path and type
				internal = info.currentline == -1
				local handlers = {
					["@"] = function() -- in filesystem
						if internal then return "internal file", info.short_src, nil, false, false end

						local dumpPath = utilitools.folderManager.getModsFolder() .. "/lovely/dump/" .. info.short_src
						if love.filesystem.getInfo(dumpPath) then return "dumped file", info.short_src, dumpPath, true, false end

						return "file", info.short_src, info.short_src, false, false
					end,
					["#"] = function() -- template
						if internal then return "internal template", info.source, nil, false, false end
						return "template", info.source, nil, false, false
					end,
					["="] = function() -- module
						local s = info.short_src:sub(2, -3)
						local find = s:reverse():find("\" ", nil, true)

						local parents, path, rPath = "", nil, nil
						if find then
							find = #s - find
							parents = s:sub(1, find - 1)
							path = s:sub(find + 2)

							rPath = utilitools.folderManager.getModsFolder() .. "/lovely/dump/" .. parents:gsub(" ", "/") .. "/" .. path

							--[[
								local module = _G
								for _, branch in ipairs(utilitools.string.split(parents, " ")) do module = module[branch] end
								local moduleName = path:gsub("%..+$", "")
								modlog(mod, "stuff", info.source, rPath, moduleName)
								module = module[moduleName]
								modlog(mod, "module", module)
								modlog(mod, "info", module and debug.getinfo(module))
							]]

							parents = parents .. " "
						end

						if internal then return "internal " .. parents ..  "module", path, nil, false, true end
						if rPath and love.filesystem.getInfo(rPath) then return "dumped " .. parents ..  "module", path, rPath, true, true end
						return parents .. "module", path, nil, false, true
					end
				}
				local prefix = info.source:sub(1, 1)
				local handler = handlers[prefix]
				if handler then fileType, file, realPath, dumped, isModule = handler() end

				if file and not internal then file = file .. ":" .. info.currentline end
			end

			local min, max, multiLine
			if not internal then -- get bounds
				min, max = math.max(info.currentline - surroundingLines, info.linedefined), math.min(info.currentline + surroundingLines, info.lastlinedefined)
				multiLine = max - min > 0
			end

			local inPatches, patchedLines
			if dumped and realPath and love.filesystem.getInfo(realPath) then -- get patches
				local patchPath = realPath .. ".json"
				if love.filesystem.getInfo(patchPath) then
					local patchData = dpf.loadJson(patchPath)
					local closePatches = 0

					if patchData and patchData.entries and #patchData.entries > 0 then
						local relevantPatches = nil
						local function inRegion(region, low, high) return region.start_line <= (high or low) and low <= region.end_line end
						if fileType then fileType = "patched " .. fileType end
						for _, patch in ipairs(patchData.entries) do if patch.regions then
							local added
							for _, region in ipairs(patch.regions) do
								if inRegion(region, min, max) then
									closePatches = closePatches + (multiLine and 1 or 3)
									if showPatches and closePatches <= indentSize - 0 then for i = min, max do
										patchedLines = patchedLines or {}
										patchedLines[i] = patchedLines[i] or {}
										if inRegion(region, i) then patchedLines[i][closePatches] = true end
									end end
								end
								if not added and inRegion(region, info.currentline) then
									relevantPatches = relevantPatches or {}
									added = true
									local type = patch.patch_source.patch_type
									relevantPatches[type] = relevantPatches[type] or {}
									table.insert(relevantPatches[type], patch)
								end
							end
						end end

						if relevantPatches then
							local count, total = 0, utilitools.table.tableAmount(relevantPatches)
							inPatches = ""
							local function addPatches(name)
								local t = relevantPatches[name]
								if not t then return end
								count = count + 1
								if count ~= 1 then inPatches = inPatches .. (count == total and (total >= 3 and ", and " or " and ") or ", ") end

								inPatches = inPatches .. name .. " patch"
								if #t > 1 then inPatches = inPatches .. "es" end

								local list = ""
								for i = 1, #t do
									if i ~= 1 then list = list .. (i == #t and (#t >= 3 and ", and " or " and ") or ", ") end
									list = list .. simpleString(t[i].patch_source.file)
								end
								if #t > 1 then list = "[" .. list .. "]" end

								inPatches = inPatches .. " in " .. list
							end
							addPatches("copy")
							addPatches("pattern")
						end
					end
				end
			end

			local frame
			do -- info.what
				local frames = {
					main = "main chunk",
					tail = "tail call",
					Lua = "Lua function",
					C = "C function"
				}
				frame = frames[info.what] or "unknown frame"
			end

			local func = ""
			do
				if info.name then func = func .. info.namewhat .. " " .. simpleString(info.name) end
				if asSelf[1] then func = func .. " of " .. tostring(asSelf[1].value) end
			end

			local varDump
			if realPath and love.filesystem.getInfo(realPath) then
				local dumps = {}
				local function doDumpVars(t, name)
					local length = #t
					if name == "parameters" then length = length + (info.isvararg and 1 or 0) end

					if length <= 0 then return end

					name = name:sub(1, #t == 1 and not info.isvararg and -2 or -1)

					local dump = ""
					for i, var in ipairs(t) do
						if i ~= 1 then dump = dump .. ", " end

						local text = (name == "internal variables" and tostring(var.name) or simpleString(var.name)) .. " = " .. simpleString(var.value)
						dump = dump .. text
					end
					if name == "parameters" and info.isvararg then -- for vararg functions
						if length > 1 then dump = dump .. ", " end
						dump = dump .. "..."
					end
					if #t ~= 1 or length ~= 1 then dump = "[" .. dump .. "]" end

					table.insert(dumps, name .. " " .. dump)
				end
				doDumpVars(params, "parameters")
				doDumpVars(locals, "local variables")
				doDumpVars(internals, "internal variables")
				doDumpVars(upvalues, "external local variables")

				if #dumps > 0 then
					varDump = ""
					for i, dump in ipairs(dumps) do
						if i ~= 1 then varDump = varDump .. (i == #dumps and (#dumps >= 3 and ", and " or " and ") or ", ") end
						varDump = varDump .. dump
					end
				end
			end

			local content
			do
				local shouldBeMultiLine = surroundingLines > 0
				local function getContent()
					if internal then success = false return "internal file" end
					if isModule and not dumped then success = false return "module not dumped, to see contents relaunch with launch flag `--dump-all`" end
					if not love.filesystem.getInfo(realPath) then success = false return "error: file not in filesystem" end

					local contents = love.filesystem.read(realPath)
					if type(contents) ~= "string" then success = false return "error: file (" .. realPath .. ") might have incompatible encoding" end

					local lines = {}
					for line in love.filesystem.lines(realPath) do table.insert(lines, line) end

					local contextLines = {}
					local minIndent
					for i = min, max do
						local line = lines[i]
						do
							local j = 0
							while line and line:sub(j + 1, j + 1) == "\t" do j = j + 1 end
							minIndent = minIndent and math.min(minIndent, j) or j
						end

						local prepend, prependLength, append = "", nil, ""
						local function alignPrepend()
							local prev = prependLength
							prependLength = 0
							if not prev then return end
							if prev == indentSize then return end
							prepend, prependLength = prepend .. "\t", 0
						end
						if lineNumbers then
							alignPrepend()
							prepend, prependLength = prepend .. i, #tostring(i)
						end
						if patchedLines then
							alignPrepend()
							for j = 1, #patchedLines[i] do prepend, prependLength = prepend .. (patchedLines[i][j] and "*" or " "), prependLength + 1 end
						end
						if shouldBeMultiLine then
							alignPrepend()
							if multiLine and i == info.currentline then prepend, prependLength, append = prepend .. " HERE", 5, " | HERE" end
						end
						if prependLength then prepend = prepend .. (" "):rep(indentSize - (prependLength or 0) - 2) .. "|\t" end

						table.insert(contextLines, { prepend, line, append })
					end

					local result = ""
					for _, data in ipairs(contextLines) do if data and data[2] then result = result .. "\n" .. data[1] .. data[2]:sub((minIndent or 0) + 1) .. data[3] end end
					return result
				end
				content = getContent()
			end

			message = "in " .. frame .. " of " .. (file and fileType .. " " .. file or "unknown " .. fileType)
			if func ~= "" then
				message = message .. " in " .. func
				if dumpVars and varDump then message = message .. "\nwith " .. varDump end
				if inPatches then message = message .. "\nafter " .. inPatches end
			end
			message = message .. ": " .. content

			return success, abort, message
		end

		if stackSize and stackSize > 0 then
			local contexts = {}
			for depth2 = depth, depth + stackSize - 1 do
				local _, abort, context = getSingleContext(depth2)
				if abort then break end
				table.insert(contexts, context)
			end
			if #contexts == 0 then return "No Contexts" end
			return "Contexts:\n" .. table.concat(contexts, "\n\n")
		end

		local depth2, firstError = depth, nil
		while true do
			local success, abort, context = getSingleContext(depth2)
			firstError = firstError or context
			if abort then return firstError end
			if success then return context end
			depth2 = depth2 + 1
		end
	end, print)
	return success and text or ""
end

function utilitools.try(mod, func, silent)
	return xpcall(func, function(error)
		if not silent then
			modlog(mod, debug.traceback(utilitools.string.concat(error)) .. "\n\n" .. utilitools.context())
		end
	end)
end

utilitools.table = utilitools.table or {}
function utilitools.table.keysToValues(t)
	local r = {}
	for k, _ in pairs(t) do table.insert(r, k) end
	return r
end
function utilitools.table.valuesToKeys(t)
	local r = {}
	for _, v in ipairs(t) do r[v] = true end
	return r
end
function utilitools.table.emptyTable(t)
	if type(t) ~= "table" then return false end
	for _, _ in pairs(t) do return false end
	return true
end
function utilitools.table.tableAmount(t)
	if type(t) ~= "table" then return -1 end
	local i = 0
	for _, _ in pairs(t) do i = i  + 1 end
	return i
end
function utilitools.table.toLuaString(t, depth, duplicate)
	depth = depth or 0
	duplicate = duplicate or {}

	local s = "{"
	for k, v in pairs(t) do
		if #s == 1 then s = s .. "\n\t" .. ("\t"):rep(depth) else s = s .. ",\n\t" .. ("\t"):rep(depth) end
		local kHandlers = {
			["string"] = function()
				s = s .. "[\"" .. k .. "\"]"
			end
		}
		if kHandlers[type(k)] then kHandlers[type(k)]() else s = s .. "[" .. tostring(k) .. "]" end
		s = s .. " = "
		local vHandlers = {
			["string"] = function()
				s = s .. "\"" .. v .. "\""
			end,
			["table"] = function()
				if duplicate[v] then s = s .. "..." return end
				duplicate[v] = v
				s = s .. utilitools.table.toLuaString(v, depth + 1, duplicate)
			end
		}
		if vHandlers[type(v)] then vHandlers[type(v)]() else s = s .. tostring(v) end
	end
	return s .. (#s == 1 and "" or "\n" .. ("\t"):rep(depth)) .. "}"
end

utilitools.string = utilitools.string or {}
function utilitools.string.split(s, c) -- only splits using chars
	if c:sub(1, 1) ~= "%" and #c ~= 1 then
		error("utilitools.string.split: second parameter must be a single character")
	end
	if c:sub(1, 1) == "%" and #c ~= 2 then
		error("utilitools.string.split: second parameter must be a single character (+ escaping character)")
	end
	local r = {}
	for w in s:gmatch("[^" .. c .. "]+") do table.insert(r, w) end
	return r
end
function utilitools.string.toClipboard(t)
	t = tostring(t)
	modlog(mods.utilitools, "Copied to clipboard: ", t)
	love.system.setClipboardText(t)
	if cs and cs.p and cs.p.hurtPulse then cs.p:hurtPulse() end
	utilitools.prompts.custom({ title = "Copied to clipboard!", message = t })
end
function utilitools.string.concat(...)
	local args = { ... }
	local maxIndex = 0

	for i, _ in pairs(args) do if i > maxIndex then maxIndex = i end end

	local text = ""

	if #args == 0 then
		text = "nil"
	else
		for i = 1, maxIndex do
			local t = args[i]
			if i ~= 1 then text = text .. " | " end
			if type(t) == "table" then
				if utilitools.table.emptyTable(t) then
					text = text .. "{}"
				elseif not utilitools.try(mod, function() text = text .. json.encode(t) end, true) then
					if not utilitools.try(mod, function() text = text .. utilitools.table.toLuaString(t) end, true) then text = text .. tostring(t) end
				end
			else
				text = text .. tostring(t)
			end
		end
	end

	return text
end
function utilitools.string.capitalise(s)
	if type(s) ~= "string" then return "" end
	return s == "" and s or s:sub(1, 1):upper() .. s:sub(2)
end

utilitools.folderManager = utilitools.folderManager or {}
utilitools.folderManager.ignoreFiles = {
	[".git"] = true, [".gitignore"] = true, [".vscode"] = true, -- misc
	[".lovelyignore"] = true, [".nolovelyignore"] = true, -- lovely
	["config.json"] = true, -- BeatblockPlus
	unused = true, -- Beattools and Utilitools
	LvlData = true, -- Detailed Accuracy by mawl
	customsounds = true -- Lemontweaks by gooberlemonade
}
function utilitools.folderManager.isIgnored(fileName, isMod, ignore)
	if not isMod then return false end
	if utilitools.folderManager.ignoreFiles[fileName] then return true end
	return ignore and ignore[fileName]
end
function utilitools.folderManager.copy(to, from, isMod, hasGit, ignore)
	if isMod and not hasGit and mods.utilitools.config.gitFix and love.filesystem.getInfo(to .. "/.git") then hasGit = true modlog(mod, "Has git") end
	love.filesystem.createDirectory(to)
	for i, fileName in ipairs(love.filesystem.getDirectoryItems(from)) do
		local toFile = to .. "/" .. fileName
		local fromFile = from .. "/" .. fileName
		local fromFileInfo = love.filesystem.getInfo(fromFile)
		if fromFileInfo and not utilitools.folderManager.isIgnored(fileName, isMod, ignore) then
			if fromFileInfo.type == "file" then
				local fileExtention
				if isMod then
					fileExtention = utilitools.string.split(fromFile, "%.")
					fileExtention = ({ lua = true, json = true, md = true, toml = true })[fileExtention[#fileExtention]]
				end
				local fromFileData = love.filesystem.read(isMod and fileExtention and hasGit and "string" or "data", fromFile)
				if isMod and fileExtention and hasGit then
					fromFileData = fromFileData:gsub(string.char(13) .. string.char(10), string.char(10)):gsub(string.char(10), string.char(13) .. string.char(10))
				end
				love.filesystem.write(toFile, fromFileData)
			elseif fromFileInfo.type == "directory" then
				love.filesystem.createDirectory(toFile)
				utilitools.folderManager.copy(toFile, fromFile, isMod, hasGit, ignore)
			end
		end
	end
end
function utilitools.folderManager.delete(path, isMod, ignore, info)
	info = info or love.filesystem.getInfo(path)
	if not info then modwarn(mod, "utilitools.folderManager.delete: doesnt exist", path) return end
	if info.type == "directory" then
		for _, fileName in ipairs(love.filesystem.getDirectoryItems(path)) do
			local filePath = path .. "/" .. fileName
			local fileInfo = love.filesystem.getInfo(filePath)
			if fileInfo and not utilitools.folderManager.isIgnored(fileName, isMod, ignore) then
				if fileInfo.type == "file" then
					if not love.filesystem.remove(filePath) then modwarn(mod, "utilitools.folderManager.delete: failed to delete 2", filePath) end
				elseif fileInfo.type == "directory" then
					utilitools.folderManager.delete(filePath, isMod, ignore, fileInfo)
				end
			end
		end
	end
	if not love.filesystem.remove(path) then modwarn(mod, "utilitools.folderManager.delete: failed to delete 1", path) end
end
function utilitools.folderManager.compare(path, path2, isMod, prints, ignore)
	local mod = mods.utilitools
	if love.filesystem.getInfo(path) == nil then if prints then modlog(mod, "No directory: " .. tostring(path)) end return false end
	if love.filesystem.getInfo(path2) == nil then if prints then modlog(mod, "No directory: " .. tostring(path2)) end return false end

	for _, fileName in ipairs(love.filesystem.getDirectoryItems(path)) do
		local filePath = path .. "/" .. fileName
		local fileInfo = love.filesystem.getInfo(filePath)
		local filePath2 = path2 .. "/" .. fileName
		local fileInfo2 = love.filesystem.getInfo(filePath2)
		if fileInfo and not utilitools.folderManager.isIgnored(fileName, isMod, ignore) then
			if fileInfo2 == nil then if prints then modlog(mod, "No file: " .. tostring(filePath2)) end return false end
			if fileInfo.type ~= fileInfo2.type then if prints then modlog(mod, "Different file types: " .. tostring(fileInfo.type) .. " " .. tostring(fileInfo2.type)) end return false end

			if fileInfo.type == "file" then
				local content, size = love.filesystem.read(filePath)
				local content2, size2 = love.filesystem.read(filePath2)
				content = content:gsub(string.char(13) .. string.char(10), string.char(10))
				content2 = content2:gsub(string.char(13) .. string.char(10), string.char(10))
				if content ~= content2 then if prints then
					modlog(mod, "Different file content: " .. tostring(filePath) .. " (" .. size .. ") " .. tostring(filePath2) .. " (" .. size2 .. ") => " .. (size - size2))
					for i = 1, #content do
						if content:sub(i, i) ~= content2:sub(i, i) then
							modlog(mod, "Char " .. i .. ": \"" .. tostring(content:sub(i, i)) .. '" | "' .. tostring(content2:sub(i, i)) .. '" | '  .. tostring(content:sub(i, i):byte()) .. " " .. tostring(content2:sub(i, i):byte()))
							break
						end
					end
				end return false end
			elseif fileInfo.type == "directory" then
				return utilitools.folderManager.compare(filePath, filePath2, isMod, prints)
			end
		end
	end
	return true
end
function utilitools.folderManager.modPath(mod)
	if not mod then error(utilitools.string.concat("utilitools.folderManager.modPath: no mod", mod)) end
	return mod.path
end
function utilitools.folderManager.getModsFolder()
	local modPath = require("lovely").mod_dir
	local _, pos = modPath:find(love.filesystem.getIdentity())
	return modPath:sub(pos + 2):gsub("\\", "/")
end

utilitools.window = utilitools.window or {}
function utilitools.window.message(mod, message, options, functions, allowEscape, additionalTitle)
	local buttonPressed = love.window.showMessageBox(mod.name .. (additionalTitle or ""), message, options)
	if not options[buttonPressed] and not allowEscape then error("Tried to escape the dialogue") end
	if type(functions[buttonPressed]) == "function" then functions[buttonPressed]() end
end

utilitools.config = utilitools.config or { foldAll = false }
function utilitools.config.save(mod)
	if bbp and bbp.utils and bbp.utils.saveConfig then
		bbp.utils.saveConfig(mod.id)
	else
		dpf.saveJson(mod.path .. "/config.json", mod.config)
	end
end

utilitools.relaunch = utilitools.relaunch or {}
utilitools.relaunch.doRelaunch = false
function utilitools.relaunch.relaunch(crash)
	local launchArgs = table.concat(arg, " ")

	local osName = love.system.getOS()
	local command = ""

	if osName == "Windows" then
		command = "start beatblock.exe " .. launchArgs
	elseif osName == "OS X" then
		command = "open beatblock.app " .. launchArgs .. " &"
	else -- assume Linux
		command = "./beatblock " .. launchArgs .. " &"
	end

	local success = false
	utilitools.try(mod, function()
		love.window.close()
		os.execute(command)
		love.event.quit()
		success = true
	end)
	if not success then
		utilitools.relaunch.doRelaunch = true
		if crash then error("Utilitools: Failed to quit") end
	end
end

utilitools.init = utilitools.init or { inited = false }
function utilitools.init.fileLoader()
	if utilitools.fileManager then return end
	local path = utilitools.folderManager.modPath(mods.utilitools) .. "/files/fileManager.lua"
	local chunk, e = love.filesystem.load(path)
	if e then
		error("Error while loading file " .. path .. " of Utilitools: " .. e)
	else
		utilitools.fileManager = setfenv(chunk, setmetatable({}, { __index = _G }))()
	end
end
function utilitools.init.registerMods()
	local modsMetadata = {}

	local function checkForMod(modId, data)
		if not mods[modId] then return false end
		if not mods[modId].enabled then return false end
		if not data.versions then return true end
		for _, v in ipairs(data.versions) do if utilitools.versions.compare(mods[modId].version, v[1], v[2], v[3]) then return true end end
		return false
	end
	local function handleModChecks(mod, mods2, requires)
		for modId, data in pairs(mods2) do
			if checkForMod(modId, data) ~= requires then
				local type = requires and "dependencies" or "incompatibilities"
				utilitools.modChecks.general = true
				utilitools.modChecks[type] = true
				utilitools[type][mod.id] = utilitools[type][mod.id] or {}
				utilitools[type][mod.id][modId] = data
			end
		end
	end
	local function registerMod(mod, onlyCompat)
		if not mod.enabled then return end
		local path = utilitools.folderManager.modPath(mod)
		if not love.filesystem.getInfo(path, "directory") then modlog(mod, "No folder found for " .. mod.id) return end
		if not love.filesystem.getInfo(path .. "/utilitools.json", "file") then return end

		modsMetadata[mod.id] = modsMetadata[mod.id] or dpf.loadJson(path .. "/utilitools.json")
		local modMetadata = modsMetadata[mod.id]
		utilitools.mods[mod.id] = utilitools.mods[mod.id] or {}
		local modData = utilitools.mods[mod.id]

		if onlyCompat then
			if log then log:defineEnvironment(mod.id, 2, 2) end
			local function set(k) modData[k] = modMetadata[k] end
			for _, v in ipairs({ "config", "cullConfig", "ignore" }) do set(v) end

			local function tableExists(k) return modMetadata[k] and type(modMetadata[k]) == "table" end
			if tableExists("files") then             set("files")             utilitools.fileManager.registerMod(mod, modData.files) end
			if tableExists("dependencies") then      set("dependencies")      handleModChecks(mod, modData.dependencies,       true) end
			if tableExists("incompatibilities") then set("incompatibilities") handleModChecks(mod, modData.incompatibilities, false) end
		else
			if modMetadata.config then utilitools.configHelpers.registerMod(mod, modMetadata.files) end
		end
	end

	registerMod(mods.utilitools, true)
	registerMod(mods.utilitools)
	for k, v in pairs(mods) do if k ~= "utilitools" then registerMod(v, true) end end
	if not utilitools.modChecks.general then for k, v in pairs(mods) do if k ~= "utilitools" then registerMod(v) end end end
	utilitools.keybinds.register.finish()
end
function utilitools.init.prompts()
	local mod = mods.utilitools
	local slickMessage = "You thought you were slick... (Tried to escape the dialogue)"
	if mod.config.askUpdate then
		if not mod.config.autoUpdate then
			utilitools.window.message(
				mod, "Welcome to Utilitools!\nDo you want to enable auto updating for mods?\n\n(You will be able to change this in the configs)",
				{
					"Yes, proceed",
					"No, dont ask again"
				},
				{
					function() mod.config.autoUpdate = true end,
					nil -- nothing, already false
				}
			)
		end
		if mod.config.autoUpdate then
			utilitools.window.message(
				mod, "Auto updating will require internet access.\nMods will *not* be scanned for viruses.\nAre you sure?\n\n(You will be able to change this in the configs)",
				{
					"Yes, enable",
					"Nevermind, don't enable"
				},
				{
					nil, -- nothing, already true
					function() mod.config.autoUpdate = false end
				}
			)
		end

		mod.config.askUpdate = false
		utilitools.config.save(mod)
	end
	if mod.askDontUseInternet and not mod.config.autoUpdate and not mod.config.dontUseInternet then
		utilitools.window.message(
			mod, "You have disabled autoupdating.\nDo you want to be reminded of an update instead so you can update it manually?\n\n(You will be able to change this in the configs)",
			{
				"Yes, enable",
				"No, dont ask again"
			},
			{
				nil, -- nothing, already false
				function() mod.config.dontUseInternet = true end
			}
		)

		mod.askDontUseInternet = false
		utilitools.config.save(mod)
	end
end
function utilitools.init.init()
	if utilitools.init.inited then return end
	local mod = mods.utilitools
	utilitools.init.inited = true

	utilitools.init.fileLoader()

	if log then
		log:defineEnvironment("unknown-mod", 2, 2)
		log:defineEnvironment("utilitools", 2, 2)
	end

	utilitools.init.registerMods()
	utilitools.backwardsCompat()

	utilitools.init.prompts()

	local success, outdated
	if not mod.config.dontUseInternet then success, outdated = utilitools.modUpdater2.updateOutdatedMods() end

	if mod.config.autoUpdate and success and outdated then
		utilitools.relaunch.doRelaunch = true
		utilitools.config.save(mod)
		cs = bs.load("UtilitoolsEmpty")
	else
		updateControls()
		if mod.config.updated.hasUpdated then
			if cs.name ~= project.initState then mod.config.updated.initState = cs.name end
			cs = bs.load("UtilitoolsUpdate")
		elseif utilitools.modChecks.general then -- mod checks failed (dependency/incompatibility)
			cs = bs.load("UtilitoolsModCheck")
		end
		mod.config.updated.hasUpdated = false
	end
end

local forceprint = print
function modlog(mod, ...)
	local modLabel = tostring(mod and mod.id or "unknown-mod")
	local text = utilitools.string.concat(...)
	if log then log(text, modLabel) else forceprint("[" .. modLabel .. "] " .. text) end
end
function modwarn(mod, ...)
	modlog(mod, debug.traceback(utilitools.string.concat(...)) .. "\n\n" .. utilitools.context())
end
print = function(...)
	if mods and mods.utilitools and mods.utilitools.config then
		local mod = mods.utilitools
		if mod.config.isolateLogs == false then forceprint(...) end
		if mod.config.unknownPrints == true then forceprint(debug.traceback("Traceback", 1)) end
	else forceprint(...) end
end

-- Penta: just putting this here...
love.keyboard.setTextInput(true)
