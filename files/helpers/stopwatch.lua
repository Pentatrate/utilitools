local stopwatch = {
	rounding = 1e2,
	timers = {}
}

function stopwatch.set(name)
	stopwatch.timers[name] = love.timer.getTime()
end
function stopwatch.get(name, reset, dontRound)
	local last = stopwatch.timers[name] or 0
	local time = love.timer.getTime()
	if reset then stopwatch.timers[name] = time end
	return dontRound and time - last or utilitools.number.round(time - last, stopwatch.rounding)
end
function stopwatch.time(name, message, reset)
	modlog(mod, message, "time", stopwatch.get(name, reset))
end

return stopwatch