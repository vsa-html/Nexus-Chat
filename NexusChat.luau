-- Luau | NexusChatGui.luau | Roblox Executor (Luau) | Roblox Client (PlayerGui / CoreGui)
repeat task.wait() until game:IsLoaded()

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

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
	LockedPanelPos = Vector2.new(12, 62),
	PanelHeight = 176,
	ToastDurationSec = 4,
	PowerIconAssetId = "rbxassetid://161726367272",
	CompactWidth = 286,
	CompactHeight = 44,
	CamFrameWidth = 228,
	CamFrameHeight = 128,
	CamCornerRadius = 20,
	CamDistance = 8.5,
	CamHeight = 2.6,
	CamFov = 70,
	WorldRadius = 36,
	WorldSyncInterval = 0.45,
	MaxWorldParts = 90,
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
local isCompact = false
local isCamOpen = false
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

local specYaw = 0
local specPitch = -0.15
local isDraggingCam = false
local lastPointerPos = Vector2.new(0, 0)
local lastWorldSync = 0
local lockedTargetPlayer = nil
local activeCloneTarget = nil
local activeCloneModel = nil
local worldPartMap = {}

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
Title.Size = UDim2.new(1, -86, 1, 0)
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

local ChatToggleBtn = Instance.new("TextButton")
ChatToggleBtn.Name = "ChatToggleBtn"
ChatToggleBtn.Size = UDim2.new(0, 28, 0, 28)
ChatToggleBtn.Position = UDim2.new(1, -62, 0.5, -14)
ChatToggleBtn.BackgroundColor3 = SURFACE_3
ChatToggleBtn.BorderSizePixel = 0
ChatToggleBtn.Text = ""
ChatToggleBtn.AutoButtonColor = false
ChatToggleBtn.ZIndex = 112
ChatToggleBtn.Parent = Header
round(ChatToggleBtn, PILL)

local chatIconBody = Instance.new("Frame")
chatIconBody.AnchorPoint = Vector2.new(0.5, 0.5)
chatIconBody.Position = UDim2.new(0.5, 0, 0.46, 0)
chatIconBody.Size = UDim2.new(0, 14, 0, 10)
chatIconBody.BackgroundColor3 = ACCENT
chatIconBody.BorderSizePixel = 0
chatIconBody.Active = false
chatIconBody.ZIndex = 113
chatIconBody.Parent = ChatToggleBtn
round(chatIconBody, 4)

local chatIconTail = Instance.new("Frame")
chatIconTail.AnchorPoint = Vector2.new(0.5, 0.5)
chatIconTail.Position = UDim2.new(0.36, 0, 0.78, 0)
chatIconTail.Size = UDim2.new(0, 5, 0, 5)
chatIconTail.Rotation = 45
chatIconTail.BackgroundColor3 = ACCENT
chatIconTail.BorderSizePixel = 0
chatIconTail.Active = false
chatIconTail.ZIndex = 113
chatIconTail.Parent = ChatToggleBtn

local ScreenBtn = Instance.new("TextButton")
ScreenBtn.Name = "ScreenBtn"
ScreenBtn.Size = UDim2.new(0, 28, 0, 28)
ScreenBtn.Position = UDim2.new(1, -31, 0.5, -14)
ScreenBtn.BackgroundColor3 = SURFACE_3
ScreenBtn.BorderSizePixel = 0
ScreenBtn.Text = ""
ScreenBtn.AutoButtonColor = false
ScreenBtn.ZIndex = 112
ScreenBtn.Parent = Header
round(ScreenBtn, PILL)

local screenBezel = Instance.new("Frame")
screenBezel.AnchorPoint = Vector2.new(0.5, 0.5)
screenBezel.Position = UDim2.new(0.5, 0, 0.45, 0)
screenBezel.Size = UDim2.new(0, 15, 0, 10)
screenBezel.BackgroundColor3 = ACCENT
screenBezel.BorderSizePixel = 0
screenBezel.Active = false
screenBezel.ZIndex = 113
screenBezel.Parent = ScreenBtn
round(screenBezel, 2.5)

local screenInner = Instance.new("Frame")
screenInner.AnchorPoint = Vector2.new(0.5, 0.5)
screenInner.Position = UDim2.new(0.5, 0, 0.5, 0)
screenInner.Size = UDim2.new(0, 11, 0, 6.5)
screenInner.BackgroundColor3 = BAR
screenInner.BorderSizePixel = 0
screenInner.Active = false
screenInner.ZIndex = 114
screenInner.Parent = ScreenBtn
round(screenInner, 1.5)

local screenStand = Instance.new("Frame")
screenStand.AnchorPoint = Vector2.new(0.5, 0.5)
screenStand.Position = UDim2.new(0.5, 0, 0.84, 0)
screenStand.Size = UDim2.new(0, 7, 0, 2.2)
screenStand.BackgroundColor3 = ACCENT
screenStand.BorderSizePixel = 0
screenStand.Active = false
screenStand.ZIndex = 113
screenStand.Parent = ScreenBtn
round(screenStand, PILL)

local List = Instance.new("ScrollingFrame")
List.Name = "MessageList"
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
List.ScrollingEnabled = true
List.ZIndex = 94
List.Parent = Panel
pad(List, 3, 3, 2, 2)

local Layout = Instance.new("UIListLayout")
Layout.Padding = UDim.new(0, 6)
Layout.SortOrder = Enum.SortOrder.LayoutOrder
Layout.Parent = List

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

local InputBar = Instance.new("Frame")
InputBar.Name = "InputBar"
InputBar.Size = UDim2.new(1, -16, 0, 38)
InputBar.Position = UDim2.new(0, 8, 1, -46)
InputBar.BackgroundColor3 = BAR
InputBar.BorderSizePixel = 0
InputBar.Active = true
InputBar.ZIndex = 102
InputBar.Parent = Panel
round(InputBar, PILL)
border(InputBar, LINE, 1, 0.72)

local ChatBox = Instance.new("TextBox")
ChatBox.Size = UDim2.new(1, -52, 1, 0)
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
ChatBox.ZIndex = 165
ChatBox.Parent = InputBar

local SendBtn = Instance.new("TextButton")
SendBtn.Size = UDim2.new(0, 30, 0, 30)
SendBtn.Position = UDim2.new(1, -34, 0.5, -15)
SendBtn.BackgroundColor3 = ACCENT
SendBtn.BorderSizePixel = 0
SendBtn.Text = ""
SendBtn.AutoButtonColor = false
SendBtn.ZIndex = 165
SendBtn.Parent = InputBar
round(SendBtn, PILL)

local sendStem = Instance.new("Frame")
sendStem.AnchorPoint = Vector2.new(0.5, 0.5)
sendStem.Position = UDim2.new(0.5, 0, 0.56, 0)
sendStem.Size = UDim2.new(0, 2.5, 0, 12)
sendStem.BackgroundColor3 = INK
sendStem.BorderSizePixel = 0
sendStem.Active = false
sendStem.ZIndex = 166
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
sendLeft.ZIndex = 167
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
sendRight.ZIndex = 167
sendRight.Parent = SendBtn
round(sendRight, PILL)

local CompactCapsule = Instance.new("Frame")
CompactCapsule.Name = "CompactCapsule"
CompactCapsule.AnchorPoint = Vector2.new(0.5, 0)
CompactCapsule.Position = UDim2.new(0.5, 0, 0, 10)
CompactCapsule.Size = UDim2.new(0, CONFIG.CompactWidth, 0, CONFIG.CompactHeight)
CompactCapsule.BackgroundColor3 = BAR
CompactCapsule.BorderSizePixel = 0
CompactCapsule.Visible = false
CompactCapsule.Active = true
CompactCapsule.ZIndex = 162
CompactCapsule.Parent = ScreenGui
round(CompactCapsule, PILL)
border(CompactCapsule, LINE, 1.2, 0.35)

local CompactInputBg = Instance.new("Frame")
CompactInputBg.Name = "CompactInputBg"
CompactInputBg.Position = UDim2.new(0, 117, 0.5, -16)
CompactInputBg.Size = UDim2.new(0, 126, 0, 32)
CompactInputBg.BackgroundColor3 = SURFACE_3
CompactInputBg.BorderSizePixel = 0
CompactInputBg.Visible = false
CompactInputBg.Active = false
CompactInputBg.ZIndex = 163
CompactInputBg.Parent = CompactCapsule
round(CompactInputBg, PILL)

-- Layar PiP tanpa tombol, mengunci satu player lain di server
local SpecFrame = Instance.new("Frame")
SpecFrame.Name = "SpecFrame"
SpecFrame.Position = UDim2.new(0, CONFIG.LockedPanelPos.X, 0, CONFIG.LockedPanelPos.Y)
SpecFrame.Size = UDim2.new(0, CONFIG.CamFrameWidth, 0, CONFIG.CamFrameHeight)
SpecFrame.BackgroundColor3 = BG
SpecFrame.BackgroundTransparency = 0.06
SpecFrame.BorderSizePixel = 0
SpecFrame.ClipsDescendants = true
SpecFrame.Visible = false
SpecFrame.Active = true
SpecFrame.ZIndex = 140
SpecFrame.Parent = ScreenGui
round(SpecFrame, CONFIG.CamCornerRadius)
border(SpecFrame, ACCENT, 1.5, 0.25)

local Viewport = Instance.new("ViewportFrame")
Viewport.Name = "SpecViewport"
Viewport.Size = UDim2.new(1, 0, 1, 0)
Viewport.BackgroundColor3 = Color3.fromRGB(24, 28, 40)
Viewport.BackgroundTransparency = 0
Viewport.BorderSizePixel = 0
Viewport.Ambient = Color3.fromRGB(245, 246, 250)
Viewport.LightColor = Color3.fromRGB(255, 255, 255)
Viewport.LightDirection = Vector3.new(-0.3, -1, -0.5)
Viewport.Active = false
Viewport.ZIndex = 141
Viewport.Parent = SpecFrame
round(Viewport, CONFIG.CamCornerRadius)

local SpecWorld = Instance.new("WorldModel")
SpecWorld.Name = "SpecWorld"
SpecWorld.Parent = Viewport

local SpecFloorRef = Instance.new("Part")
SpecFloorRef.Name = "FloorRef"
SpecFloorRef.Size = Vector3.new(80, 1, 80)
SpecFloorRef.Anchored = true
SpecFloorRef.CanCollide = false
SpecFloorRef.Material = Enum.Material.SmoothPlastic
SpecFloorRef.Color = Color3.fromRGB(48, 52, 66)
SpecFloorRef.Transparency = 0.35
SpecFloorRef.Parent = SpecWorld

local SpecCamera = Instance.new("Camera")
SpecCamera.FieldOfView = CONFIG.CamFov
Viewport.CurrentCamera = SpecCamera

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

local function positionToast()
	if isCompact then
		ToastHolder.AnchorPoint = Vector2.new(0.5, 0)
		ToastHolder.Size = UDim2.new(0, 326, 0, 34)
		ToastHolder.Position = UDim2.new(0.5, 0, 0, 60)
	else
		ToastHolder.AnchorPoint = Vector2.new(0, 0)
		ToastHolder.Size = UDim2.new(0, 270, 0, 34)
		ToastHolder.Position = UDim2.new(0, CONFIG.LockedPanelPos.X + 50, 0, CONFIG.LockedPanelPos.Y + 8)
	end
end

local function hideToastImmediate()
	toastSeq += 1
	ToastHolder.Visible = false
	ToastScale.Scale = 0.2
	ToastBubble.Position = UDim2.new(0, -18, 0.5, 0)
end

local function showToast(senderName, content)
	if isOpen and not isCompact then return end
	toastSeq += 1
	local seq = toastSeq

	local cleanName = escapeRich(senderName or "Player")
	local cleanText = escapeRich(content or "")
	if #cleanText > 64 then
		cleanText = cleanText:sub(1, 64) .. "..."
	end

	ToastLabel.Text = string.format('<font color="#a8c7fa"><b>[%s]</b></font> %s', cleanName, cleanText)

	positionToast()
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

local function clearWorldMirrors()
	for src, clone in pairs(worldPartMap) do
		if clone and clone.Parent then
			clone:Destroy()
		end
		worldPartMap[src] = nil
	end
	if activeCloneModel and activeCloneModel.Parent then
		activeCloneModel:Destroy()
	end
	activeCloneModel = nil
	activeCloneTarget = nil
end

-- Pilih satu pemain lain di server (bukan yang terdekat) dan pertahankan selama masih valid
local function pickServerPlayer()
	local valid = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and plr.Parent == Players and plr.Character then
			local hrp = plr.Character:FindFirstChild("HumanoidRootPart") or plr.Character:FindFirstChild("Head")
			if hrp then
				table.insert(valid, plr)
			end
		end
	end
	if #valid == 0 then
		lockedTargetPlayer = nil
		return nil
	end
	if lockedTargetPlayer then
		for _, plr in ipairs(valid) do
			if plr == lockedTargetPlayer then
				return plr
			end
		end
	end
	table.sort(valid, function(a, b) return a.UserId < b.UserId end)
	lockedTargetPlayer = valid[1]
	return lockedTargetPlayer
end

local function sanitizeInstance(inst)
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript")
			or d:IsA("Sound") or d:IsA("ParticleEmitter") or d:IsA("Beam")
			or d:IsA("Trail") or d:IsA("BillboardGui") or d:IsA("SurfaceGui")
			or d:IsA("ProximityPrompt") or d:IsA("ClickDetector") or d:IsA("WeldConstraint")
			or d:IsA("Motor6D") or d:IsA("RigidConstraint") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		end
	end
	if inst:IsA("BasePart") then
		inst.Anchored = true
		inst.CanCollide = false
		inst.CanTouch = false
		inst.CanQuery = false
	end
end

local function buildFallbackRig(plr)
	local model = Instance.new("Model")
	model.Name = "FallbackRig"
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Anchored = true
	root.CanCollide = false
	root.Color = Color3.fromRGB(168, 199, 250)
	root.Parent = model

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Shape = Enum.PartType.Ball
	head.Size = Vector3.new(1.2, 1.2, 1.2)
	head.Anchored = true
	head.CanCollide = false
	head.Color = Color3.fromRGB(245, 210, 175)
	head.Parent = model

	model.PrimaryPart = root
	model.Parent = SpecWorld
	return model
end

local function syncTargetCharacterClone(plr)
	if activeCloneModel and activeCloneModel.Parent then
		activeCloneModel:Destroy()
	end
	activeCloneModel = nil
	if not plr or not plr.Character then return end

	local ok, clone = pcall(function()
		plr.Character.Archivable = true
		local c = plr.Character:Clone()
		sanitizeInstance(c)
		c.Parent = SpecWorld
		return c
	end)

	if ok and clone and clone:FindFirstChildWhichIsA("BasePart", true) then
		activeCloneModel = clone
	else
		activeCloneModel = buildFallbackRig(plr)
	end
end

local function syncTargetPoseAndTool(plr)
	if not activeCloneModel or not plr or not plr.Character then return end
	local srcRoot = plr.Character:FindFirstChild("HumanoidRootPart") or plr.Character:FindFirstChild("Head")
	if not srcRoot then return end

	if activeCloneModel.Name == "FallbackRig" then
		local root = activeCloneModel:FindFirstChild("HumanoidRootPart")
		local head = activeCloneModel:FindFirstChild("Head")
		if root then root.CFrame = srcRoot.CFrame end
		if head then head.CFrame = srcRoot.CFrame * CFrame.new(0, 1.7, 0) end
		return
	end

	local srcParts = {}
	for _, d in ipairs(plr.Character:GetDescendants()) do
		if d:IsA("BasePart") then
			srcParts[d.Name] = d.CFrame
		end
	end
	for _, d in ipairs(activeCloneModel:GetDescendants()) do
		if d:IsA("BasePart") and srcParts[d.Name] then
			d.CFrame = srcParts[d.Name]
		end
	end
end

local function syncNearbyWorld(centerPos)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { LocalPlayer.Character }
	local okParts, rawParts = pcall(function()
		return workspace:GetPartBoundsInRadius(centerPos, CONFIG.WorldRadius, params)
	end)
	if not okParts or type(rawParts) ~= "table" then return end

	local targetChar = activeCloneTarget and activeCloneTarget.Character
	local list = {}
	for _, p in ipairs(rawParts) do
		if p:IsA("BasePart") and not p:IsA("Terrain") and p.Transparency < 0.98 then
			local parent = p.Parent
			local isChar = (targetChar and p:IsDescendantOf(targetChar))
				or (parent and parent:FindFirstChildOfClass("Humanoid") ~= nil)
			if not isChar then
				table.insert(list, { part = p, dist = (p.Position - centerPos).Magnitude })
			end
		end
	end

	table.sort(list, function(a, b) return a.dist < b.dist end)

	local keep = {}
	local count = 0
	for _, item in ipairs(list) do
		if count >= CONFIG.MaxWorldParts then break end
		local p = item.part
		keep[p] = true
		count += 1

		local mirror = worldPartMap[p]
		if not mirror then
			local ok, cloned = pcall(function()
				p.Archivable = true
				local c = p:Clone()
				sanitizeInstance(c)
				c.CFrame = p.CFrame
				c.Parent = SpecWorld
				return c
			end)
			if ok and cloned then
				worldPartMap[p] = cloned
			else
				local fallback = Instance.new("Part")
				fallback.Size = p.Size
				fallback.Color = p.Color
				fallback.Material = Enum.Material.SmoothPlastic
				fallback.Transparency = math.clamp(p.Transparency, 0, 0.7)
				fallback.Anchored = true
				fallback.CanCollide = false
				fallback.CFrame = p.CFrame
				fallback.Parent = SpecWorld
				worldPartMap[p] = fallback
			end
		else
			mirror.CFrame = p.CFrame
		end
	end

	for src, mirror in pairs(worldPartMap) do
		if not keep[src] or not src.Parent then
			if mirror and mirror.Parent then mirror:Destroy() end
			worldPartMap[src] = nil
		end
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
	local alignRight = isCompact and isCamOpen
	List.Active = false
	List.ScrollingEnabled = false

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
	trimMessages(CONFIG.CompactMaxMessages)
	scrollToBottom()
end

local function applyLayoutMode()
	if isCompact then
		Panel.Visible = false
		CompactCapsule.Visible = true
		CompactInputBg.Visible = true

		PowerBtn.Parent = CompactCapsule
		PowerBtn.Size = UDim2.new(0, 32, 0, 32)
		PowerBtn.Position = UDim2.new(0, 6, 0.5, -16)

		ChatToggleBtn.Parent = CompactCapsule
		ChatToggleBtn.Size = UDim2.new(0, 32, 0, 32)
		ChatToggleBtn.Position = UDim2.new(0, 42, 0.5, -16)
		ChatToggleBtn.BackgroundColor3 = ACCENT
		chatIconBody.BackgroundColor3 = INK
		chatIconTail.BackgroundColor3 = INK

		ScreenBtn.Parent = CompactCapsule
		ScreenBtn.Size = UDim2.new(0, 32, 0, 32)
		ScreenBtn.Position = UDim2.new(0, 78, 0.5, -16)
		ScreenBtn.BackgroundColor3 = isCamOpen and ACCENT or SURFACE_3
		screenBezel.BackgroundColor3 = isCamOpen and INK or ACCENT
		screenInner.BackgroundColor3 = isCamOpen and ACCENT or BAR
		screenStand.BackgroundColor3 = isCamOpen and INK or ACCENT

		ChatBox.Parent = CompactCapsule
		ChatBox.Position = UDim2.new(0, 123, 0, 6)
		ChatBox.Size = UDim2.new(0, 118, 0, 32)
		ChatBox.TextSize = 11

		SendBtn.Parent = CompactCapsule
		SendBtn.Size = UDim2.new(0, 32, 0, 32)
		SendBtn.Position = UDim2.new(1, -38, 0.5, -16)

		SpecFrame.Position = UDim2.new(0, CONFIG.LockedPanelPos.X, 0, CONFIG.LockedPanelPos.Y)
		SpecFrame.Size = UDim2.new(0, CONFIG.CamFrameWidth, 0, CONFIG.CamFrameHeight)
		SpecFrame.Visible = isCamOpen

		List.Parent = ScreenGui
		List.BackgroundTransparency = 1
		List.ScrollBarThickness = 0
		List.Visible = isOpen
		if isCamOpen then
			List.AnchorPoint = Vector2.new(1, 1)
			List.Position = UDim2.new(1, -14, 1, -124)
			List.Size = UDim2.new(0, 290, 0, 175)
			pickServerPlayer()
		else
			List.AnchorPoint = Vector2.new(0, 0)
			List.Position = UDim2.new(0, 14, 0, CONFIG.LockedPanelPos.Y + 6)
			List.Size = UDim2.new(0, 300, 0, 195)
			clearWorldMirrors()
		end
		applyCompactListAlignment()
	else
		CompactCapsule.Visible = false
		CompactInputBg.Visible = false
		SpecFrame.Visible = false
		isCamOpen = false
		clearWorldMirrors()

		Panel.Visible = isOpen
		Panel.Size = UDim2.new(0, 326, 0, CONFIG.PanelHeight)
		Panel.Position = UDim2.new(0, CONFIG.LockedPanelPos.X, 0, CONFIG.LockedPanelPos.Y)
		PanelScale.Scale = 1

		PowerBtn.Parent = ScreenGui
		PowerBtn.Size = UDim2.new(0, 34, 0, 34)
		PowerBtn.Position = UDim2.new(0, CONFIG.LockedPanelPos.X + 8, 0, CONFIG.LockedPanelPos.Y + 8)

		ChatToggleBtn.Parent = Header
		ChatToggleBtn.Size = UDim2.new(0, 28, 0, 28)
		ChatToggleBtn.Position = UDim2.new(1, -62, 0.5, -14)
		ChatToggleBtn.BackgroundColor3 = SURFACE_3
		chatIconBody.BackgroundColor3 = ACCENT
		chatIconTail.BackgroundColor3 = ACCENT

		ScreenBtn.Parent = Header
		ScreenBtn.Size = UDim2.new(0, 28, 0, 28)
		ScreenBtn.Position = UDim2.new(1, -31, 0.5, -14)
		ScreenBtn.BackgroundColor3 = SURFACE_3
		screenBezel.BackgroundColor3 = ACCENT
		screenInner.BackgroundColor3 = BAR
		screenStand.BackgroundColor3 = ACCENT

		ChatBox.Parent = InputBar
		ChatBox.Position = UDim2.new(0, 14, 0, 0)
		ChatBox.Size = UDim2.new(1, -52, 1, 0)
		ChatBox.TextSize = 12

		SendBtn.Parent = InputBar
		SendBtn.Size = UDim2.new(0, 30, 0, 30)
		SendBtn.Position = UDim2.new(1, -34, 0.5, -15)

		List.Parent = Panel
		List.AnchorPoint = Vector2.new(0, 0)
		List.Position = UDim2.new(0, 8, 0, 48)
		List.Size = UDim2.new(1, -16, 1, -122)
		List.BackgroundTransparency = 1
		List.ScrollBarThickness = 3
		List.Active = true
		List.ScrollingEnabled = true
		List.Visible = true

		for _, row in ipairs(List:GetChildren()) do
			if row:IsA("Frame") then
				row.Active = true
				local flow = row:FindFirstChildOfClass("UIListLayout")
				if flow then
					flow.HorizontalAlignment = Enum.HorizontalAlignment.Left
				end
				for _, d in ipairs(row:GetDescendants()) do
					if d:IsA("GuiObject") then d.Active = true end
					if d:IsA("TextLabel") then d.TextXAlignment = Enum.TextXAlignment.Left end
				end
			end
		end
		scrollToBottom()
	end
	positionToast()
end

local function setOpen(state)
	if isAnimatingOpen then return end
	isOpen = state
	if isOpen then
		hasUnread = false
		hideToastImmediate()
	end
	syncPowerVisual()

	if isCompact then
		List.Visible = isOpen
		return
	end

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
			if not isOpen and not isCompact then
				Panel.Visible = false
			end
			isAnimatingOpen = false
		end)
	end
end

PowerBtn.MouseButton1Click:Connect(function()
	setOpen(not isOpen)
end)

ChatToggleBtn.MouseButton1Click:Connect(function()
	isCompact = not isCompact
	if not isCompact then
		isCamOpen = false
	end
	applyLayoutMode()
end)

ScreenBtn.MouseButton1Click:Connect(function()
	if not isCompact then
		isCompact = true
	end
	isCamOpen = not isCamOpen
	applyLayoutMode()
end)

SpecFrame.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		isDraggingCam = true
		lastPointerPos = Vector2.new(input.Position.X, input.Position.Y)
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if not isDraggingCam then return end
	if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
		local cur = Vector2.new(input.Position.X, input.Position.Y)
		local delta = cur - lastPointerPos
		lastPointerPos = cur
		specYaw -= delta.X * 0.008
		specPitch = math.clamp(specPitch - delta.Y * 0.006, -0.75, 0.55)
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		isDraggingCam = false
	end
end)

RunService.RenderStepped:Connect(function()
	if not isCompact and not isAnimatingOpen then
		Panel.Position = UDim2.new(0, CONFIG.LockedPanelPos.X, 0, CONFIG.LockedPanelPos.Y)
		PowerBtn.Position = UDim2.new(0, CONFIG.LockedPanelPos.X + 8, 0, CONFIG.LockedPanelPos.Y + 8)
		positionToast()
	end

	if isCompact and isCamOpen then
		local target = pickServerPlayer()
		if target and target.Character then
			local hrp = target.Character:FindFirstChild("HumanoidRootPart") or target.Character:FindFirstChild("Head")
			if hrp then
				if activeCloneTarget ~= target or not activeCloneModel or not activeCloneModel.Parent then
					activeCloneTarget = target
					syncTargetCharacterClone(target)
				end
				syncTargetPoseAndTool(target)
				SpecFloorRef.CFrame = CFrame.new(hrp.Position.X, hrp.Position.Y - 3.2, hrp.Position.Z)

				local now = os.clock()
				if (now - lastWorldSync) >= CONFIG.WorldSyncInterval then
					lastWorldSync = now
					syncNearbyWorld(hrp.Position)
				end

				local pivot = CFrame.new(hrp.Position) * CFrame.Angles(0, specYaw, 0) * CFrame.Angles(specPitch, 0, 0)
				local desiredPos = hrp.Position + Vector3.new(0, 1.2, 0) - (pivot.LookVector * CONFIG.CamDistance) + Vector3.new(0, CONFIG.CamHeight - 1.2, 0)
				SpecCamera.CFrame = CFrame.lookAt(desiredPos, hrp.Position + Vector3.new(0, 1.1, 0))
			end
		else
			clearWorldMirrors()
		end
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
	local alignRight = isCompact and isCamOpen
	local passthrough = isCompact

	local row = Instance.new("Frame")
	row.LayoutOrder = msgOrder
	row.Size = UDim2.new(1, -6, 0, 0)
	row.AutomaticSize = Enum.AutomaticSize.Y
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.Active = not passthrough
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
		lbl.Active = not passthrough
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
		nameLbl.Active = not passthrough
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
		plain.Active = not passthrough
		plain.ZIndex = 96
		plain.Parent = row
	end

	trimMessages(isCompact and CONFIG.CompactMaxMessages or CONFIG.MaxMessages)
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

	if countUnread and (not isSelf) and ((not isOpen) or isCompact) then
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
applyLayoutMode()
Panel.Size = UDim2.new(0, 326, 0, CONFIG.PanelHeight) 
