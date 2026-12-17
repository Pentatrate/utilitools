local progress = { name = "", max = 1, progressAt = 0.05, step = 1, index = 0 }

function progress.start(name, max, progressAt, step, index)
	if progress.name ~= "" then
		modlog(mod, "finished", progress.name, "time " .. utilitools.stopwatch.get("progress"))
	end
	if name ~= false then
		progress.name = name or "unnamed"
		progress.max = max or 1
		progress.progressAt = progressAt or 0.05
		progress.step = step or 1
		progress.index = index or 0
		modlog(mod, "starting", progress.name, "loops " .. progress.max)
		utilitools.stopwatch.set("progress")
		utilitools.stopwatch.set("progress2")
	else
		progress.name = ""
		progress.max = 1
		progress.progressAt = 0.05
		progress.step = 1
		progress.index = 0
	end
end
function progress.progress(index)
	local prevProgress = progress.index / progress.max

	local newIndex = index or (progress.index + 1)
	local newProgress = newIndex / progress.max

	local prevSection, newSection = math.floor(prevProgress / progress.progressAt), math.floor(newProgress / progress.progressAt)
	if prevSection ~= newSection then
		if prevSection > newSection and newIndex <= 1 then
			modlog(mod, "\t\treset", progress.name)
		else
			modlog(mod, "\t\t" .. tostring(progress.name) .. " " .. helpers.round((newProgress - newProgress % progress.progressAt) * 100) .. "%, time " .. utilitools.stopwatch.get("progress2") .. "s/" .. utilitools.stopwatch.get("progress") .. "s (" .. utilitools.number.round(utilitools.stopwatch.get("progress2", false, true) / progress.progressAt * (1 - newProgress), utilitools.stopwatch.rounding) .. "s left)")
		end
		utilitools.stopwatch.set("progress2")
	end

	progress.index = newIndex
end

return progress