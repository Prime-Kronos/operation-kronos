-- AI Roblox Operator: safe Studio demo for an experience you own.
-- Put this Script in ServerScriptService in your own Roblox Studio test place.
-- It does not connect to Delta or automate any third-party game.

local ALLOWED = {
    say = true,
    look_at = true,
    move_to_marker = true,
    collect_test_item = true,
    wait = true,
}

local function runDemoAction(action)
    if type(action) ~= "table" or not ALLOWED[action.type] then
        warn("[Operator] Rejected unsupported action")
        return
    end

    if action.type == "say" then
        print("[Operator] " .. tostring(action.text or "Hello"))
    elseif action.type == "look_at" then
        print("[Operator] Preview look_at target: " .. tostring(action.target))
    elseif action.type == "move_to_marker" then
        local markerName = tostring(action.marker or "BlueMarker")
        local marker = workspace:FindFirstChild(markerName)
        if marker and marker:IsA("BasePart") then
            print("[Operator] Found marker: " .. markerName .. " (movement preview only)")
        else
            warn("[Operator] Marker not found: " .. markerName)
        end
    elseif action.type == "collect_test_item" then
        print("[Operator] Collection preview: " .. tostring(action.item or "TestItem"))
    elseif action.type == "wait" then
        local seconds = math.clamp(tonumber(action.seconds) or 1, 0, 5)
        task.wait(seconds)
    end
end

-- Example local test plan. Replace with a verified plan from your own backend.
local demoPlan = {
    actions = {
        {type = "say", text = "AI Roblox Operator is ready"},
        {type = "move_to_marker", marker = "BlueMarker"},
        {type = "wait", seconds = 1},
    }
}

for _, action in ipairs(demoPlan.actions) do
    runDemoAction(action)
end
