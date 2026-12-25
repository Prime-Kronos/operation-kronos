-- AI Roblox Operator: local command UI and safe GUI action executor.
-- Place this LocalScript in StarterPlayer > StarterPlayerScripts.
-- The server sends only validated GUI actions; no code is evaluated.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local submitEvent = ReplicatedStorage:WaitForChild("OperatorSubmitCommand")
local actionsEvent = ReplicatedStorage:WaitForChild("OperatorRunActions")

local old = playerGui:FindFirstChild("OperatorCommandUI")
if old then old:Destroy() end

local generatedGui

local function corner(instance, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius)
    c.Parent = instance
end

local ui = Instance.new("ScreenGui")
ui.Name = "OperatorCommandUI"
ui.ResetOnSpawn = false
ui.Parent = playerGui

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.Size = UDim2.fromOffset(360, 190)
panel.Position = UDim2.new(0.5, -180, 0.72, -95)
panel.BackgroundColor3 = Color3.fromRGB(22, 26, 38)
panel.Parent = ui
corner(panel, 14)

local heading = Instance.new("TextLabel")
heading.Size = UDim2.new(1, -24, 0, 32)
heading.Position = UDim2.fromOffset(12, 8)
heading.BackgroundTransparency = 1
heading.Text = "GROQ  /  STUDIO ASSISTANT"
heading.TextColor3 = Color3.fromRGB(240, 244, 255)
heading.TextSize = 15
heading.Font = Enum.Font.GothamBold
heading.TextXAlignment = Enum.TextXAlignment.Left
heading.Parent = panel

local input = Instance.new("TextBox")
input.Size = UDim2.new(1, -24, 0, 46)
input.Position = UDim2.fromOffset(12, 48)
input.BackgroundColor3 = Color3.fromRGB(36, 42, 58)
input.TextColor3 = Color3.fromRGB(245, 247, 255)
input.PlaceholderColor3 = Color3.fromRGB(150, 160, 180)
input.PlaceholderText = "Например: создай GUI с тремя кнопками"
input.Text = ""
input.ClearTextOnFocus = false
input.TextSize = 14
input.Font = Enum.Font.Gotham
input.Parent = panel
corner(input, 9)

local send = Instance.new("TextButton")
send.Size = UDim2.fromOffset(104, 34)
send.Position = UDim2.new(1, -116, 0, 104)
send.BackgroundColor3 = Color3.fromRGB(75, 112, 235)
send.TextColor3 = Color3.new(1, 1, 1)
send.Text = "Отправить"
send.TextSize = 13
send.Font = Enum.Font.GothamBold
send.Parent = panel
corner(send, 8)

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -24, 0, 30)
status.Position = UDim2.fromOffset(12, 148)
status.BackgroundTransparency = 1
status.Text = "Подключение к Groq готово"
status.TextColor3 = Color3.fromRGB(155, 205, 175)
status.TextSize = 11
status.Font = Enum.Font.Gotham
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextWrapped = true
status.Parent = panel

local palettes = {
    blue = Color3.fromRGB(55, 105, 220),
    purple = Color3.fromRGB(125, 75, 205),
    green = Color3.fromRGB(35, 145, 105),
    dark = Color3.fromRGB(35, 39, 52),
    orange = Color3.fromRGB(210, 115, 45),
}

local function createGeneratedGui(title)
    if generatedGui then generatedGui:Destroy() end
    generatedGui = Instance.new("ScreenGui")
    generatedGui.Name = "OperatorGeneratedGUI"
    generatedGui.ResetOnSpawn = false
    generatedGui.Parent = playerGui

    local card = Instance.new("Frame")
    card.Name = "Card"
    card.Size = UDim2.fromOffset(300, 210)
    card.Position = UDim2.new(0.5, -150, 0.5, -105)
    card.BackgroundColor3 = palettes.blue
    card.Parent = generatedGui
    corner(card, 14)

    local titleLabel = Instance.new("TextLabel")
    titleLabel.Name = "Title"
    titleLabel.Size = UDim2.new(1, -48, 0, 38)
    titleLabel.Position = UDim2.fromOffset(14, 8)
    titleLabel.BackgroundTransparency = 1
    titleLabel.Text = title or "AI Generated GUI"
    titleLabel.TextColor3 = Color3.new(1, 1, 1)
    titleLabel.TextSize = 17
    titleLabel.Font = Enum.Font.GothamBold
    titleLabel.TextXAlignment = Enum.TextXAlignment.Left
    titleLabel.Parent = card

    local close = Instance.new("TextButton")
    close.Size = UDim2.fromOffset(28, 28)
    close.Position = UDim2.new(1, -36, 0, 10)
    close.BackgroundColor3 = Color3.fromRGB(25, 28, 38)
    close.Text = "×"
    close.TextColor3 = Color3.new(1, 1, 1)
    close.TextSize = 20
    close.Font = Enum.Font.GothamBold
    close.Parent = card
    corner(close, 8)
    close.MouseButton1Click:Connect(function()
        if generatedGui then generatedGui:Destroy() generatedGui = nil end
    end)

    local list = Instance.new("Frame")
    list.Name = "ButtonList"
    list.Size = UDim2.new(1, -28, 1, -58)
    list.Position = UDim2.fromOffset(14, 48)
    list.BackgroundTransparency = 1
    list.Parent = card

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 7)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = list
end

local function runAction(action)
    if type(action) ~= "table" then return end
    if action.type == "create_gui" then
        createGeneratedGui(tostring(action.title or "AI Generated GUI"):sub(1, 40))
    elseif action.type == "delete_gui" then
        if generatedGui then generatedGui:Destroy() generatedGui = nil end
    elseif action.type == "set_gui_color" then
        if generatedGui then
            local card = generatedGui:FindFirstChild("Card")
            local color = palettes[action.color]
            if card and color then card.BackgroundColor3 = color end
        end
    elseif action.type == "set_gui_title" then
        if generatedGui then
            local card = generatedGui:FindFirstChild("Card")
            local label = card and card:FindFirstChild("Title")
            if label then label.Text = tostring(action.title or "AI Generated GUI"):sub(1, 40) end
        end
    elseif action.type == "add_button" then
        if not generatedGui then createGeneratedGui("AI Generated GUI") end
        local card = generatedGui and generatedGui:FindFirstChild("Card")
        local list = card and card:FindFirstChild("ButtonList")
        if list then
            local count = 0
            for _, child in ipairs(list:GetChildren()) do
                if child:IsA("TextButton") then count += 1 end
            end
            if count < 10 then
                local button = Instance.new("TextButton")
                button.Name = "GeneratedButton" .. tostring(count + 1)
                button.Size = UDim2.new(1, 0, 0, 30)
                button.BackgroundColor3 = Color3.fromRGB(245, 247, 255)
                button.TextColor3 = Color3.fromRGB(30, 35, 50)
                button.Text = tostring(action.label or "Button"):sub(1, 28)
                button.TextSize = 13
                button.Font = Enum.Font.GothamMedium
                button.Parent = list
                corner(button, 7)
                button.MouseButton1Click:Connect(function()
                    status.Text = "Нажата кнопка: " .. button.Text
                end)
            end
        end
    elseif action.type == "clear_generated_gui" then
        if generatedGui then
            local card = generatedGui:FindFirstChild("Card")
            local list = card and card:FindFirstChild("ButtonList")
            if list then
                for _, child in ipairs(list:GetChildren()) do
                    if child:IsA("TextButton") then child:Destroy() end
                end
            end
        end
    end
end

local function sendCommand()
    local command = input.Text
    if command:gsub("%s", "") == "" then return end
    send.Active = false
    send.Text = "..."
    status.Text = "Groq обрабатывает команду..."
    submitEvent:FireServer(command)
end

send.MouseButton1Click:Connect(sendCommand)
input.FocusLost:Connect(function(enterPressed)
    if enterPressed then sendCommand() end
end)

actionsEvent.OnClientEvent:Connect(function(actions, message)
    if type(actions) == "table" then
        for _, action in ipairs(actions) do runAction(action) end
    end
    status.Text = tostring(message or "Готово")
    send.Active = true
    send.Text = "Отправить"
end)

print("[Operator] Local command UI loaded.")
