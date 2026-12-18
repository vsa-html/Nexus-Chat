-- Luau | NexusChatGui.luau | Roblox Executor (Luau) | Roblox Client (PlayerGui / CoreGui)
repeat task.wait() until game:IsLoaded()

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
	task.wait()
	LocalPlayer = Players.LocalPlayer
end

local CONFIG = {
	SupabaseUrl = "https://nsomxlocsfrjowtabnfd.supabase.co",
	AnonKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im5zb214bG9jc2Zyam93dGFibmZkIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTc1Njk5MzIsImV4cCI6MjExMzE0NTkzMn0.4E-N2Ui4-Wdzm6Xmp44apmmalkFI-6YiMt_VLLfe-Fk",
	TableName = "delta_chat_messages",
	ChannelPrefix = "delta_chat_",
	ServerId = tostring(game.JobId ~= "" and game.JobId or game.PlaceId),
	PollInterval = 1.6,
	PresenceInterval = 15,
	TypingTTL = 4.2,
	TypingDebounce = 1.2,
	ActiveWindowSec = 45,
	MaxMessages = 80,
	FetchLimit = 30,
	LockedPanelPos = Vector2.new(12, 62),
	PanelHeight = 176,
	ToastDurationSec = 4,
	EdgeFunctionName = "quick-worker",
	AIModel = "nvidia/nemotron-3-nano-omni-30b-a3b-reasoning:free",
	PowerIconAssetId = "rbxassetid://161726367272",
}

local PALETTE = { "#a8c7fa", "#74c0fc", "#63e6be", "#ffa94d", "#e599f7", "#a9e34b" }

local PILL = UDim.new(0.5, 0)
local BG = Color3.fromRGB(20, 18, 24)
local BAR = Color3.fromRGB(33, 31, 38)
local SURFACE_3 = Color3.fromRGB(43, 41, 48)
local INK = Color3.fromRGB(6, 46, 111)
local ACCENT = Color3.fromRGB(168, 199, 250)
local ACCENT_CONT = Color3.fromRGB(8, 66, 160)
local ON_ACC_CONT = Color3.fromRGB(211, 227, 253)
local TEXT_MAIN = Color3.fromRGB(230, 224, 233)
local TEXT_SUB = Color3.fromRGB(202, 196, 208)
local LINE = Color3.fromRGB(73, 69, 79)
local AI_BLOCK = Color3.fromRGB(43, 41, 48)
local OTHER_AI_BLOCK = Color3.fromRGB(8, 66, 160)
local NOTIF_RED = Color3.fromRGB(239, 68, 68)

local ROOM_ID = CONFIG.ChannelPrefix .. CONFIG.ServerId
local CLIENT_ID = tostring(LocalPlayer.UserId) .. "_" .. HttpService:GenerateGUID(false):sub(1, 6)
local AI_SENDER_ID = "nexus_ai_" .. ROOM_ID

local isOpen = true
local aiMode = false
local aiBusy = false
local hasUnread = false
local lastRowId = 0
local bootstrapped = false
local seenUids = {}
local friendCache = {}
local colorCache = {}
local activeUsers = {}
local typingUsers = {}
local msgOrder = 0
local isAnimatingOpen = false
local toastSeq = 0
local lastTypingSent = 0

local function getParentGui()
	local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 5)
	if pg then return pg end
	if type(gethui) == "function" then
		local ok, h = pcall(gethui)
		if ok and typeof(h) == "Instance" then return h end
	end
	local ok, c = pcall(function() return game:GetService("CoreGui") end)
	return ok and c or nil
end

local parentGui = getParentGui()
if not parentGui then return end

for _, n in ipairs({ "DeltaSupabaseChatGui", "DeltaPeerChatGui", "NexusChatGui" }) do
	local old = parentGui:FindFirstChild(n)
	if old then old:Destroy() end
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "NexusChatGui"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.DisplayOrder = 999999
ScreenGui.Parent = parentGui

local function round(inst, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = typeof(r) == "UDim" and r or UDim.new(0, r)
	c.Parent = inst
	return c
end

local function border(inst, col, t, tr)
	local s = Instance.new("UIStroke")
	s.Color = col
	s.Thickness = t or 1
	s.Transparency = tr or 0.65
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

local function pad(inst, l, r, t, b)
	local p = Instance.new("UIPadding")
	p.PaddingLeft = UDim.new(0, l or 0)
	p.PaddingRight = UDim.new(0, r or l or 0)
	p.PaddingTop = UDim.new(0, t or 0)
	p.PaddingBottom = UDim.new(0, b or t or 0)
	p.Parent = inst
	return p
end

local function nameHex(key, isSelf)
	if isSelf then return "#d3e3fd" end
	local k = tostring(key or "u")
	if colorCache[k] then return colorCache[k] end
	local h = 0
	for i = 1, #k do h = (h * 31 + string.byte(k, i)) % 9973 end
	local pick = PALETTE[(h % #PALETTE) + 1]
	colorCache[k] = pick
	return pick
end

local function escapeRich(s)
	return tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
end

-- Panel utama (locked height, no resize)
local Panel = Instance.new("Frame")
Panel.Name = "ChatPanel"
Panel.Size = UDim2.new(0, 326, 0, CONFIG.PanelHeight)
Panel.Position = UDim2.new(0, CONFIG.LockedPanelPos.X, 0, CONFIG.LockedPanelPos.Y)
Panel.BackgroundColor3 = BG
Panel.BackgroundTransparency = 0.04
Panel.BorderSizePixel = 0
Panel.ClipsDescendants = true
Panel.Active = false
Panel.ZIndex = 90
Panel.Parent = ScreenGui
round(Panel, 28)
border(Panel, LINE, 1, 0.45)

local PanelScale = Instance.new("UIScale")
PanelScale.Scale = 1
PanelScale.Parent = Panel

-- Tombol On/Off: layer custom icon + ImageLabel fallback untuk asset 161726367272
local PowerBtn = Instance.new("TextButton")
PowerBtn.Name = "PowerBtn"
PowerBtn.Size = UDim2.new(0, 34, 0, 34)
PowerBtn.Position = UDim2.new(0, CONFIG.LockedPanelPos.X + 8, 0, CONFIG.LockedPanelPos.Y + 8)
PowerBtn.BackgroundColor3 = ACCENT
PowerBtn.BorderSizePixel = 0
PowerBtn.Text = ""
PowerBtn.AutoButtonColor = false
PowerBtn.ZIndex = 160
PowerBtn.Parent = ScreenGui
round(PowerBtn, PILL)
local powerStroke = border(PowerBtn, LINE, 1.2, 0.35)

local PowerIcon = Instance.new("ImageLabel")
PowerIcon.Name = "PowerIcon"
PowerIcon.AnchorPoint = Vector2.new(0.5, 0.5)
PowerIcon.Position = UDim2.new(0.5, 0, 0.5, 0)
PowerIcon.Size = UDim2.new(0, 26, 0, 26)
PowerIcon.BackgroundTransparency = 1
PowerIcon.BorderSizePixel = 0
PowerIcon.Image = CONFIG.PowerIconAssetId
PowerIcon.ScaleType = Enum.ScaleType.Fit
PowerIcon.Active = false
PowerIcon.ZIndex = 165
PowerIcon.Parent = PowerBtn
round(PowerIcon, PILL)

local PowerGlyph = Instance.new("Frame")
PowerGlyph.Name = "PowerGlyph"
PowerGlyph.AnchorPoint = Vector2.new(0.5, 0.5)
PowerGlyph.Position = UDim2.new(0.5, 0, 0.5, 0)
PowerGlyph.Size = UDim2.new(0, 20, 0, 20)
PowerGlyph.BackgroundTransparency = 1
PowerGlyph.BorderSizePixel = 0
PowerGlyph.Active = false
PowerGlyph.ZIndex = 162
PowerGlyph.Parent = PowerBtn

local glyphOuter = Instance.new("Frame")
glyphOuter.AnchorPoint = Vector2.new(0.5, 0.5)
glyphOuter.Position = UDim2.new(0.5, 0, 0.5, 1)
glyphOuter.Size = UDim2.new(0, 15, 0, 15)
glyphOuter.BackgroundTransparency = 1
glyphOuter.BorderSizePixel = 0
glyphOuter.ZIndex = 162
glyphOuter.Parent = PowerGlyph
round(glyphOuter, PILL)
local glyphStroke = border(glyphOuter, INK, 2.2, 0)

local glyphCut = Instance.new("Frame")
glyphCut.AnchorPoint = Vector2.new(0.5, 0)
glyphCut.Position = UDim2.new(0.5, 0, 0, 0)
glyphCut.Size = UDim2.new(0, 6, 0, 7)
glyphCut.BackgroundColor3 = ACCENT
glyphCut.BorderSizePixel = 0
glyphCut.ZIndex = 163
glyphCut.Parent = PowerGlyph

local glyphStem = Instance.new("Frame")
glyphStem.AnchorPoint = Vector2.new(0.5, 0)
glyphStem.Position = UDim2.new(0.5, 0, 0, 0)
glyphStem.Size = UDim2.new(0, 2.4, 0, 9)
glyphStem.BackgroundColor3 = INK
glyphStem.BorderSizePixel = 0
glyphStem.ZIndex = 164
glyphStem.Parent = PowerGlyph
round(glyphStem, PILL)

local NotifDot = Instance.new("Frame")
NotifDot.Name = "NotifDot"
NotifDot.AnchorPoint = Vector2.new(1, 0)
NotifDot.Position = UDim2.new(1, 1, 0, -1)
NotifDot.Size = UDim2.new(0, 9, 0, 9)
NotifDot.BackgroundColor3 = NOTIF_RED
NotifDot.BorderSizePixel = 0
NotifDot.Visible = false
NotifDot.Active = false
NotifDot.ZIndex = 166
NotifDot.Parent = PowerBtn
round(NotifDot, PILL)
border(NotifDot, BG, 1.5, 0)

-- Toast notifikasi pesan di samping PowerBtn
local ToastHolder = Instance.new("Frame")
ToastHolder.Name = "ToastHolder"
ToastHolder.Position = UDim2.new(0, CONFIG.LockedPanelPos.X + 50, 0, CONFIG.LockedPanelPos.Y + 8)
ToastHolder.Size = UDim2.new(0, 270, 0, 34)
ToastHolder.BackgroundTransparency = 1
ToastHolder.BorderSizePixel = 0
ToastHolder.ClipsDescendants = true
ToastHolder.Visible = false
ToastHolder.Active = false
ToastHolder.ZIndex = 158
ToastHolder.Parent = ScreenGui

local ToastBubble = Instance.new("Frame")
ToastBubble.Name = "ToastBubble"
ToastBubble.AnchorPoint = Vector2.new(0, 0.5)
ToastBubble.Position = UDim2.new(0, 0, 0.5, 0)
ToastBubble.Size = UDim2.new(0, 0, 0, 30)
ToastBubble.AutomaticSize = Enum.AutomaticSize.X
ToastBubble.BackgroundColor3 = AI_BLOCK
ToastBubble.BorderSizePixel = 0
ToastBubble.Active = false
ToastBubble.ZIndex = 159
ToastBubble.Parent = ToastHolder
round(ToastBubble, 12)
pad(ToastBubble, 10, 10, 5, 5)
local toastStroke = border(ToastBubble, ACCENT, 1, 0.55)

local toastLimit = Instance.new("UISizeConstraint")
toastLimit.MaxSize = Vector2.new(258, 34)
toastLimit.Parent = ToastBubble

local ToastLabel = Instance.new("TextLabel")
ToastLabel.Name = "ToastLabel"
ToastLabel.Size = UDim2.new(0, 0, 1, 0)
ToastLabel.AutomaticSize = Enum.AutomaticSize.X
ToastLabel.BackgroundTransparency = 1
ToastLabel.BorderSizePixel = 0
ToastLabel.TextColor3 = TEXT_MAIN
ToastLabel.Font = Enum.Font.Gotham
ToastLabel.TextSize = 12
ToastLabel.RichText = true
ToastLabel.TextTruncate = Enum.TextTruncate.AtEnd
ToastLabel.Text = ""
ToastLabel.Active = false
ToastLabel.ZIndex = 160
ToastLabel.Parent = ToastBubble

local toastLabelLimit = Instance.new("UISizeConstraint")
toastLabelLimit.MaxSize = Vector2.new(238, 24)
toastLabelLimit.Parent = ToastLabel

local ToastScale = Instance.new("UIScale")
ToastScale.Scale = 0.2
ToastScale.Parent = ToastBubble

-- Header sejajar PowerBtn (tanpa tombol resize)
local Header = Instance.new("Frame")
Header.Size = UDim2.new(1, -56, 0, 34)
Header.Position = UDim2.new(0, 48, 0, 8)
Header.BackgroundColor3 = BAR
Header.BorderSizePixel = 0
Header.Active = false
Header.ZIndex = 102
Header.Parent = Panel
round(Header, PILL)
border(Header, LINE, 1, 0.72)

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -24, 1, 0)
Title.Position = UDim2.new(0, 14, 0, 0)
Title.BackgroundTransparency = 1
Title.BorderSizePixel = 0
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Font = Enum.Font.GothamBold
Title.TextSize = 12
Title.TextColor3 = TEXT_MAIN
Title.Text = "NEXUS CHAT"
Title.Active = false
Title.ZIndex = 104
Title.Parent = Header

-- Messages (disisakan ruang 22px di bawah untuk typing bubble)
local List = Instance.new("ScrollingFrame")
List.Size = UDim2.new(1, -16, 1, -122)
List.Position = UDim2.new(0, 8, 0, 48)
List.BackgroundTransparency = 1
List.BorderSizePixel = 0
List.ClipsDescendants = true
List.ScrollBarThickness = 3
List.ScrollBarImageColor3 = ACCENT
List.CanvasSize = UDim2.new(0, 0, 0, 0)
List.AutomaticCanvasSize = Enum.AutomaticSize.Y
List.Active = true
List.ZIndex = 94
List.Parent = Panel
pad(List, 3, 3, 2, 2)

local Layout = Instance.new("UIListLayout")
Layout.Padding = UDim.new(0, 6)
Layout.SortOrder = Enum.SortOrder.LayoutOrder
Layout.Parent = List

-- Gelembung bergerak + nama display saat ada yang mengetik
local TypingHolder = Instance.new("Frame")
TypingHolder.Name = "TypingHolder"
TypingHolder.Size = UDim2.new(1, -16, 0, 22)
TypingHolder.Position = UDim2.new(0, 8, 1, -72)
TypingHolder.BackgroundTransparency = 1
TypingHolder.BorderSizePixel = 0
TypingHolder.ClipsDescendants = true
TypingHolder.Visible = false
TypingHolder.Active = false
TypingHolder.ZIndex = 101
TypingHolder.Parent = Panel

local TypingBubble = Instance.new("Frame")
TypingBubble.Name = "TypingBubble"
TypingBubble.Size = UDim2.new(0, 0, 0, 20)
TypingBubble.AutomaticSize = Enum.AutomaticSize.X
TypingBubble.BackgroundColor3 = SURFACE_3
TypingBubble.BorderSizePixel = 0
TypingBubble.ZIndex = 102
TypingBubble.Parent = TypingHolder
round(TypingBubble, PILL)
pad(TypingBubble, 8, 9, 2, 2)
border(TypingBubble, ACCENT, 1, 0.65)

local typingFlow = Instance.new("UIListLayout")
typingFlow.FillDirection = Enum.FillDirection.Horizontal
typingFlow.VerticalAlignment = Enum.VerticalAlignment.Center
typingFlow.Padding = UDim.new(0, 5)
typingFlow.SortOrder = Enum.SortOrder.LayoutOrder
typingFlow.Parent = TypingBubble

local DotsFrame = Instance.new("Frame")
DotsFrame.Name = "DotsFrame"
DotsFrame.LayoutOrder = 1
DotsFrame.Size = UDim2.new(0, 22, 0, 12)
DotsFrame.BackgroundTransparency = 1
DotsFrame.BorderSizePixel = 0
DotsFrame.ZIndex = 103
DotsFrame.Parent = TypingBubble

local typingDots = {}
for i = 1, 3 do
	local dot = Instance.new("Frame")
	dot.Name = "Dot" .. i
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.new(0, (i - 1) * 7 + 4, 0.5, 0)
	dot.Size = UDim2.new(0, 5, 0, 5)
	dot.BackgroundColor3 = ACCENT
	dot.BorderSizePixel = 0
	dot.ZIndex = 104
	dot.Parent = DotsFrame
	round(dot, PILL)
	typingDots[i] = dot
end

local TypingName = Instance.new("TextLabel")
TypingName.Name = "TypingName"
TypingName.LayoutOrder = 2
TypingName.AutomaticSize = Enum.AutomaticSize.XY
TypingName.BackgroundTransparency = 1
TypingName.BorderSizePixel = 0
TypingName.RichText = true
TypingName.Font = Enum.Font.Gotham
TypingName.TextSize = 10.5
TypingName.TextColor3 = TEXT_SUB
TypingName.TextTruncate = Enum.TextTruncate.AtEnd
TypingName.Text = ""
TypingName.ZIndex = 103
TypingName.Parent = TypingBubble

local typingNameLimit = Instance.new("UISizeConstraint")
typingNameLimit.MaxSize = Vector2.new(235, 16)
typingNameLimit.Parent = TypingName

-- Input bar
local InputBar = Instance.new("Frame")
InputBar.Size = UDim2.new(1, -16, 0, 38)
InputBar.Position = UDim2.new(0, 8, 1, -46)
InputBar.BackgroundColor3 = BAR
InputBar.BorderSizePixel = 0
InputBar.Active = true
InputBar.ZIndex = 102
InputBar.Parent = Panel
round(InputBar, PILL)
border(InputBar, LINE, 1, 0.72)

local AIPill = Instance.new("TextLabel")
AIPill.Size = UDim2.new(0, 30, 0, 24)
AIPill.Position = UDim2.new(0, 7, 0.5, -12)
AIPill.BackgroundColor3 = ACCENT_CONT
AIPill.BorderSizePixel = 0
AIPill.TextColor3 = ON_ACC_CONT
AIPill.Font = Enum.Font.GothamBlack
AIPill.TextSize = 10
AIPill.Text = "AI"
AIPill.Visible = false
AIPill.ZIndex = 104
AIPill.Parent = InputBar
round(AIPill, PILL)

local ChatBox = Instance.new("TextBox")
ChatBox.Size = UDim2.new(1, -86, 1, 0)
ChatBox.Position = UDim2.new(0, 14, 0, 0)
ChatBox.BackgroundTransparency = 1
ChatBox.BorderSizePixel = 0
ChatBox.ClearTextOnFocus = false
ChatBox.TextXAlignment = Enum.TextXAlignment.Left
ChatBox.Font = Enum.Font.Gotham
ChatBox.TextSize = 12
ChatBox.TextColor3 = TEXT_MAIN
ChatBox.PlaceholderText = "Ketik pesan..."
ChatBox.PlaceholderColor3 = TEXT_SUB
ChatBox.Text = ""
ChatBox.ZIndex = 104
ChatBox.Parent = InputBar

local AIBtn = Instance.new("TextButton")
AIBtn.Size = UDim2.new(0, 30, 0, 30)
AIBtn.Position = UDim2.new(1, -70, 0.5, -15)
AIBtn.BackgroundColor3 = SURFACE_3
AIBtn.BorderSizePixel = 0
AIBtn.Text = "AI"
AIBtn.TextColor3 = ACCENT
AIBtn.Font = Enum.Font.GothamBlack
AIBtn.TextSize = 10
AIBtn.AutoButtonColor = false
AIBtn.ZIndex = 110
AIBtn.Parent = InputBar
round(AIBtn, PILL)

-- Tombol kirim: panah ke atas (bukan unicode)
local SendBtn = Instance.new("TextButton")
SendBtn.Size = UDim2.new(0, 30, 0, 30)
SendBtn.Position = UDim2.new(1, -34, 0.5, -15)
SendBtn.BackgroundColor3 = ACCENT
SendBtn.BorderSizePixel = 0
SendBtn.Text = ""
SendBtn.AutoButtonColor = false
SendBtn.ZIndex = 110
SendBtn.Parent = InputBar
round(SendBtn, PILL)

local sendStem = Instance.new("Frame")
sendStem.AnchorPoint = Vector2.new(0.5, 0.5)
sendStem.Position = UDim2.new(0.5, 0, 0.56, 0)
sendStem.Size = UDim2.new(0, 2.5, 0, 12)
sendStem.BackgroundColor3 = INK
sendStem.BorderSizePixel = 0
sendStem.Active = false
sendStem.ZIndex = 111
sendStem.Parent = SendBtn
round(sendStem, PILL)

local sendLeft = Instance.new("Frame")
sendLeft.AnchorPoint = Vector2.new(0.5, 0.5)
sendLeft.Position = UDim2.new(0.5, -3.2, 0.5, -3.2)
sendLeft.Size = UDim2.new(0, 2.5, 0, 8.5)
sendLeft.Rotation = 45
sendLeft.BackgroundColor3 = INK
sendLeft.BorderSizePixel = 0
sendLeft.Active = false
sendLeft.ZIndex = 112
sendLeft.Parent = SendBtn
round(sendLeft, PILL)

local sendRight = Instance.new("Frame")
sendRight.AnchorPoint = Vector2.new(0.5, 0.5)
sendRight.Position = UDim2.new(0.5, 3.2, 0.5, -3.2)
sendRight.Size = UDim2.new(0, 2.5, 0, 8.5)
sendRight.Rotation = -45
sendRight.BackgroundColor3 = INK
sendRight.BorderSizePixel = 0
sendRight.Active = false
sendRight.ZIndex = 112
sendRight.Parent = SendBtn
round(sendRight, PILL)

local function refreshUserCount()
	activeUsers[CLIENT_ID] = os.clock()
	local now = os.clock()
	for sid, lastSeen in pairs(activeUsers) do
		if (now - lastSeen) > CONFIG.ActiveWindowSec then
			activeUsers[sid] = nil
		end
	end
end

local function refreshTypingIndicator()
	local now = os.clock()
	local names = {}
	for sid, info in pairs(typingUsers) do
		if (now - info.at) > CONFIG.TypingTTL then
			typingUsers[sid] = nil
		elseif sid ~= CLIENT_ID then
			table.insert(names, { sid = sid, name = info.name })
		end
	end

	if #names == 0 then
		TypingHolder.Visible = false
		return
	end

	TypingHolder.Visible = true
	if #names == 1 then
		local n = escapeRich(names[1].name)
		local col = nameHex(names[1].sid, false)
		TypingName.Text = string.format('<font color="%s"><b>%s</b></font> mengetik', col, n)
	elseif #names == 2 then
		local n1 = escapeRich(names[1].name)
		local n2 = escapeRich(names[2].name)
		TypingName.Text = string.format('<b>%s</b> &amp; <b>%s</b> mengetik', n1, n2)
	else
		TypingName.Text = string.format('<b>%d orang</b> mengetik', #names)
	end
end

-- Animasi gelembung titik bergerak
task.spawn(function()
	while ScreenGui.Parent do
		if TypingHolder.Visible and isOpen then
			local t = os.clock()
			for i, dot in ipairs(typingDots) do
				local wave = math.sin((t * 7.5) - (i * 0.9))
				local yOff = -wave * 2.8
				local scale = 0.78 + (math.max(0, wave) * 0.42)
				dot.Position = UDim2.new(0, (i - 1) * 7 + 4, 0.5 + (yOff / 14), 0)
				dot.Size = UDim2.new(0, 5 * scale, 0, 5 * scale)
				dot.BackgroundTransparency = 0.35 - (math.max(0, wave) * 0.35)
			end
		end
		task.wait(0.04)
	end
end)

local function syncNotifDot()
	NotifDot.Visible = (not isOpen) and hasUnread
end

local function hideToastImmediate()
	toastSeq += 1
	ToastHolder.Visible = false
	ToastScale.Scale = 0.2
	ToastBubble.Position = UDim2.new(0, -18, 0.5, 0)
end

local function showToast(senderName, content, isAI)
	if isOpen then return end
	toastSeq += 1
	local seq = toastSeq

	local cleanName = escapeRich(senderName or "Player")
	local cleanText = escapeRich(content or "")
	if #cleanText > 64 then
		cleanText = cleanText:sub(1, 64) .. "..."
	end

	if isAI then
		ToastLabel.Text = '<font color="#a8c7fa"><b>AI</b></font>  ' .. cleanText
	else
		ToastLabel.Text = string.format('<font color="#a8c7fa"><b>[%s]</b></font> %s', cleanName, cleanText)
	end

	ToastHolder.Position = UDim2.new(0, CONFIG.LockedPanelPos.X + 50, 0, CONFIG.LockedPanelPos.Y + 8)
	ToastHolder.Visible = true
	ToastBubble.Position = UDim2.new(0, -24, 0.5, 0)
	ToastBubble.BackgroundTransparency = 0.65
	ToastLabel.TextTransparency = 0.65
	toastStroke.Transparency = 0.9
	ToastScale.Scale = 0.35

	TweenService:Create(ToastBubble, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		Position = UDim2.new(0, 6, 0.5, 0),
		BackgroundTransparency = 0,
	}):Play()
	TweenService:Create(ToastLabel, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		TextTransparency = 0,
	}):Play()
	TweenService:Create(ToastScale, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		Scale = 1,
	}):Play()
	TweenService:Create(toastStroke, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		Transparency = 0.55,
	}):Play()

	task.delay(CONFIG.ToastDurationSec, function()
		if toastSeq ~= seq or isOpen then return end
		local tPos = TweenService:Create(ToastBubble, TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
			Position = UDim2.new(0, -28, 0.5, 0),
			BackgroundTransparency = 0.85,
		})
		local tLbl = TweenService:Create(ToastLabel, TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
			TextTransparency = 0.85,
		})
		local tScale = TweenService:Create(ToastScale, TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
			Scale = 0.25,
		})
		local tStroke = TweenService:Create(toastStroke, TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
			Transparency = 1,
		})
		tPos:Play()
		tLbl:Play()
		tScale:Play()
		tStroke:Play()
		tScale.Completed:Connect(function()
			if toastSeq == seq and not isOpen then
				ToastHolder.Visible = false
			end
		end)
	end)
end

local function syncPowerVisual()
	if isOpen then
		PowerBtn.BackgroundColor3 = ACCENT
		glyphCut.BackgroundColor3 = ACCENT
		glyphStroke.Color = INK
		glyphStem.BackgroundColor3 = INK
		PowerIcon.ImageColor3 = Color3.fromRGB(255, 255, 255)
		PowerIcon.ImageTransparency = 0
		powerStroke.Transparency = 0.35
	else
		PowerBtn.BackgroundColor3 = SURFACE_3
		glyphCut.BackgroundColor3 = SURFACE_3
		glyphStroke.Color = ACCENT
		glyphStem.BackgroundColor3 = ACCENT
		PowerIcon.ImageColor3 = ACCENT
		PowerIcon.ImageTransparency = 0.25
		powerStroke.Transparency = 0.15
	end
	syncNotifDot()
end

task.spawn(function()
	local ok = pcall(function()
		if not PowerIcon.IsLoaded then
			PowerIcon.Loaded:Wait()
		end
	end)
	if ok and PowerIcon.IsLoaded and PowerIcon.ImageContent then
		PowerGlyph.Visible = false
	end
end)

local function refreshAI()
	AIPill.Visible = aiMode
	if aiMode then
		ChatBox.Position = UDim2.new(0, 42, 0, 0)
		ChatBox.Size = UDim2.new(1, -118, 1, 0)
		AIBtn.BackgroundColor3 = ACCENT
		AIBtn.TextColor3 = INK
	else
		ChatBox.Position = UDim2.new(0, 14, 0, 0)
		ChatBox.Size = UDim2.new(1, -86, 1, 0)
		AIBtn.BackgroundColor3 = SURFACE_3
		AIBtn.TextColor3 = ACCENT
	end
end

local function setOpen(state)
	if isAnimatingOpen then return end
	isOpen = state
	if isOpen then
		hasUnread = false
		hideToastImmediate()
	end
	syncPowerVisual()
	isAnimatingOpen = true

	local basePos = CONFIG.LockedPanelPos
	local suckPos = Vector2.new(basePos.X + 8, basePos.Y + 8)

	if isOpen then
		Panel.Visible = true
		Panel.Position = UDim2.new(0, suckPos.X, 0, suckPos.Y)
		PanelScale.Scale = 0.08
		Panel.BackgroundTransparency = 0.75
		local t1 = TweenService:Create(Panel, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
			Position = UDim2.new(0, basePos.X, 0, basePos.Y),
			BackgroundTransparency = 0.04,
		})
		local t2 = TweenService:Create(PanelScale, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
			Scale = 1,
		})
		t1:Play()
		t2:Play()
		t2.Completed:Connect(function()
			isAnimatingOpen = false
		end)
	else
		local t1 = TweenService:Create(Panel, TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
			Position = UDim2.new(0, suckPos.X, 0, suckPos.Y),
			BackgroundTransparency = 0.85,
		})
		local t2 = TweenService:Create(PanelScale, TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
			Scale = 0.05,
		})
		t1:Play()
		t2:Play()
		t2.Completed:Connect(function()
			if not isOpen then
				Panel.Visible = false
			end
			isAnimatingOpen = false
		end)
	end
end

PowerBtn.MouseButton1Click:Connect(function()
	setOpen(not isOpen)
end)

RunService.RenderStepped:Connect(function()
	if not isAnimatingOpen then
		Panel.Position = UDim2.new(0, CONFIG.LockedPanelPos.X, 0, CONFIG.LockedPanelPos.Y)
	end
	PowerBtn.Position = UDim2.new(0, CONFIG.LockedPanelPos.X + 8, 0, CONFIG.LockedPanelPos.Y + 8)
	ToastHolder.Position = UDim2.new(0, CONFIG.LockedPanelPos.X + 50, 0, CONFIG.LockedPanelPos.Y + 8)
end)

local function isFriend(uidNum)
	if not uidNum or uidNum == LocalPlayer.UserId then return false end
	if friendCache[uidNum] ~= nil then return friendCache[uidNum] end
	local ok, res = pcall(function() return LocalPlayer:IsFriendsWith(uidNum) end)
	local v = ok and res == true or false
	friendCache[uidNum] = v
	return v
end

local function makeBlock(parent, text, bgColor, textColor, strokeColor)
	local box = Instance.new("Frame")
	box.Size = UDim2.new(0, 0, 0, 0)
	box.AutomaticSize = Enum.AutomaticSize.XY
	box.BackgroundColor3 = bgColor
	box.BorderSizePixel = 0
	box.LayoutOrder = 2
	box.ZIndex = 96
	box.Parent = parent
	round(box, 12)
	pad(box, 9, 9, 5, 5)
	if strokeColor then
		border(box, strokeColor, 1, 0.55)
	end

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0, 0, 0, 0)
	lbl.AutomaticSize = Enum.AutomaticSize.XY
	lbl.BackgroundTransparency = 1
	lbl.BorderSizePixel = 0
	lbl.TextColor3 = textColor
	lbl.Font = Enum.Font.Gotham
	lbl.TextSize = 12
	lbl.TextWrapped = true
	lbl.RichText = true
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextYAlignment = Enum.TextYAlignment.Top
	lbl.Text = text
	lbl.ZIndex = 97
	lbl.Parent = box

	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(272, math.huge)
	limit.Parent = lbl

	return box
end

local function appendLine(name, text, isSys, isSelf, friend, isAI, senderKey, isAIMention)
	msgOrder += 1
	local row = Instance.new("Frame")
	row.LayoutOrder = msgOrder
	row.Size = UDim2.new(1, -6, 0, 0)
	row.AutomaticSize = Enum.AutomaticSize.Y
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.ZIndex = 95
	row.Parent = List

	local flow = Instance.new("UIListLayout")
	flow.FillDirection = Enum.FillDirection.Horizontal
	flow.Wraps = true
	flow.Padding = UDim.new(0, 5)
	flow.SortOrder = Enum.SortOrder.LayoutOrder
	flow.VerticalAlignment = Enum.VerticalAlignment.Center
	flow.Parent = row

	local cleanName = escapeRich(name)
	local cleanText = escapeRich(text)

	if isSys then
		local lbl = Instance.new("TextLabel")
		lbl.LayoutOrder = 1
		lbl.AutomaticSize = Enum.AutomaticSize.XY
		lbl.BackgroundTransparency = 1
		lbl.BorderSizePixel = 0
		lbl.RichText = true
		lbl.Font = Enum.Font.Gotham
		lbl.TextSize = 11
		lbl.TextColor3 = TEXT_SUB
		lbl.Text = "<i>" .. cleanText .. "</i>"
		lbl.ZIndex = 96
		lbl.Parent = row
	elseif isAI then
		makeBlock(
			row,
			'<font color="#a8c7fa"><b>AI</b></font>  ' .. cleanText,
			AI_BLOCK,
			TEXT_MAIN,
			ACCENT
		)
	else
		local tag = friend and ' <font color="#ffd43b"><b>[FRIEND]</b></font>' or ""
		local headerText = string.format('<font color="%s"><b>[%s]</b></font>%s:', nameHex(senderKey or cleanName, isSelf), cleanName, tag)

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Name = "DisplayName"
		nameLbl.LayoutOrder = 1
		nameLbl.AutomaticSize = Enum.AutomaticSize.XY
		nameLbl.BackgroundTransparency = 1
		nameLbl.BorderSizePixel = 0
		nameLbl.RichText = true
		nameLbl.Font = Enum.Font.Gotham
		nameLbl.TextSize = 12
		nameLbl.TextColor3 = TEXT_MAIN
		nameLbl.Text = headerText
		nameLbl.ZIndex = 96
		nameLbl.Parent = row

		if isAIMention then
			local blockBg = isSelf and ACCENT_CONT or OTHER_AI_BLOCK
			makeBlock(row, cleanText, blockBg, ON_ACC_CONT, ACCENT)
		else
			local plain = Instance.new("TextLabel")
			plain.Name = "MessageText"
			plain.LayoutOrder = 2
			plain.AutomaticSize = Enum.AutomaticSize.XY
			plain.BackgroundTransparency = 1
			plain.BorderSizePixel = 0
			plain.TextColor3 = TEXT_MAIN
			plain.Font = Enum.Font.Gotham
			plain.TextSize = 12
			plain.TextWrapped = true
			plain.RichText = true
			plain.Text = cleanText
			plain.ZIndex = 96
			plain.Parent = row
		end
	end

	local children = {}
	for _, ch in ipairs(List:GetChildren()) do
		if ch:IsA("Frame") then table.insert(children, ch) end
	end
	if #children > CONFIG.MaxMessages then
		table.sort(children, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
		for i = 1, (#children - CONFIG.MaxMessages) do children[i]:Destroy() end
	end
	task.defer(function() List.CanvasPosition = Vector2.new(0, List.AbsoluteCanvasSize.Y) end)
end

local function httpReq(opts)
	local fn = request or http_request or (http and http.request) or (syn and syn.request) or (delta and delta.request)
	if type(fn) ~= "function" then return nil end
	local ok, res = pcall(fn, opts)
	return ok and res or nil
end

local function sbHeaders(ret)
	local h = {
		["apikey"] = CONFIG.AnonKey,
		["Authorization"] = "Bearer " .. CONFIG.AnonKey,
		["Content-Type"] = "application/json",
	}
	if ret then h["Prefer"] = "return=representation" end
	return h
end

local function consumeRow(row, countUnread)
	if type(row) ~= "table" then return end
	local id = tonumber(row.id) or 0
	if id > lastRowId then lastRowId = id end
	local uid = tostring(row.msg_uid or id)
	if seenUids[uid] then return end
	seenUids[uid] = true

	local sid = tostring(row.sender_id or "")
	local isAI = (sid == AI_SENDER_ID) or (sid:sub(1, 9) == "nexus_ai_")
	local isSelf = (sid == CLIENT_ID)
	local uidNum = tonumber(sid:match("^(%d+)_"))
	local friend = (not isSelf and not isAI) and isFriend(uidNum) or false

	if not isAI and sid ~= "" then
		activeUsers[sid] = os.clock()
		refreshUserCount()
	end

	local content = tostring(row.content or "")
	if content == "__ping__" then return end

	if content == "__typing__" then
		if not isSelf and not isAI and sid ~= "" then
			typingUsers[sid] = { name = tostring(row.sender_name or "Player"), at = os.clock() }
			refreshTypingIndicator()
		end
		return
	end

	if sid ~= "" then
		typingUsers[sid] = nil
		refreshTypingIndicator()
	end

	local isAIMention = (not isAI) and (content:match("^@[Aa][Ii]%s+") ~= nil)
	appendLine(row.sender_name or "Player", content, false, isSelf, friend, isAI, sid, isAIMention)

	if countUnread and (not isSelf) and (not isOpen) then
		hasUnread = true
		syncNotifDot()
		showToast(row.sender_name or "Player", content, isAI)
	end
end

local function postRow(senderId, senderName, content, cb, silent)
	local uid = senderId .. "_" .. HttpService:GenerateGUID(false)
	local payload = { msg_uid = uid, room_id = ROOM_ID, sender_id = senderId, sender_name = senderName, content = content }
	task.spawn(function()
		local res = httpReq({
			Url = CONFIG.SupabaseUrl .. "/rest/v1/" .. CONFIG.TableName,
			Method = "POST",
			Headers = sbHeaders(true),
			Body = HttpService:JSONEncode(payload),
		})
		if res and (res.StatusCode == 200 or res.StatusCode == 201) then
			local ok, rows = pcall(function() return HttpService:JSONDecode(res.Body) end)
			if not silent and ok and type(rows) == "table" and rows[1] then consumeRow(rows[1], false) end
			if cb then cb(true) end
		else
			if not silent then appendLine("System", "Gagal kirim (" .. tostring(res and res.StatusCode or "no resp") .. ")", true) end
			if cb then cb(false) end
		end
	end)
end

local function broadcastTyping()
	local now = os.clock()
	if (now - lastTypingSent) < CONFIG.TypingDebounce then return end
	lastTypingSent = now
	postRow(CLIENT_ID, LocalPlayer.DisplayName, "__typing__", nil, true)
end

local function askAI(prompt)
	if aiBusy then return end
	aiBusy = true
	task.spawn(function()
		local res = httpReq({
			Url = CONFIG.SupabaseUrl .. "/functions/v1/" .. CONFIG.EdgeFunctionName,
			Method = "POST",
			Headers = {
				["apikey"] = CONFIG.AnonKey,
				["Authorization"] = "Bearer " .. CONFIG.AnonKey,
				["Content-Type"] = "application/json",
			},
			Body = HttpService:JSONEncode({
				prompt = prompt,
				model = CONFIG.AIModel,
			}),
		})
		aiBusy = false
		if res and res.StatusCode == 200 and res.Body then
			local ok, data = pcall(function() return HttpService:JSONDecode(res.Body) end)
			local reply = ok and data and data.reply
			if type(reply) == "string" and reply ~= "" then
				postRow(AI_SENDER_ID, "AI", reply:gsub("^%s+", ""):gsub("%s+$", ""))
			end
		elseif res then
			appendLine("System", "AI error (" .. tostring(res.StatusCode) .. ")", true)
		end
	end)
end

local function send()
	local raw = ChatBox.Text:gsub("^%s+", ""):gsub("%s+$", "")
	if raw == "" then return end
	local useAI = aiMode
	local prompt = raw:match("^@[Aa][Ii]%s+(.+)$")
	if prompt then useAI = true else prompt = raw end
	local content = useAI and ("@ai " .. prompt) or raw

	ChatBox.Text = ""
	lastTypingSent = 0
	if aiMode then aiMode = false; refreshAI() end

	postRow(CLIENT_ID, LocalPlayer.DisplayName, content, function(ok)
		if ok and useAI then askAI(prompt) end
	end)
end

AIBtn.MouseButton1Click:Connect(function()
	aiMode = not aiMode
	refreshAI()
	if aiMode then ChatBox:CaptureFocus() end
end)
SendBtn.MouseButton1Click:Connect(send)
ChatBox:GetPropertyChangedSignal("Text"):Connect(function()
	if ChatBox.Text:gsub("%s+", "") ~= "" then
		broadcastTyping()
	end
end)
ChatBox.FocusLost:Connect(function(enter) if enter then send() end end)

task.spawn(function()
	refreshUserCount()
	postRow(CLIENT_ID, LocalPlayer.DisplayName, "__ping__", nil, true)
	while ScreenGui.Parent do
		task.wait(CONFIG.PresenceInterval)
		refreshUserCount()
		postRow(CLIENT_ID, LocalPlayer.DisplayName, "__ping__", nil, true)
	end
end)

task.spawn(function()
	while ScreenGui.Parent do
		local base = CONFIG.SupabaseUrl .. "/rest/v1/" .. CONFIG.TableName
		local q = not bootstrapped
			and string.format("?room_id=eq.%s&order=id.desc&limit=%d", HttpService:UrlEncode(ROOM_ID), CONFIG.FetchLimit)
			or string.format("?room_id=eq.%s&id=gt.%d&order=id.asc&limit=%d", HttpService:UrlEncode(ROOM_ID), lastRowId, CONFIG.FetchLimit)
		local res = httpReq({ Url = base .. q, Method = "GET", Headers = sbHeaders(false) })
		if res and res.StatusCode == 200 and res.Body then
			local ok, rows = pcall(function() return HttpService:JSONDecode(res.Body) end)
			if ok and type(rows) == "table" then
				if not bootstrapped then
					for i = #rows, 1, -1 do consumeRow(rows[i], false) end
					bootstrapped = true
				else
					for _, r in ipairs(rows) do consumeRow(r, true) end
				end
			end
		end
		refreshUserCount()
		refreshTypingIndicator()
		task.wait(CONFIG.PollInterval)
	end
end)

syncPowerVisual()
Panel.Size = UDim2.new(0, 326, 0, CONFIG.PanelHeight) 
