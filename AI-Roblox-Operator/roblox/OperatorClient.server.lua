-- AI Roblox Operator: authenticated server-side bridge for YOUR Roblox Studio experience.
-- Place this Script in ServerScriptService.
-- Create a Secret named OPERATOR_API_TOKEN in Creator Hub (value copied from Render).
-- Enable "Allow HTTP Requests" in Game Settings > Security.
-- This script never runs arbitrary Lua and only previews the approved action types.

local HttpService = game:GetService("HttpService")
local ServerStorage = game:GetService("ServerStorage")

local API_URL = "https://ai-roblox-operator-g9dy.onrender.com/plan"
local SECRET_NAME = "OPERATOR_API_TOKEN"
local MIN_SECONDS_BETWEEN_REQUESTS = 4
local MAX_COMMAND_LENGTH = 500

local ALLOWED = {
    say = true,
    look_at = true,
    move_to_marker = true,
    collect_test_item = true,
    wait = true,
}

local busy = false
local lastRequestAt = 0

local commandEvent = ServerStorage:FindFirstChild("OperatorCommand")
if not commandEvent then
    commandEvent = Instance.new("BindableEvent")
    commandEvent.Name = "OperatorCommand"
    commandEvent.Parent = ServerStorage
end

local function runPreviewAction(action)
    if type(action) ~= "table" or not ALLOWED[action.type] then
        warn("[Operator] Rejected unsupported action")
        return
    end

    if action.type == "say" then
        print("[Operator AI] " .. tostring(action.text or "Hello") )
    elseif action.type == "look_at" then
        print("[Operator AI] Preview look_at target: " .. tostring(action.target))
    elseif action.type == "move_to_marker" then
        local markerName = tostring(action.marker or "BlueMarker")
        local marker = workspace:FindFirstChild(markerName)
        if marker and marker:IsA("BasePart") then
            print("[Operator AI] Marker verified: " .. markerName .. " (preview only)")
        else
            warn("[Operator AI] Marker not found: " .. markerName)
        end
    elseif action.type == "collect_test_item" then
        print("[Operator AI] Collection preview: " .. tostring(action.item or "TestItem"))
    elseif action.type == "wait" then
        local seconds = math.clamp(tonumber(action.seconds) or 1, 0, 5)
        task.wait(seconds)
    end
end

local function requestPlan(command)
    if type(command) ~= "string" or #command < 1 or #command > MAX_COMMAND_LENGTH then
        warn("[Operator] Command must be 1-500 characters")
        return
    end

    if busy then
        warn("[Operator] A request is already running")
        return
    end

    local now = os.clock()
    if now - lastRequestAt < MIN_SECONDS_BETWEEN_REQUESTS then
        warn("[Operator] Please wait before sending another command")
        return
    end

    busy = true
    lastRequestAt = now

    local ok, result = pcall(function()
        local tokenSecret = HttpService:GetSecret(SECRET_NAME)
        return HttpService:RequestAsync({
            Url = API_URL,
            Method = "POST",
            Headers = {
                ["Content-Type"] = "application/json",
                ["X-Operator-Token"] = tokenSecret,
            },
            Body = HttpService:JSONEncode({ command = command }),
        })
    end)

    if not ok then
        warn("[Operator] HTTP request failed. Check HTTP settings and Creator Hub secret.")
        warn(tostring(result))
        busy = false
        return
    end

    if not result.Success then
        warn("[Operator] Backend returned HTTP " .. tostring(result.StatusCode))
        busy = false
        return
    end

    local decodedOk, payload = pcall(function()
        return HttpService:JSONDecode(result.Body)
    end)

    if not decodedOk or type(payload) ~= "table" or type(payload.plan) ~= "table"
        or type(payload.plan.actions) ~= "table" then
        warn("[Operator] Backend response format was invalid")
        busy = false
        return
    end

    print("[Operator] AI plan received. Task ID: " .. tostring(payload.task_id))
    for _, action in ipairs(payload.plan.actions) do
        runPreviewAction(action)
    end

    busy = false
end

commandEvent.Event:Connect(function(command)
    task.spawn(requestPlan, command)
end)

print("[Operator] Connected bridge is ready. Fire ServerStorage.OperatorCommand from a trusted server Script.")
