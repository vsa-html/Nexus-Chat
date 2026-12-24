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
	CompactMaxMessages = 6,
	FetchLimit = 30,
	LockedPanelPos = Vector2.new(12, 78),
	ToastDurationSec = 4,
	PowerIconAssetId = "rbxassetid://161726367272",
	CompactWidth = 286,
	CompactHeight = 44,
	CompactTopY = 26,
}

local PALETTE = { "#a8c7fa", "#74c0fc", "#63e6be", "#ffa94d", "#e599f7", "#a9e34b" }

local PILL = UDim.new(0.5, 0)
local BG = Color3.fromRGB(20, 18, 24)
local BAR = Color3.fromRGB(33, 31, 38)
local SURFACE_3 = Color3.fromRGB(43, 41, 48)
local INK = Color3.fromRGB(6, 46, 111)
local ACCENT = Color3.fromRGB(168, 199, 250)
local TEXT_MAIN = Color3.fromRGB(230, 224, 233)
local TEXT_SUB = Color3.fromRGB(202, 196, 208)
local LINE = Color3.fromRGB(73, 69, 79)
local TOAST_BG = Color3.fromRGB(43, 41, 48)
local NOTIF_RED = Color3.fromRGB(239, 68, 68)

local ROOM_ID = CONFIG.ChannelPrefix .. CONFIG.ServerId
local CLIENT_ID = tostring(LocalPlayer.UserId) .. "_" .. HttpService:GenerateGUID(false):sub(1, 6)

local isOpen = true
local isSpectating = false
local spectateIndex = 1
local targetPlayer = nil
local headsitActive = false
local hasUnread = false
local lastRowId = 0
local bootstrapped = false
local seenUids = {}
local friendCache = {}
local colorCache = {}
local activeUsers = {}
local typingUsers = {}
local msgOrder = 0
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

local CompactCapsule = Instance.new("Frame")
CompactCapsule.Name = "CompactCapsule"
CompactCapsule.AnchorPoint = Vector2.new(0.5, 0)
CompactCapsule.Position = UDim2.new(0.5, 0, 0, CONFIG.CompactTopY)
CompactCapsule.Size = UDim2.new(0, CONFIG.CompactWidth, 0, CONFIG.CompactHeight)
CompactCapsule.BackgroundColor3 = BAR
CompactCapsule.BorderSizePixel = 0
CompactCapsule.Active = true
CompactCapsule.ZIndex = 162
CompactCapsule.Parent = ScreenGui
round(CompactCapsule, PILL)
border(CompactCapsule, LINE, 1.2, 0.35)

local PowerBtn = Instance.new("TextButton")
PowerBtn.Name = "PowerBtn"
PowerBtn.Size = UDim2.new(0, 32, 0, 32)
PowerBtn.Position = UDim2.new(0, 6, 0.5, -16)
PowerBtn.BackgroundColor3 = ACCENT
PowerBtn.BorderSizePixel = 0
PowerBtn.Text = ""
PowerBtn.AutoButtonColor = false
PowerBtn.ZIndex = 165
PowerBtn.Parent = CompactCapsule
round(PowerBtn, PILL)
local powerStroke = border(PowerBtn, LINE, 1.2, 0.35)

local PowerIcon = Instance.new("ImageLabel")
PowerIcon.Name = "PowerIcon"
PowerIcon.AnchorPoint = Vector2.new(0.5, 0.5)
PowerIcon.Position = UDim2.new(0.5, 0, 0.5, 0)
PowerIcon.Size = UDim2.new(0, 24, 0, 24)
PowerIcon.BackgroundTransparency = 1
PowerIcon.BorderSizePixel = 0
PowerIcon.Image = CONFIG.PowerIconAssetId
PowerIcon.ScaleType = Enum.ScaleType.Fit
PowerIcon.Active = false
PowerIcon.ZIndex = 166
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
PowerGlyph.ZIndex = 165
PowerGlyph.Parent = PowerBtn

local glyphOuter = Instance.new("Frame")
glyphOuter.AnchorPoint = Vector2.new(0.5, 0.5)
glyphOuter.Position = UDim2.new(0.5, 0, 0.5, 1)
glyphOuter.Size = UDim2.new(0, 15, 0, 15)
glyphOuter.BackgroundTransparency = 1
glyphOuter.BorderSizePixel = 0
glyphOuter.ZIndex = 165
glyphOuter.Parent = PowerGlyph
round(glyphOuter, PILL)
local glyphStroke = border(glyphOuter, INK, 2.2, 0)

local glyphCut = Instance.new("Frame")
glyphCut.AnchorPoint = Vector2.new(0.5, 0)
glyphCut.Position = UDim2.new(0.5, 0, 0, 0)
glyphCut.Size = UDim2.new(0, 6, 0, 7)
glyphCut.BackgroundColor3 = ACCENT
glyphCut.BorderSizePixel = 0
glyphCut.ZIndex = 166
glyphCut.Parent = PowerGlyph

local glyphStem = Instance.new("Frame")
glyphStem.AnchorPoint = Vector2.new(0.5, 0)
glyphStem.Position = UDim2.new(0.5, 0, 0, 0)
glyphStem.Size = UDim2.new(0, 2.4, 0, 9)
glyphStem.BackgroundColor3 = INK
glyphStem.BorderSizePixel = 0
glyphStem.ZIndex = 167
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
NotifDot.ZIndex = 168
NotifDot.Parent = PowerBtn
round(NotifDot, PILL)
border(NotifDot, BG, 1.5, 0)

local ChatToggleBtn = Instance.new("TextButton")
ChatToggleBtn.Name = "ChatToggleBtn"
ChatToggleBtn.Size = UDim2.new(0, 32, 0, 32)
ChatToggleBtn.Position = UDim2.new(0, 42, 0.5, -16)
ChatToggleBtn.BackgroundColor3 = ACCENT
ChatToggleBtn.BorderSizePixel = 0
ChatToggleBtn.Text = ""
ChatToggleBtn.AutoButtonColor = false
ChatToggleBtn.ZIndex = 165
ChatToggleBtn.Parent = CompactCapsule
round(ChatToggleBtn, PILL)

local chatIconBody = Instance.new("Frame")
chatIconBody.AnchorPoint = Vector2.new(0.5, 0.5)
chatIconBody.Position = UDim2.new(0.5, 0, 0.46, 0)
chatIconBody.Size = UDim2.new(0, 14, 0, 10)
chatIconBody.BackgroundColor3 = INK
chatIconBody.BorderSizePixel = 0
chatIconBody.Active = false
chatIconBody.ZIndex = 166
chatIconBody.Parent = ChatToggleBtn
round(chatIconBody, 4)

local chatIconTail = Instance.new("Frame")
chatIconTail.AnchorPoint = Vector2.new(0.5, 0.5)
chatIconTail.Position = UDim2.new(0.36, 0, 0.78, 0)
chatIconTail.Size = UDim2.new(0, 5, 0, 5)
chatIconTail.Rotation = 45
chatIconTail.BackgroundColor3 = INK
chatIconTail.BorderSizePixel = 0
chatIconTail.Active = false
chatIconTail.ZIndex = 166
chatIconTail.Parent = ChatToggleBtn

local ScreenBtn = Instance.new("TextButton")
ScreenBtn.Name = "ScreenBtn"
ScreenBtn.Size = UDim2.new(0, 32, 0, 32)
ScreenBtn.Position = UDim2.new(0, 78, 0.5, -16)
ScreenBtn.BackgroundColor3 = SURFACE_3
ScreenBtn.BorderSizePixel = 0
ScreenBtn.Text = ""
ScreenBtn.AutoButtonColor = false
ScreenBtn.ZIndex = 165
ScreenBtn.Parent = CompactCapsule
round(ScreenBtn, PILL)

local screenBezel = Instance.new("Frame")
screenBezel.AnchorPoint = Vector2.new(0.5, 0.5)
screenBezel.Position = UDim2.new(0.5, 0, 0.45, 0)
screenBezel.Size = UDim2.new(0, 15, 0, 10)
screenBezel.BackgroundColor3 = ACCENT
screenBezel.BorderSizePixel = 0
screenBezel.Active = false
screenBezel.ZIndex = 166
screenBezel.Parent = ScreenBtn
round(screenBezel, 2.5)

local screenInner = Instance.new("Frame")
screenInner.AnchorPoint = Vector2.new(0.5, 0.5)
screenInner.Position = UDim2.new(0.5, 0, 0.5, 0)
screenInner.Size = UDim2.new(0, 11, 0, 6.5)
screenInner.BackgroundColor3 = BAR
screenInner.BorderSizePixel = 0
screenInner.Active = false
screenInner.ZIndex = 167
screenInner.Parent = ScreenBtn
round(screenInner, 1.5)

local screenStand = Instance.new("Frame")
screenStand.AnchorPoint = Vector2.new(0.5, 0.5)
screenStand.Position = UDim2.new(0.5, 0, 0.84, 0)
screenStand.Size = UDim2.new(0, 7, 0, 2.2)
screenStand.BackgroundColor3 = ACCENT
screenStand.BorderSizePixel = 0
screenStand.Active = false
screenStand.ZIndex = 166
screenStand.Parent = ScreenBtn
round(screenStand, PILL)

local CompactInputBg = Instance.new("Frame")
CompactInputBg.Name = "CompactInputBg"
CompactInputBg.Position = UDim2.new(0, 117, 0.5, -16)
CompactInputBg.Size = UDim2.new(0, 126, 0, 32)
CompactInputBg.BackgroundColor3 = SURFACE_3
CompactInputBg.BorderSizePixel = 0
CompactInputBg.Active = false
CompactInputBg.ZIndex = 163
CompactInputBg.Parent = CompactCapsule
round(CompactInputBg, PILL)

local ChatBox = Instance.new("TextBox")
ChatBox.Position = UDim2.new(0, 123, 0, 6)
ChatBox.Size = UDim2.new(0, 118, 0, 32)
ChatBox.BackgroundTransparency = 1
ChatBox.BorderSizePixel = 0
ChatBox.ClearTextOnFocus = false
ChatBox.TextXAlignment = Enum.TextXAlignment.Left
ChatBox.Font = Enum.Font.Gotham
ChatBox.TextSize = 11
ChatBox.TextColor3 = TEXT_MAIN
ChatBox.PlaceholderText = "Ketik pesan..."
ChatBox.PlaceholderColor3 = TEXT_SUB
ChatBox.Text = ""
ChatBox.ZIndex = 166
ChatBox.Parent = CompactCapsule

local SendBtn = Instance.new("TextButton")
SendBtn.Size = UDim2.new(0, 32, 0, 32)
SendBtn.Position = UDim2.new(1, -38, 0.5, -16)
SendBtn.BackgroundColor3 = ACCENT
SendBtn.BorderSizePixel = 0
SendBtn.Text = ""
SendBtn.AutoButtonColor = false
SendBtn.ZIndex = 166
SendBtn.Parent = CompactCapsule
round(SendBtn, PILL)

local sendStem = Instance.new("Frame")
sendStem.AnchorPoint = Vector2.new(0.5, 0.5)
sendStem.Position = UDim2.new(0.5, 0, 0.56, 0)
sendStem.Size = UDim2.new(0, 2.5, 0, 12)
sendStem.BackgroundColor3 = INK
sendStem.BorderSizePixel = 0
sendStem.Active = false
sendStem.ZIndex = 167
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
sendLeft.ZIndex = 168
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
sendRight.ZIndex = 168
sendRight.Parent = SendBtn
round(sendRight, PILL)

local ToastHolder = Instance.new("Frame")
ToastHolder.Name = "ToastHolder"
ToastHolder.AnchorPoint = Vector2.new(0.5, 0)
ToastHolder.Position = UDim2.new(0.5, 0, 0, CONFIG.CompactTopY + 50)
ToastHolder.Size = UDim2.new(0, 326, 0, 34)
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
ToastBubble.BackgroundColor3 = TOAST_BG
ToastBubble.BorderSizePixel = 0
ToastBubble.Active = false
ToastBubble.ZIndex = 159
ToastBubble.Parent = ToastHolder
round(ToastBubble, 12)
pad(ToastBubble, 10, 10, 5, 5)
local toastStroke = border(ToastBubble, ACCENT, 1, 0.55)

local toastLimit = Instance.new("UISizeConstraint")
toastLimit.MaxSize = Vector2.new(310, 34)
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
toastLabelLimit.MaxSize = Vector2.new(290, 24)
toastLabelLimit.Parent = ToastLabel

local ToastScale = Instance.new("UIScale")
ToastScale.Scale = 0.2
ToastScale.Parent = ToastBubble

local List = Instance.new("ScrollingFrame")
List.Name = "MessageList"
List.Position = UDim2.new(0, 14, 0, CONFIG.LockedPanelPos.Y)
List.Size = UDim2.new(0, 300, 0, 195)
List.BackgroundTransparency = 1
List.BorderSizePixel = 0
List.ClipsDescendants = true
List.ScrollBarThickness = 0
List.CanvasSize = UDim2.new(0, 0, 0, 0)
List.AutomaticCanvasSize = Enum.AutomaticSize.Y
List.Active = false
List.ScrollingEnabled = false
List.ZIndex = 94
List.Parent = ScreenGui
pad(List, 3, 3, 2, 2)

local Layout = Instance.new("UIListLayout")
Layout.Padding = UDim.new(0, 6)
Layout.SortOrder = Enum.SortOrder.LayoutOrder
Layout.Parent = List

-- SPECTATE HUD (BAWAH: NAMA / TP / HEADSIT) & TOMBOL KIRI-KANAN DI LAYAR
local SpecHud = Instance.new("Frame")
SpecHud.Name = "SpecHud"
SpecHud.AnchorPoint = Vector2.new(0.5, 1)
SpecHud.Position = UDim2.new(0.5, 0, 1, -18)
SpecHud.Size = UDim2.new(0, 286, 0, 42)
SpecHud.BackgroundColor3 = BG
SpecHud.BackgroundTransparency = 0.14
SpecHud.BorderSizePixel = 0
SpecHud.Visible = false
SpecHud.Active = true
SpecHud.ZIndex = 170
SpecHud.Parent = ScreenGui
round(SpecHud, PILL)
border(SpecHud, LINE, 1.2, 0.35)

local SpecNameLabel = Instance.new("TextLabel")
SpecNameLabel.Size = UDim2.new(0, 120, 1, 0)
SpecNameLabel.Position = UDim2.new(0, 14, 0, 0)
SpecNameLabel.BackgroundTransparency = 1
SpecNameLabel.Text = "Loading..."
SpecNameLabel.TextColor3 = TEXT_MAIN
SpecNameLabel.Font = Enum.Font.GothamBold
SpecNameLabel.TextSize = 11.5
SpecNameLabel.TextXAlignment = Enum.TextXAlignment.Left
SpecNameLabel.TextTruncate = Enum.TextTruncate.AtEnd
SpecNameLabel.Active = false
SpecNameLabel.ZIndex = 172
SpecNameLabel.Parent = SpecHud

local SpecTpBtn = Instance.new("TextButton")
SpecTpBtn.Size = UDim2.new(0, 42, 0, 30)
SpecTpBtn.Position = UDim2.new(1, -128, 0.5, -15)
SpecTpBtn.BackgroundColor3 = Color3.fromRGB(0, 170, 90)
SpecTpBtn.Text = "TP"
SpecTpBtn.TextColor3 = Color3.new(1, 1, 1)
SpecTpBtn.Font = Enum.Font.GothamBold
SpecTpBtn.TextSize = 11
SpecTpBtn.ZIndex = 172
SpecTpBtn.Parent = SpecHud
round(SpecTpBtn, PILL)

local SpecHeadsitBtn = Instance.new("TextButton")
SpecHeadsitBtn.Size = UDim2.new(0, 76, 0, 30)
SpecHeadsitBtn.Position = UDim2.new(1, -82, 0.5, -15)
SpecHeadsitBtn.BackgroundColor3 = Color3.fromRGB(230, 130, 10)
SpecHeadsitBtn.Text = "HEADSIT"
SpecHeadsitBtn.TextColor3 = Color3.new(1, 1, 1)
SpecHeadsitBtn.Font = Enum.Font.GothamBold
SpecHeadsitBtn.TextSize = 11
SpecHeadsitBtn.ZIndex = 172
SpecHeadsitBtn.Parent = SpecHud
round(SpecHeadsitBtn, PILL)

local SpecPrevBtn = Instance.new("TextButton")
SpecPrevBtn.Name = "SpecPrevBtn"
SpecPrevBtn.Size = UDim2.new(0, 55, 0, 65)
SpecPrevBtn.Position = UDim2.new(0, 50, 0.5, -32)
SpecPrevBtn.BackgroundColor3 = Color3.fromRGB(12, 12, 18)
SpecPrevBtn.BackgroundTransparency = 0.3
SpecPrevBtn.Text = "◄"
SpecPrevBtn.TextColor3 = Color3.new(1, 1, 1)
SpecPrevBtn.Font = Enum.Font.GothamBold
SpecPrevBtn.TextSize = 28
SpecPrevBtn.Visible = false
SpecPrevBtn.ZIndex = 172
SpecPrevBtn.Parent = ScreenGui
round(SpecPrevBtn, 14)
local prevAspect = Instance.new("UIAspectRatioConstraint")
prevAspect.AspectRatio = 0.85
prevAspect.Parent = SpecPrevBtn

local SpecNextBtn = Instance.new("TextButton")
SpecNextBtn.Name = "SpecNextBtn"
SpecNextBtn.Size = UDim2.new(0, 55, 0, 65)
SpecNextBtn.Position = UDim2.new(1, -105, 0.5, -32)
SpecNextBtn.BackgroundColor3 = Color3.fromRGB(12, 12, 18)
SpecNextBtn.BackgroundTransparency = 0.3
SpecNextBtn.Text = "►"
SpecNextBtn.TextColor3 = Color3.new(1, 1, 1)
SpecNextBtn.Font = Enum.Font.GothamBold
SpecNextBtn.TextSize = 28
SpecNextBtn.Visible = false
SpecNextBtn.ZIndex = 172
SpecNextBtn.Parent = ScreenGui
round(SpecNextBtn, 14)
local nextAspect = Instance.new("UIAspectRatioConstraint")
nextAspect.AspectRatio = 0.85
nextAspect.Parent = SpecNextBtn

local SpecExitBtn = Instance.new("TextButton")
SpecExitBtn.Size = UDim2.new(0, 28, 0, 28)
SpecExitBtn.AnchorPoint = Vector2.new(0.5, 0)
SpecExitBtn.Position = UDim2.new(0.5, 0, 0, CONFIG.CompactTopY + 48)
SpecExitBtn.BackgroundColor3 = Color3.fromRGB(170, 40, 40)
SpecExitBtn.Text = "X"
SpecExitBtn.TextColor3 = Color3.new(1, 1, 1)
SpecExitBtn.Font = Enum.Font.GothamBold
SpecExitBtn.TextSize = 12
SpecExitBtn.Visible = false
SpecExitBtn.ZIndex = 175
SpecExitBtn.Parent = ScreenGui
round(SpecExitBtn, PILL)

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
	for sid, info in pairs(typingUsers) do
		if (now - info.at) > CONFIG.TypingTTL then
			typingUsers[sid] = nil
		end
	end
end

local function syncNotifDot()
	NotifDot.Visible = (not isOpen) and hasUnread
end

local function hideToastImmediate()
	toastSeq += 1
	ToastHolder.Visible = false
	ToastScale.Scale = 0.2
	ToastBubble.Position = UDim2.new(0, -18, 0.5, 0)
end

local function showToast(senderName, content)
	if isOpen then return end
	toastSeq += 1
	local seq = toastSeq

	local cleanName = escapeRich(senderName or "Player")
	local cleanText = escapeRich(content or "")
	if #cleanText > 64 then
		cleanText = cleanText:sub(1, 64) .. "..."
	end

	ToastLabel.Text = string.format('<font color="#a8c7fa"><b>[%s]</b></font> %s', cleanName, cleanText)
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
		if toastSeq ~= seq then return end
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
			if toastSeq == seq then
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

local function syncHeadsitButton()
	if headsitActive then
		SpecHeadsitBtn.Text = "UNSIT"
		SpecHeadsitBtn.BackgroundColor3 = Color3.fromRGB(170, 40, 40)
	else
		SpecHeadsitBtn.Text = "HEADSIT"
		SpecHeadsitBtn.BackgroundColor3 = Color3.fromRGB(230, 130, 10)
	end
end

local function safeUnsit()
	headsitActive = false
	syncHeadsitButton()
	pcall(function()
		local char = LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hum and hrp and hum.Sit then
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
			hrp.CFrame = hrp.CFrame + Vector3.new(0, 5, 0)
			hum.Sit = false
		end
	end)
end

local function safeResetCam()
	pcall(function()
		local cam = workspace.CurrentCamera
		local char = LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if cam and hum then
			cam.CameraType = Enum.CameraType.Custom
			cam.CameraSubject = hum
		end
	end)
end

local function getSpectateList()
	local list = { LocalPlayer }
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			table.insert(list, plr)
		end
	end
	return list
end

local function updateSpectateTarget()
	local list = getSpectateList()
	if #list == 0 then return end
	if spectateIndex > #list then spectateIndex = 1 end
	if spectateIndex < 1 then spectateIndex = #list end
	targetPlayer = list[spectateIndex]
	if targetPlayer == LocalPlayer then
		safeResetCam()
		SpecNameLabel.Text = targetPlayer.DisplayName .. " (You)"
	else
		SpecNameLabel.Text = targetPlayer.DisplayName
	end
end

local function scrollToBottom()
	task.defer(function()
		local y = math.max(0, List.AbsoluteCanvasSize.Y - List.AbsoluteSize.Y)
		List.CanvasPosition = Vector2.new(0, y)
	end)
end

local function trimMessages(limit)
	local children = {}
	for _, ch in ipairs(List:GetChildren()) do
		if ch:IsA("Frame") then table.insert(children, ch) end
	end
	if #children > limit then
		table.sort(children, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
		for i = 1, (#children - limit) do
			children[i]:Destroy()
		end
	end
end

local function applyCompactListAlignment()
	local alignRight = isSpectating
	List.Active = false
	List.ScrollingEnabled = false
	List.Visible = isOpen

	if alignRight then
		List.AnchorPoint = Vector2.new(1, 1)
		List.Position = UDim2.new(1, -56, 1, -124)
		List.Size = UDim2.new(0, 260, 0, 175)
	else
		List.AnchorPoint = Vector2.new(0, 0)
		List.Position = UDim2.new(0, 14, 0, CONFIG.LockedPanelPos.Y)
		List.Size = UDim2.new(0, 300, 0, 195)
	end

	for _, row in ipairs(List:GetChildren()) do
		if row:IsA("Frame") then
			row.Active = false
			local flow = row:FindFirstChildOfClass("UIListLayout")
			if flow then
				flow.HorizontalAlignment = alignRight and Enum.HorizontalAlignment.Right or Enum.HorizontalAlignment.Left
			end
			for _, d in ipairs(row:GetDescendants()) do
				if d:IsA("GuiObject") then
					d.Active = false
				end
				if d:IsA("TextLabel") then
					d.TextXAlignment = alignRight and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left
				end
			end
		end
	end

	ScreenBtn.BackgroundColor3 = isSpectating and ACCENT or SURFACE_3
	screenBezel.BackgroundColor3 = isSpectating and INK or ACCENT
	screenInner.BackgroundColor3 = isSpectating and ACCENT or BAR
	screenStand.BackgroundColor3 = isSpectating and INK or ACCENT

	SpecHud.Visible = isSpectating
	SpecPrevBtn.Visible = isSpectating
	SpecNextBtn.Visible = isSpectating
	SpecExitBtn.Visible = isSpectating

	trimMessages(CONFIG.CompactMaxMessages)
	scrollToBottom()
end

local function stopSpectate()
	isSpectating = false
	safeUnsit()
	safeResetCam()
	applyCompactListAlignment()
end

local function applySpectateCamera()
	local cam = workspace.CurrentCamera
	if not cam then return end
	if not isSpectating then
		safeResetCam()
		return
	end

	if not targetPlayer or not targetPlayer.Parent then
		stopSpectate()
		return
	end

	if targetPlayer == LocalPlayer then
		SpecNameLabel.Text = targetPlayer.DisplayName .. " (You)"
		safeResetCam()
		return
	end

	local char = targetPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if char and hum and hum.Health > 0 then
		SpecNameLabel.Text = targetPlayer.DisplayName
		if cam.CameraSubject ~= hum then
			cam.CameraType = Enum.CameraType.Custom
			cam.CameraSubject = hum
		end

		if headsitActive then
			local head = char:FindFirstChild("Head")
			local myChar = LocalPlayer.Character
			local myHrp = myChar and myChar:FindFirstChild("HumanoidRootPart")
			local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
			if head and myHrp and myHum and myHum.Health > 0 then
				myHrp.CFrame = head.CFrame * CFrame.new(0, 0.6, 0.35)
				myHum.Sit = true
			else
				safeUnsit()
			end
		end
	else
		SpecNameLabel.Text = "Waiting " .. targetPlayer.DisplayName .. "..."
		if headsitActive then
			safeUnsit()
		end
	end
end

PowerBtn.MouseButton1Click:Connect(function()
	isOpen = not isOpen
	if isOpen then
		hasUnread = false
		hideToastImmediate()
	end
	syncPowerVisual()
	applyCompactListAlignment()
end)

ChatToggleBtn.MouseButton1Click:Connect(function()
	isOpen = not isOpen
	if isOpen then
		hasUnread = false
		hideToastImmediate()
	end
	syncPowerVisual()
	applyCompactListAlignment()
end)

ScreenBtn.MouseButton1Click:Connect(function()
	if isSpectating then
		stopSpectate()
	else
		local list = getSpectateList()
		if #list == 0 then return end
		isSpectating = true
		spectateIndex = #list >= 2 and 2 or 1
		updateSpectateTarget()
		applyCompactListAlignment()
		applySpectateCamera()
	end
end)

SpecPrevBtn.MouseButton1Click:Connect(function()
	if not isSpectating then return end
	safeUnsit()
	spectateIndex -= 1
	updateSpectateTarget()
end)

SpecNextBtn.MouseButton1Click:Connect(function()
	if not isSpectating then return end
	safeUnsit()
	spectateIndex += 1
	updateSpectateTarget()
end)

SpecHeadsitBtn.MouseButton1Click:Connect(function()
	if not isSpectating or not targetPlayer or targetPlayer == LocalPlayer then return end
	if headsitActive then
		safeUnsit()
	else
		headsitActive = true
		syncHeadsitButton()
	end
end)

SpecTpBtn.MouseButton1Click:Connect(function()
	if not isSpectating or not targetPlayer or targetPlayer == LocalPlayer then return end
	local tChar = targetPlayer.Character
	local tHrp = tChar and tChar:FindFirstChild("HumanoidRootPart")
	if tHrp then
		pcall(function()
			safeUnsit()
			local myChar = LocalPlayer.Character
			local myHrp = myChar and myChar:FindFirstChild("HumanoidRootPart")
			if myHrp then
				myHrp.CFrame = tHrp.CFrame * CFrame.new(0, 2, 0)
			end
			stopSpectate()
		end)
	end
end)

SpecExitBtn.MouseButton1Click:Connect(stopSpectate)

RunService.RenderStepped:Connect(function()
	if isSpectating then
		applySpectateCamera()
	end
end)

local function isFriend(uidNum)
	if not uidNum or uidNum == LocalPlayer.UserId then return false end
	if friendCache[uidNum] ~= nil then return friendCache[uidNum] end
	local ok, res = pcall(function() return LocalPlayer:IsFriendsWith(uidNum) end)
	local v = ok and res == true or false
	friendCache[uidNum] = v
	return v
end

local function appendLine(name, text, isSys, isSelf, friend, senderKey)
	msgOrder += 1
	local alignRight = isSpectating

	local row = Instance.new("Frame")
	row.LayoutOrder = msgOrder
	row.Size = UDim2.new(1, -6, 0, 0)
	row.AutomaticSize = Enum.AutomaticSize.Y
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.Active = false
	row.ZIndex = 95
	row.Parent = List

	local flow = Instance.new("UIListLayout")
	flow.FillDirection = Enum.FillDirection.Horizontal
	flow.HorizontalAlignment = alignRight and Enum.HorizontalAlignment.Right or Enum.HorizontalAlignment.Left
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
		lbl.TextXAlignment = alignRight and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left
		lbl.Text = "<i>" .. cleanText .. "</i>"
		lbl.Active = false
		lbl.ZIndex = 96
		lbl.Parent = row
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
		nameLbl.TextXAlignment = alignRight and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left
		nameLbl.Text = headerText
		nameLbl.Active = false
		nameLbl.ZIndex = 96
		nameLbl.Parent = row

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
		plain.TextXAlignment = alignRight and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left
		plain.Text = cleanText
		plain.Active = false
		plain.ZIndex = 96
		plain.Parent = row
	end

	trimMessages(CONFIG.CompactMaxMessages)
	scrollToBottom()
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
	if sid:sub(1, 9) == "nexus_ai_" then return end

	local isSelf = (sid == CLIENT_ID)
	local uidNum = tonumber(sid:match("^(%d+)_"))
	local friend = (not isSelf) and isFriend(uidNum) or false

	if sid ~= "" then
		activeUsers[sid] = os.clock()
		refreshUserCount()
	end

	local content = tostring(row.content or "")
	if content == "__ping__" then return end

	if content == "__typing__" then
		if not isSelf and sid ~= "" then
			typingUsers[sid] = { name = tostring(row.sender_name or "Player"), at = os.clock() }
			refreshTypingIndicator()
		end
		return
	end

	if sid ~= "" then
		typingUsers[sid] = nil
		refreshTypingIndicator()
	end

	appendLine(row.sender_name or "Player", content, false, isSelf, friend, sid)

	if countUnread and (not isSelf) and (not isOpen) then
		hasUnread = true
		syncNotifDot()
		showToast(row.sender_name or "Player", content)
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

local function send()
	local raw = ChatBox.Text:gsub("^%s+", ""):gsub("%s+$", "")
	if raw == "" then return end
	ChatBox.Text = ""
	lastTypingSent = 0
	postRow(CLIENT_ID, LocalPlayer.DisplayName, raw)
end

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
applyCompactListAlignment() 
