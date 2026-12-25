-- AI Roblox Operator: Groq-backed GUI command bridge for Roblox Studio.
-- Place this Script in ServerScriptService.
-- Requires Creator Hub secret OPERATOR_API_TOKEN and Allow HTTP Requests.
-- This bridge is Studio-only and executes a strict GUI action allowlist.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local API_URL = "https://ai-roblox-operator-g9dy.onrender.com/plan"
local SECRET_NAME = "OPERATOR_API_TOKEN"
local MIN_SECONDS_BETWEEN_REQUESTS = 4
local MAX_COMMAND_LENGTH = 500

if not RunService:IsStudio() then
    warn("[Operator] This assistant is restricted to Roblox Studio test sessions.")
    return
end

local function getOrCreateRemote(name)
    local remote = ReplicatedStorage:FindFirstChild(name)
    if not remote then
        remote = Instance.new("RemoteEvent")
        remote.Name = name
        remote.Parent = ReplicatedStorage
    end
    return remote
end

local submitEvent = getOrCreateRemote("OperatorSubmitCommand")
local actionsEvent = getOrCreateRemote("OperatorRunActions")

local lastRequestAt = {}
local busy = {}

local ALLOWED = {
    create_gui = true,
    delete_gui = true,
    set_gui_color = true,
    set_gui_title = true,
    add_button = true,
    clear_generated_gui = true,
}

local function requestPlan(player, command)
    if typeof(command) ~= "string" or #command < 1 or #command > MAX_COMMAND_LENGTH then
        actionsEvent:FireClient(player, {}, "Команда должна быть длиной 1–500 символов.")
        return
    end

    if busy[player] then
        actionsEvent:FireClient(player, {}, "Предыдущая команда ещё выполняется.")
        return
    end

    local now = os.clock()
    if now - (lastRequestAt[player] or 0) < MIN_SECONDS_BETWEEN_REQUESTS then
        actionsEvent:FireClient(player, {}, "Подожди несколько секунд перед следующим запросом.")
        return
    end

    busy[player] = true
    lastRequestAt[player] = now

    local ok, response = pcall(function()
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

    if not ok or not response then
        warn("[Operator] Request error: " .. tostring(response))
        actionsEvent:FireClient(player, {}, "Ошибка HTTP-запроса. Проверь HTTP и Creator Hub Secret.")
        busy[player] = nil
        return
    end

    if not response.Success then
        actionsEvent:FireClient(player, {}, "Backend вернул HTTP " .. tostring(response.StatusCode))
        busy[player] = nil
        return
    end

    local decodedOk, payload = pcall(function()
        return HttpService:JSONDecode(response.Body)
    end)

    if not decodedOk or type(payload) ~= "table"
        or type(payload.plan) ~= "table"
        or type(payload.plan.actions) ~= "table" then
        actionsEvent:FireClient(player, {}, "Ответ ИИ имеет неверный формат.")
        busy[player] = nil
        return
    end

    local clean = {}
    for _, action in ipairs(payload.plan.actions) do
        if #clean >= 8 then break end
        if type(action) == "table" and ALLOWED[action.type] then
            table.insert(clean, action)
        end
    end

    actionsEvent:FireClient(player, clean, "Готово. Задача: " .. tostring(payload.task_id))
    busy[player] = nil
end

submitEvent.OnServerEvent:Connect(function(player, command)
    task.spawn(requestPlan, player, command)
end)

game:GetService("Players").PlayerRemoving:Connect(function(player)
    busy[player] = nil
    lastRequestAt[player] = nil
end)

print("[Operator] Groq GUI bridge ready. Studio-only mode.")
