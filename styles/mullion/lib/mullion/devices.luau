-- Audio devices shared by the controls and AirPods pills.

local devices = {}

-- Percent per scroll step over a volume button, like widgets.volume.step in
-- shell.luau.
devices.VOLUME_STEP = 2

-- SF Symbols for headphone outputs, by output kind.
devices.HEADPHONES = table.freeze({ airpods = "airpods", airpodspro = "airpodspro", airpodsmax = "airpodsmax",
    beats = "beats.headphones", headphones = "headphones" })

-- Whether an audio output is a pair of AirPods (any model).
function devices.isAirPods(output): boolean
    return output ~= nil and output.transport == "bluetooth"
        and (output.kind == "airpods" or output.kind == "airpodspro" or output.kind == "airpodsmax")
end

-- Battery level of the headphones behind an audio output: the lower bud for
-- AirPods, otherwise the single reading. Matched by name, so a second pair
-- of connected headphones never lends its battery; when no name matches, a
-- lone pair of connected headphones is taken as the output. nil when unknown.
function devices.battery(ctx, output): number?
    local bt = ctx.data.bluetooth
    local match, only, count = nil, nil, 0
    for _, device in (bt and bt.devices) or {} do
        if device.connected and device.kind == "headphones" then
            count += 1
            only = device
            if output and device.name == output.name then
                match = device
            end
        end
    end
    local device = match or (if count == 1 then only else nil)
    if not device then
        return nil
    end
    if device.left and device.right then
        return math.min(device.left, device.right)
    end
    return device.left or device.right or device.battery
end

return table.freeze(devices)
