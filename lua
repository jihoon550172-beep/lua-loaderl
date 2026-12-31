-- === [APEX SUITE - Unified Combat / Visual / Movement / Misc Control Panel] ===
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")

local Camera = Workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer

-- === [설정 상수] ===
local HEAD_Y_OFFSET = 0
local KILL_COOLDOWN = 0.5
local HIGHLIGHT_SEC = 1.2
local SNIPER_FOV_DELTA = 10
local CHARGE_DURATION = 1.15
local PLAYER_COLOR = Color3.fromRGB(255, 255, 255)
local AI_COLOR = Color3.fromRGB(255, 140, 0)
local MAX_DISTANCE = 1200

local CYAN = Color3.fromRGB(70, 245, 255)
local ACCENT = Color3.fromRGB(255, 195, 65)
local RED_HOT = Color3.fromRGB(255, 42, 68)
local RED_GLOW = Color3.fromRGB(255, 110, 125)

-- === [상태 변수] ===
local playerAimbotEnabled = false
local aiAimbotEnabled = false
local noRecoilEnabled = false
local fastFireEnabled = false
local sniperMotionEnabled = false
local aimSensitivity = 0.50
local isHoldingRightClick = false
local lockedTarget: BasePart? = nil
local lastAimedModel: Model? = nil
local lastLockedTarget: BasePart? = nil
local baseFov: number? = nil
local chargeProgress = 0
local wasChargeReady = false
local lastKillTime = 0
local killCount = 0
local streakCount = 0
local lastStreakClock = 0
local killAnimToken = 0
local trackedHealth: {[Humanoid]: number} = {}

local fovCircleEnabled = true
local fovRadius = 140

local espEnabled = false
local healthEspEnabled = false
local highlightEnabled = false
local laserEnabled = false
local espCache = {}
local highlightCache = {}
local laserCache = {}
local modelConnections = {}
local cachedModels = {}
local lastRefresh = 0

local speedEnabled = false
local speedSetting = 100
local jumpEnabled = false
local jumpSetting = 55
local spinEnabled = false
local spinSpeed = 24
local spinConn: RBXScriptConnection? = nil

local flyEnabled = false
local flySpeed = 60
local flyConn: RBXScriptConnection? = nil
local flyBV: BodyVelocity? = nil
local flyBG: BodyGyro? = nil

local antiKickEnabled = false
local hookInstalled = false
local oldNamecall = nil

local connections: {RBXScriptConnection} = {}

local function getUiParent(): Instance
	local ok, res = pcall(function()
		return gethui and gethui() or CoreGui
	end)
	return (ok and res) or LocalPlayer:WaitForChild("PlayerGui")
end

local parentGui = getUiParent()
for _, oldName in ipairs({"ApexUnifiedGui", "CombatOnlyGui", "VisualControlPanel", "SpeedConfigGui"}) do
	local old = parentGui:FindFirstChild(oldName)
	if old then old:Destroy() end
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "ApexUnifiedGui"
ScreenGui.ResetOnSpawn = false
ScreenGui.DisplayOrder = 9999
ScreenGui.Parent = parentGui

local MiniChip = Instance.new("TextButton")
MiniChip.Name = "MiniRestoreChip"
MiniChip.Size = UDim2.fromOffset(74, 28)
MiniChip.Position = UDim2.new(0.02, 0, 0.14, 0)
MiniChip.BackgroundColor3 = Color3.fromRGB(14, 17, 24)
MiniChip.BackgroundTransparency = 0.08
MiniChip.TextColor3 = CYAN
MiniChip.TextSize = 11
MiniChip.Font = Enum.Font.GothamBlack
MiniChip.Text = "APEX ▸"
MiniChip.Visible = false
MiniChip.Active = true
MiniChip.Draggable = true
MiniChip.Parent = ScreenGui
Instance.new("UICorner", MiniChip).CornerRadius = UDim.new(0, 8)

-- === [킬 피드 배너] ===
local KillBanner = Instance.new("Frame")
KillBanner.Name = "KillFeedBanner"
KillBanner.AnchorPoint = Vector2.new(0.5, 0)
KillBanner.Position = UDim2.new(0.5, 0, 0.06, -16)
KillBanner.Size = UDim2.fromOffset(258, 46)
KillBanner.BackgroundColor3 = Color3.fromRGB(12, 15, 22)
KillBanner.BackgroundTransparency = 1
KillBanner.Visible = false
KillBanner.ZIndex = 60
KillBanner.Parent = ScreenGui
Instance.new("UICorner", KillBanner).CornerRadius = UDim.new(0, 10)

local KillBannerStroke = Instance.new("UIStroke", KillBanner)
KillBannerStroke.Color = RED_HOT
KillBannerStroke.Thickness = 1.4
KillBannerStroke.Transparency = 1

local KillBannerBar = Instance.new("Frame")
KillBannerBar.Size = UDim2.fromOffset(4, 30)
KillBannerBar.Position = UDim2.fromOffset(10, 8)
KillBannerBar.BackgroundColor3 = RED_HOT
KillBannerBar.BorderSizePixel = 0
KillBannerBar.Parent = KillBanner
Instance.new("UICorner", KillBannerBar).CornerRadius = UDim.new(1, 0)

local KillBannerTitle = Instance.new("TextLabel")
KillBannerTitle.Size = UDim2.new(1, -28, 0, 18)
KillBannerTitle.Position = UDim2.fromOffset(22, 5)
KillBannerTitle.BackgroundTransparency = 1
KillBannerTitle.TextColor3 = Color3.fromRGB(255, 245, 248)
KillBannerTitle.TextSize = 12
KillBannerTitle.Font = Enum.Font.GothamBlack
KillBannerTitle.TextXAlignment = Enum.TextXAlignment.Left
KillBannerTitle.Text = "ELIMINATED // 01"
KillBannerTitle.Parent = KillBanner

local KillBannerSub = Instance.new("TextLabel")
KillBannerSub.Size = UDim2.new(1, -28, 0, 14)
KillBannerSub.Position = UDim2.fromOffset(22, 24)
KillBannerSub.BackgroundTransparency = 1
KillBannerSub.TextColor3 = ACCENT
KillBannerSub.TextSize = 9.5
KillBannerSub.Font = Enum.Font.Code
KillBannerSub.TextXAlignment = Enum.TextXAlignment.Left
KillBannerSub.Text = "TARGET · STREAK x1"
KillBannerSub.Parent = KillBanner

local ScopeOverlay = Instance.new("Frame")
ScopeOverlay.Name = "FutureSniperHud"
ScopeOverlay.Size = UDim2.fromScale(1, 1)
ScopeOverlay.BackgroundTransparency = 1
ScopeOverlay.Visible = false
ScopeOverlay.ZIndex = 40
ScopeOverlay.Parent = ScreenGui

local function makeEdgeVignette(name, pos, size, rot)
	local g = Instance.new("Frame")
	g.Name = name
	g.Position = pos
	g.Size = size
	g.BackgroundColor3 = Color3.fromRGB(4, 10, 18)
	g.BackgroundTransparency = 0.42
	g.BorderSizePixel = 0
	g.Parent = ScopeOverlay
	local grad = Instance.new("UIGradient")
	grad.Rotation = rot
	grad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.65, 0.75),
		NumberSequenceKeypoint.new(1, 1),
	})
	grad.Parent = g
	return g
end

makeEdgeVignette("VigL", UDim2.fromScale(0, 0), UDim2.fromScale(0.28, 1), 0)
makeEdgeVignette("VigR", UDim2.fromScale(0.72, 0), UDim2.fromScale(0.28, 1), 180)
makeEdgeVignette("VigT", UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.22), 90)
makeEdgeVignette("VigB", UDim2.fromScale(0, 0.78), UDim2.fromScale(1, 0.22), 270)

local ReticleBox = Instance.new("Frame")
ReticleBox.AnchorPoint = Vector2.new(0.5, 0.5)
ReticleBox.Position = UDim2.fromScale(0.5, 0.5)
ReticleBox.Size = UDim2.fromOffset(260, 260)
ReticleBox.BackgroundTransparency = 1
ReticleBox.Parent = ScopeOverlay

local OuterRing = Instance.new("ImageLabel")
OuterRing.AnchorPoint = Vector2.new(0.5, 0.5)
OuterRing.Position = UDim2.fromScale(0.5, 0.5)
OuterRing.Size = UDim2.fromScale(0.82, 0.82)
OuterRing.BackgroundTransparency = 1
OuterRing.Image = "rbxassetid://6031094678"
OuterRing.ImageColor3 = CYAN
OuterRing.ImageTransparency = 0.35
OuterRing.Parent = ReticleBox

local LockDiamond = Instance.new("Frame")
LockDiamond.AnchorPoint = Vector2.new(0.5, 0.5)
LockDiamond.Position = UDim2.fromScale(0.5, 0.5)
LockDiamond.Size = UDim2.fromOffset(10, 10)
LockDiamond.Rotation = 45
LockDiamond.BackgroundTransparency = 1
LockDiamond.Parent = ScopeOverlay
local diamondStroke = Instance.new("UIStroke", LockDiamond)
diamondStroke.Color = ACCENT
diamondStroke.Thickness = 1.4
diamondStroke.Transparency = 0.2

local function makeBracket(anchor, pos, sx, sy, px, py)
	local wrap = Instance.new("Frame")
	wrap.AnchorPoint = anchor
	wrap.Position = pos
	wrap.Size = UDim2.fromOffset(28, 28)
	wrap.BackgroundTransparency = 1
	wrap.Parent = ReticleBox

	local h = Instance.new("Frame")
	h.Size = UDim2.new(0, 14, 0, 1.5)
	h.Position = UDim2.new(sx, px, 0, 0)
	h.BackgroundColor3 = CYAN
	h.BackgroundTransparency = 0.15
	h.BorderSizePixel = 0
	h.Parent = wrap

	local v = Instance.new("Frame")
	v.Size = UDim2.new(0, 1.5, 0, 14)
	v.Position = UDim2.new(0, 0, sy, py)
	v.BackgroundColor3 = CYAN
	v.BackgroundTransparency = 0.15
	v.BorderSizePixel = 0
	v.Parent = wrap
end

makeBracket(Vector2.new(0, 0), UDim2.fromScale(0, 0), 0, 0, 0, 0)
makeBracket(Vector2.new(1, 0), UDim2.fromScale(1, 0), 1, 0, -14, 0)
makeBracket(Vector2.new(0, 1), UDim2.fromScale(0, 1), 0, 1, 0, -14)
makeBracket(Vector2.new(1, 1), UDim2.fromScale(1, 1), 1, 1, -14, -14)

local function makeTicks(sideX)
	for i = -4, 4 do
		if i == 0 then continue end
		local tick = Instance.new("Frame")
		tick.AnchorPoint = Vector2.new(0.5, 0.5)
		tick.Position = UDim2.new(sideX, 0, 0.5, i * 24)
		tick.Size = UDim2.fromOffset(math.abs(i) % 2 == 0 and 16 or 9, 1)
		tick.BackgroundColor3 = CYAN
		tick.BackgroundTransparency = 0.55
		tick.BorderSizePixel = 0
		tick.Parent = ScopeOverlay
	end
end
makeTicks(0.36)
makeTicks(0.64)

local ScanLine = Instance.new("Frame")
ScanLine.AnchorPoint = Vector2.new(0.5, 0)
ScanLine.Size = UDim2.new(0.28, 0, 0, 1)
ScanLine.Position = UDim2.fromScale(0.5, 0.25)
ScanLine.BackgroundColor3 = CYAN
ScanLine.BackgroundTransparency = 0.65
ScanLine.BorderSizePixel = 0
ScanLine.Parent = ScopeOverlay

local ChargeWrap = Instance.new("Frame")
ChargeWrap.Name = "ChargeGauge"
ChargeWrap.AnchorPoint = Vector2.new(0.5, 0)
ChargeWrap.Position = UDim2.new(0.5, 0, 0.5, 92)
ChargeWrap.Size = UDim2.fromOffset(188, 18)
ChargeWrap.BackgroundTransparency = 1
ChargeWrap.Parent = ScopeOverlay

local ChargeTrack = Instance.new("Frame")
ChargeTrack.AnchorPoint = Vector2.new(0.5, 0.5)
ChargeTrack.Position = UDim2.fromScale(0.5, 0.65)
ChargeTrack.Size = UDim2.new(1, 0, 0, 3)
ChargeTrack.BackgroundColor3 = Color3.fromRGB(16, 24, 34)
ChargeTrack.BackgroundTransparency = 0.25
ChargeTrack.BorderSizePixel = 0
ChargeTrack.Parent = ChargeWrap

local ChargeStroke = Instance.new("UIStroke", ChargeTrack)
ChargeStroke.Color = CYAN
ChargeStroke.Thickness = 0.8
ChargeStroke.Transparency = 0.55

local ChargeFill = Instance.new("Frame")
ChargeFill.Size = UDim2.new(0, 0, 1, 0)
ChargeFill.BackgroundColor3 = CYAN
ChargeFill.BorderSizePixel = 0
ChargeFill.Parent = ChargeTrack

local ChargeLabel = Instance.new("TextLabel")
ChargeLabel.AnchorPoint = Vector2.new(0.5, 1)
ChargeLabel.Position = UDim2.new(0.5, 0, 0.45, 0)
ChargeLabel.Size = UDim2.new(1, 0, 0, 12)
ChargeLabel.BackgroundTransparency = 1
ChargeLabel.Font = Enum.Font.Code
ChargeLabel.TextSize = 9
ChargeLabel.TextColor3 = CYAN
ChargeLabel.TextTransparency = 0.25
ChargeLabel.Text = "CHARGE 0%"
ChargeLabel.Parent = ChargeWrap

local function applyHudChargeVisual(ratio: number, justReady: boolean)
	local clamped = math.clamp(ratio, 0, 1)
	local ready = clamped >= 0.999
	ChargeFill.Size = UDim2.new(clamped, 0, 1, 0)

	if ready then
		ChargeFill.BackgroundColor3 = RED_HOT
		ChargeStroke.Color = RED_GLOW
		ChargeStroke.Transparency = 0.15
		ChargeLabel.TextColor3 = RED_GLOW
		ChargeLabel.TextTransparency = 0
		ChargeLabel.Text = "RAIL // READY"
		diamondStroke.Color = RED_HOT
		diamondStroke.Transparency = 0.05
		OuterRing.ImageColor3 = RED_HOT
		OuterRing.ImageTransparency = 0.18

		if justReady then
			ChargeWrap.Size = UDim2.fromOffset(206, 20)
			LockDiamond.Size = UDim2.fromOffset(28, 28)
			TweenService:Create(ChargeWrap, TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(188, 18) }):Play()
			TweenService:Create(LockDiamond, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(12, 12) }):Play()
		end
	else
		ChargeFill.BackgroundColor3 = CYAN
		ChargeStroke.Color = CYAN
		ChargeStroke.Transparency = 0.55
		ChargeLabel.TextColor3 = CYAN
		ChargeLabel.TextTransparency = 0.25
		ChargeLabel.Text = string.format("CHARGE %d%%", math.floor(clamped * 100))
		diamondStroke.Color = ACCENT
		diamondStroke.Transparency = 0.35
		OuterRing.ImageColor3 = CYAN
		OuterRing.ImageTransparency = 0.35
	end
end

local function resetChargeState()
	chargeProgress = 0
	wasChargeReady = false
	applyHudChargeVisual(0, false)
end

local function setSniperHudActive(active: boolean)
	if not sniperMotionEnabled or not active then
		ScopeOverlay.Visible = false
		resetChargeState()
		if Camera and baseFov then
			TweenService:Create(Camera, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FieldOfView = baseFov }):Play()
			baseFov = nil
		end
		return
	end

	if not ScopeOverlay.Visible then
		resetChargeState()
		ScopeOverlay.Visible = true
		ReticleBox.Size = UDim2.fromOffset(290, 290)
		OuterRing.Rotation = -45
		TweenService:Create(ReticleBox, TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(132, 132) }):Play()
		TweenService:Create(OuterRing, TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Rotation = 0 }):Play()

		if Camera and not baseFov then
			baseFov = Camera.FieldOfView
			TweenService:Create(Camera, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FieldOfView = math.max(35, baseFov - SNIPER_FOV_DELTA) }):Play()
		end
	end
end

local function pulseLockTick()
	if not sniperMotionEnabled or wasChargeReady then return end
	LockDiamond.Size = UDim2.fromOffset(26, 26)
	diamondStroke.Color = ACCENT
	diamondStroke.Transparency = 0
	TweenService:Create(LockDiamond, TweenInfo.new(0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(10, 10) }):Play()
	TweenService:Create(diamondStroke, TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Color = CYAN, Transparency = 0.45 }):Play()
end

local Frame = Instance.new("Frame")
Frame.Size = UDim2.fromOffset(312, 514)
Frame.Position = UDim2.new(0.035, 0, 0.12, 0)
Frame.BackgroundColor3 = Color3.fromRGB(11, 13, 18)
Frame.BackgroundTransparency = 0.04
Frame.Active = true
Frame.Draggable = true
Frame.Parent = ScreenGui
Instance.new("UICorner", Frame).CornerRadius = UDim.new(0, 14)

local InnerFrame = Instance.new("Frame")
InnerFrame.Size = UDim2.new(1, -8, 1, -8)
InnerFrame.Position = UDim2.fromOffset(4, 4)
InnerFrame.BackgroundTransparency = 1
InnerFrame.Parent = Frame
Instance.new("UICorner", InnerFrame).CornerRadius = UDim.new(0, 11)

local Header = Instance.new("Frame")
Header.Size = UDim2.new(1, -20, 0, 48)
Header.Position = UDim2.fromOffset(10, 8)
Header.BackgroundTransparency = 1
Header.Parent = InnerFrame

local AccentBar = Instance.new("Frame")
AccentBar.Size = UDim2.fromOffset(4, 30)
AccentBar.Position = UDim2.fromOffset(0, 9)
AccentBar.BackgroundColor3 = CYAN
AccentBar.BorderSizePixel = 0
AccentBar.Parent = Header
Instance.new("UICorner", AccentBar).CornerRadius = UDim.new(1, 0)

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size = UDim2.new(1, -108, 0, 20)
TitleLabel.Position = UDim2.fromOffset(12, 5)
TitleLabel.BackgroundTransparency = 1
TitleLabel.TextColor3 = Color3.fromRGB(242, 247, 255)
TitleLabel.TextSize = 13.5
TitleLabel.Font = Enum.Font.GothamBlack
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.Text = "APEX // CONTROL SUITE"
TitleLabel.Parent = Header

local StatusChip = Instance.new("TextLabel")
StatusChip.Size = UDim2.fromOffset(62, 18)
StatusChip.Position = UDim2.fromOffset(12, 26)
StatusChip.BackgroundColor3 = Color3.fromRGB(22, 29, 42)
StatusChip.TextColor3 = CYAN
StatusChip.TextSize = 9
StatusChip.Font = Enum.Font.Code
StatusChip.Text = "STANDBY"
StatusChip.Parent = Header
Instance.new("UICorner", StatusChip).CornerRadius = UDim.new(0, 5)

local ActiveCountLbl = Instance.new("TextLabel")
ActiveCountLbl.Size = UDim2.fromOffset(92, 18)
ActiveCountLbl.Position = UDim2.fromOffset(80, 26)
ActiveCountLbl.BackgroundTransparency = 1
ActiveCountLbl.TextColor3 = Color3.fromRGB(125, 136, 158)
ActiveCountLbl.TextSize = 9.5
ActiveCountLbl.Font = Enum.Font.GothamMedium
ActiveCountLbl.TextXAlignment = Enum.TextXAlignment.Left
ActiveCountLbl.Text = "0 MODULES"
ActiveCountLbl.Parent = Header

local HideButton = Instance.new("TextButton")
HideButton.Size = UDim2.fromOffset(26, 26)
HideButton.Position = UDim2.new(1, -58, 0.5, -13)
HideButton.BackgroundColor3 = Color3.fromRGB(28, 33, 45)
HideButton.TextColor3 = Color3.fromRGB(225, 232, 245)
HideButton.TextSize = 13
HideButton.Font = Enum.Font.GothamBold
HideButton.Text = "—"
HideButton.Parent = Header
Instance.new("UICorner", HideButton).CornerRadius = UDim.new(0, 7)

local CloseButton = Instance.new("TextButton")
CloseButton.Size = UDim2.fromOffset(26, 26)
CloseButton.Position = UDim2.new(1, -26, 0.5, -13)
CloseButton.BackgroundColor3 = Color3.fromRGB(48, 28, 34)
CloseButton.TextColor3 = Color3.fromRGB(255, 145, 155)
CloseButton.TextSize = 13
CloseButton.Font = Enum.Font.GothamBold
CloseButton.Text = "×"
CloseButton.Parent = Header
Instance.new("UICorner", CloseButton).CornerRadius = UDim.new(0, 7)

local TabBar = Instance.new("Frame")
TabBar.Name = "TabBar"
TabBar.Size = UDim2.new(1, -20, 0, 32)
TabBar.Position = UDim2.fromOffset(10, 62)
TabBar.BackgroundColor3 = Color3.fromRGB(16, 20, 29)
TabBar.Parent = InnerFrame
Instance.new("UICorner", TabBar).CornerRadius = UDim.new(0, 8)

local PagesContainer = Instance.new("Frame")
PagesContainer.Name = "PagesContainer"
PagesContainer.Size = UDim2.new(1, -20, 1, -142)
PagesContainer.Position = UDim2.fromOffset(10, 102)
PagesContainer.BackgroundTransparency = 1
PagesContainer.Parent = InnerFrame

local tabDefs = {
	{ id = "COMBAT", label = "⚔ COMBAT" },
	{ id = "VISUAL", label = "👁 VISUAL" },
	{ id = "MOVE",   label = "⚡ MOVE" },
	{ id = "MISC",   label = "⚙ MISC" },
}
local tabs, pages = {}, {}

for i, def in ipairs(tabDefs) do
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1 / #tabDefs, -4, 1, -6)
	btn.Position = UDim2.new((i - 1) / #tabDefs, 2, 0, 3)
	btn.BackgroundColor3 = Color3.fromRGB(26, 32, 45)
	btn.BackgroundTransparency = 1
	btn.TextColor3 = Color3.fromRGB(130, 142, 165)
	btn.TextSize = 9.5
	btn.Font = Enum.Font.GothamBold
	btn.Text = def.label
	btn.Parent = TabBar
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

	local page = Instance.new("Frame")
	page.Size = UDim2.fromScale(1, 1)
	page.BackgroundTransparency = 1
	page.Visible = false
	page.Parent = PagesContainer

	tabs[def.id] = btn
	pages[def.id] = page
end

local CombatPage, VisualPage, MovePage, MiscPage = pages.COMBAT, pages.VISUAL, pages.MOVE, pages.MISC

local function switchTab(id: string)
	for k, btn in pairs(tabs) do
		local active = (k == id)
		pages[k].Visible = active
		TweenService:Create(btn, TweenInfo.new(0.14), {
			BackgroundTransparency = active and 0 or 1,
			TextColor3 = active and CYAN or Color3.fromRGB(130, 142, 165),
		}):Play()
	end
end

for id, btn in pairs(tabs) do
	btn.MouseButton1Click:Connect(function() switchTab(id) end)
end

local Footer = Instance.new("Frame")
Footer.Size = UDim2.new(1, -20, 0, 26)
Footer.Position = UDim2.new(0, 10, 1, -34)
Footer.BackgroundColor3 = Color3.fromRGB(16, 20, 29)
Footer.Parent = InnerFrame
Instance.new("UICorner", Footer).CornerRadius = UDim.new(0, 7)

local HintLbl = Instance.new("TextLabel")
HintLbl.Size = UDim2.new(0.68, -10, 1, 0)
HintLbl.Position = UDim2.fromOffset(10, 0)
HintLbl.BackgroundTransparency = 1
HintLbl.TextColor3 = Color3.fromRGB(115, 126, 148)
HintLbl.TextSize = 9
HintLbl.Font = Enum.Font.Code
HintLbl.TextXAlignment = Enum.TextXAlignment.Left
HintLbl.Text = "INS: HIDE  L: SPD  B: JMP"
HintLbl.Parent = Footer

local KillBadge = Instance.new("TextLabel")
KillBadge.Size = UDim2.new(0.32, -10, 1, 0)
KillBadge.Position = UDim2.new(0.68, 0, 0, 0)
KillBadge.BackgroundTransparency = 1
KillBadge.TextColor3 = Color3.fromRGB(255, 185, 85)
KillBadge.TextSize = 10
KillBadge.Font = Enum.Font.GothamBold
KillBadge.TextXAlignment = Enum.TextXAlignment.Right
KillBadge.Text = "KILLS 0"
KillBadge.Parent = Footer

local function getStreakTheme(streak: number)
	if streak >= 5 then
		return "UNSTOPPABLE", Color3.fromRGB(255, 55, 195)
	elseif streak == 4 then
		return "QUADRA KILL", Color3.fromRGB(175, 95, 255)
	elseif streak == 3 then
		return "TRIPLE KILL", ACCENT
	elseif streak == 2 then
		return "DOUBLE KILL", CYAN
	end
	return "SINGLE TAKE", RED_HOT
end

local function showKillFeed(targetName: string)
	local now = os.clock()
	if now - lastStreakClock <= 8 then
		streakCount += 1
	else
		streakCount = 1
	end
	lastStreakClock = now

	killAnimToken += 1
	local token = killAnimToken
	local tagLabel, themeColor = getStreakTheme(streakCount)

	KillBadge.Text = string.format("KILLS %d", killCount)
	KillBadge.TextColor3 = themeColor
	KillBadge.TextSize = 12.5
	TweenService:Create(KillBadge, TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		TextSize = 10,
		TextColor3 = Color3.fromRGB(255, 185, 85),
	}):Play()

	AccentBar.BackgroundColor3 = themeColor
	TweenService:Create(AccentBar, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		BackgroundColor3 = CYAN,
	}):Play()

	KillBannerBar.BackgroundColor3 = themeColor
	KillBannerStroke.Color = themeColor
	KillBannerSub.TextColor3 = themeColor
	KillBannerTitle.Text = string.format("ELIMINATED // %02d", killCount)
	KillBannerSub.Text = string.format("%s · %s (x%d)", targetName, tagLabel, streakCount)

	KillBanner.Visible = true
	KillBanner.Position = UDim2.new(0.5, 0, 0.06, -14)
	KillBanner.BackgroundTransparency = 1
	KillBannerStroke.Transparency = 1

	TweenService:Create(KillBanner, TweenInfo.new(0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, 0, 0.06, 0),
		BackgroundTransparency = 0.08,
	}):Play()
	TweenService:Create(KillBannerStroke, TweenInfo.new(0.16), { Transparency = 0.22 }):Play()

	task.delay(HIGHLIGHT_SEC, function()
		if token ~= killAnimToken then return end
		TweenService:Create(KillBanner, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.new(0.5, 0, 0.06, -10),
			BackgroundTransparency = 1,
		}):Play()
		TweenService:Create(KillBannerStroke, TweenInfo.new(0.22), { Transparency = 1 }):Play()
		task.wait(0.24)
		if token == killAnimToken then
			KillBanner.Visible = false
		end
	end)
end

local function checkKills()
	local now = os.clock()
	for _, entry in ipairs(cachedModels) do
		local hum = entry.hum
		if hum then
			local prevHp = trackedHealth[hum]
			local curHp = hum.Health
			if prevHp and prevHp > 0 and curHp <= 0 then
				local isRecentAim = (lastAimedModel == entry.model) or (lockedTarget and lockedTarget.Parent == entry.model)
				if isRecentAim and (now - lastKillTime) >= KILL_COOLDOWN then
					lastKillTime = now
					killCount += 1
					showKillFeed(entry.model.Name)
				end
			end
			trackedHealth[hum] = curHp
		end
	end
end

local function setUiVisible(visible: boolean)
	Frame.Visible = visible
	MiniChip.Visible = not visible
end

HideButton.MouseButton1Click:Connect(function() setUiVisible(false) end)
MiniChip.MouseButton1Click:Connect(function() setUiVisible(true) end)

local function updateMetaHeader()
	local count = (playerAimbotEnabled and 1 or 0) + (aiAimbotEnabled and 1 or 0) + (noRecoilEnabled and 1 or 0)
		+ (fastFireEnabled and 1 or 0) + (sniperMotionEnabled and 1 or 0) + (espEnabled and 1 or 0)
		+ (healthEspEnabled and 1 or 0) + (highlightEnabled and 1 or 0) + (laserEnabled and 1 or 0)
		+ (speedEnabled and 1 or 0) + (jumpEnabled and 1 or 0) + (spinEnabled and 1 or 0)
		+ (flyEnabled and 1 or 0) + (antiKickEnabled and 1 or 0)

	ActiveCountLbl.Text = string.format("%d MODULES", count)
	if isHoldingRightClick and (playerAimbotEnabled or aiAimbotEnabled) then
		StatusChip.Text = "LOCKING"
		StatusChip.TextColor3 = Color3.fromRGB(255, 196, 86)
		StatusChip.BackgroundColor3 = Color3.fromRGB(56, 38, 16)
	elseif count > 0 then
		StatusChip.Text = "ACTIVE"
		StatusChip.TextColor3 = Color3.fromRGB(110, 255, 184)
		StatusChip.BackgroundColor3 = Color3.fromRGB(18, 48, 36)
	else
		StatusChip.Text = "STANDBY"
		StatusChip.TextColor3 = CYAN
		StatusChip.BackgroundColor3 = Color3.fromRGB(22, 29, 42)
	end
end

local function createToggleCard(parentPage: Instance, posY: number, height: number, title: string, tag: string)
	local card = Instance.new("TextButton")
	card.Size = UDim2.new(1, 0, 0, height)
	card.Position = UDim2.fromOffset(0, posY)
	card.BackgroundColor3 = Color3.fromRGB(19, 23, 32)
	card.Text = ""
	card.AutoButtonColor = false
	card.Parent = parentPage
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 9)

	local stroke = Instance.new("UIStroke", card)
	stroke.Color = Color3.fromRGB(255, 255, 255)
	stroke.Transparency = 0.91
	stroke.Thickness = 1

	local led = Instance.new("Frame")
	led.Size = UDim2.fromOffset(6, 6)
	led.Position = UDim2.new(0, 11, 0.5, -3)
	led.BackgroundColor3 = Color3.fromRGB(82, 92, 114)
	led.BorderSizePixel = 0
	led.Parent = card
	Instance.new("UICorner", led).CornerRadius = UDim.new(1, 0)

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, -92, 0, 16)
	nameLbl.Position = UDim2.fromOffset(25, math.floor(height * 0.14))
	nameLbl.BackgroundTransparency = 1
	nameLbl.TextColor3 = Color3.fromRGB(240, 245, 255)
	nameLbl.TextSize = 11.5
	nameLbl.Font = Enum.Font.GothamBold
	nameLbl.TextXAlignment = Enum.TextXAlignment.Left
	nameLbl.Text = title
	nameLbl.Parent = card

	local tagLbl = Instance.new("TextLabel")
	tagLbl.Size = UDim2.new(1, -92, 0, 12)
	tagLbl.Position = UDim2.fromOffset(25, math.floor(height * 0.54))
	tagLbl.BackgroundTransparency = 1
	tagLbl.TextColor3 = Color3.fromRGB(115, 126, 148)
	tagLbl.TextSize = 9
	tagLbl.Font = Enum.Font.Code
	tagLbl.TextXAlignment = Enum.TextXAlignment.Left
	tagLbl.Text = tag
	tagLbl.Parent = card

	local pill = Instance.new("Frame")
	pill.Size = UDim2.fromOffset(46, 20)
	pill.Position = UDim2.new(1, -56, 0.5, -10)
	pill.BackgroundColor3 = Color3.fromRGB(32, 36, 48)
	pill.Parent = card
	Instance.new("UICorner", pill).CornerRadius = UDim.new(1, 0)

	local pillTxt = Instance.new("TextLabel")
	pillTxt.Size = UDim2.fromScale(1, 1)
	pillTxt.BackgroundTransparency = 1
	pillTxt.TextColor3 = Color3.fromRGB(145, 155, 178)
	pillTxt.TextSize = 9
	pillTxt.Font = Enum.Font.GothamBold
	pillTxt.Text = "OFF"
	pillTxt.Parent = pill

	return card, led, stroke, pill, pillTxt
end

local function setCardState(state: boolean, led: Frame, stroke: UIStroke, pill: Frame, pillTxt: TextLabel, accentColor: Color3?)
	local col = accentColor or CYAN
	local info = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	if state then
		TweenService:Create(led, info, { BackgroundColor3 = col }):Play()
		TweenService:Create(stroke, info, { Color = col, Transparency = 0.52 }):Play()
		TweenService:Create(pill, info, { BackgroundColor3 = Color3.fromRGB(20, 62, 82) }):Play()
		pillTxt.TextColor3 = col
		pillTxt.Text = "ON"
	else
		TweenService:Create(led, info, { BackgroundColor3 = Color3.fromRGB(82, 92, 114) }):Play()
		TweenService:Create(stroke, info, { Color = Color3.fromRGB(255, 255, 255), Transparency = 0.91 }):Play()
		TweenService:Create(pill, info, { BackgroundColor3 = Color3.fromRGB(32, 36, 48) }):Play()
		pillTxt.TextColor3 = Color3.fromRGB(145, 155, 178)
		pillTxt.Text = "OFF"
	end
	updateMetaHeader()
end

-- COMBAT
local PlayerAimCard, PlayerLed, PlayerStroke, PlayerPill, PlayerPillTxt = createToggleCard(CombatPage, 0,   35, "플레이어 에임봇", "PVP · HEAD ONLY")
local AiAimCard,     AiLed,     AiStroke,     AiPill,     AiPillTxt     = createToggleCard(CombatPage, 39,  35, "AI 에임봇",        "PVE · HEAD ONLY")
local NoRecoilCard,  RecoilLed, RecoilStroke, RecoilPill, RecoilPillTxt = createToggleCard(CombatPage, 78,  35, "반동 제거",        "RECOIL · SPREAD 0")
local FastFireCard,  FireLed,   FireStroke,   FirePill,   FirePillTxt   = createToggleCard(CombatPage, 117, 35, "초고속 연사",      "COOLDOWN 0.001")
local SniperCard,    SniperLed, SniperStroke, SniperPill, SniperPillTxt = createToggleCard(CombatPage, 156, 35, "미래 저격 모션",   "RMB CHARGE HUD")
local FovCard,       FovLed,    FovStroke,    FovPill,    FovPillTxt    = createToggleCard(CombatPage, 195, 35, "무지개 FOV 원",    "CENTER RING")

local SensContainer = Instance.new("Frame")
SensContainer.Size = UDim2.new(1, 0, 0, 96)
SensContainer.Position = UDim2.fromOffset(0, 236)
SensContainer.BackgroundColor3 = Color3.fromRGB(17, 20, 29)
SensContainer.Parent = CombatPage
Instance.new("UICorner", SensContainer).CornerRadius = UDim.new(0, 9)

local SensInput = Instance.new("TextBox")
SensInput.Size = UDim2.fromOffset(58, 20)
SensInput.Position = UDim2.new(1, -70, 0, 5)
SensInput.BackgroundColor3 = Color3.fromRGB(26, 31, 43)
SensInput.TextColor3 = CYAN
SensInput.TextSize = 11
SensInput.Font = Enum.Font.Code
SensInput.ClearTextOnFocus = false
SensInput.Text = string.format("%.2f", aimSensitivity)
SensInput.Parent = SensContainer
Instance.new("UICorner", SensInput).CornerRadius = UDim.new(0, 5)

local BarTrack = Instance.new("Frame")
BarTrack.Size = UDim2.new(1, -24, 0, 4)
BarTrack.Position = UDim2.fromOffset(12, 30)
BarTrack.BackgroundColor3 = Color3.fromRGB(32, 38, 52)
BarTrack.BorderSizePixel = 0
BarTrack.Parent = SensContainer

local BarFill = Instance.new("Frame")
BarFill.Size = UDim2.fromScale(aimSensitivity / 5, 1)
BarFill.BackgroundColor3 = CYAN
BarFill.BorderSizePixel = 0
BarFill.Parent = BarTrack

local function createStepBtn(text: string, posX: number, width: number, posY: number)
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(width, 22)
	b.Position = UDim2.new(posX, 0, 0, posY)
	b.BackgroundColor3 = Color3.fromRGB(28, 33, 46)
	b.TextColor3 = Color3.fromRGB(224, 232, 246)
	b.TextSize = 10
	b.Font = Enum.Font.GothamBold
	b.Text = text
	b.Parent = SensContainer
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	return b
end

local MinusFineBtn = createStepBtn("-.01", 0.04, 46, 40)
local MinusBigBtn  = createStepBtn("-.5",  0.23, 40, 40)
local PlusBigBtn   = createStepBtn("+.5",  0.40, 40, 40)
local PlusFineBtn  = createStepBtn("+.01", 0.57, 46, 40)
local ResetBtn     = createStepBtn("MIN",  0.77, 48, 40)

local FovRadiusLbl = Instance.new("TextLabel")
FovRadiusLbl.Size = UDim2.new(0.46, 0, 0, 22)
FovRadiusLbl.Position = UDim2.fromOffset(12, 68)
FovRadiusLbl.BackgroundTransparency = 1
FovRadiusLbl.TextColor3 = ACCENT
FovRadiusLbl.TextSize = 10
FovRadiusLbl.Font = Enum.Font.Code
FovRadiusLbl.TextXAlignment = Enum.TextXAlignment.Left
FovRadiusLbl.Text = "FOV: " .. tostring(fovRadius)
FovRadiusLbl.Parent = SensContainer

local FovMinusBtn = createStepBtn("FOV -20", 0.52, 62, 68)
local FovPlusBtn  = createStepBtn("FOV +20", 0.76, 62, 68)

local function refreshSensUi()
	aimSensitivity = math.clamp(math.floor(aimSensitivity * 100 + 0.5) / 100, 0.01, 5.00)
	SensInput.Text = string.format("%.2f", aimSensitivity)
	TweenService:Create(BarFill, TweenInfo.new(0.12), { Size = UDim2.fromScale(aimSensitivity / 5, 1) }):Play()
	FovRadiusLbl.Text = "FOV: " .. tostring(fovRadius)
end

SensInput.FocusLost:Connect(function()
	local parsed = tonumber(SensInput.Text)
	if parsed then aimSensitivity = parsed end
	refreshSensUi()
end)
MinusFineBtn.MouseButton1Click:Connect(function() aimSensitivity -= 0.01; refreshSensUi() end)
MinusBigBtn.MouseButton1Click:Connect(function()  aimSensitivity -= 0.50; refreshSensUi() end)
PlusBigBtn.MouseButton1Click:Connect(function()   aimSensitivity += 0.50; refreshSensUi() end)
PlusFineBtn.MouseButton1Click:Connect(function()  aimSensitivity += 0.01; refreshSensUi() end)
ResetBtn.MouseButton1Click:Connect(function()     aimSensitivity = 0.01; refreshSensUi() end)
FovMinusBtn.MouseButton1Click:Connect(function()  fovRadius = math.max(50, fovRadius - 20); refreshSensUi() end)
FovPlusBtn.MouseButton1Click:Connect(function()   fovRadius = math.min(420, fovRadius + 20); refreshSensUi() end)

-- VISUAL
local EspCard,       EspLed,  EspStroke,  EspPill,  EspPillTxt  = createToggleCard(VisualPage, 0,   44, "ESP 박스",          "2D BOUNDING BOX")
local HealthEspCard, HelLed,  HelStroke,  HelPill,  HelPillTxt  = createToggleCard(VisualPage, 50,  44, "이름 및 체력",       "NAME · HP · DIST")
local HighlightCard, HighLed, HighStroke, HighPill, HighPillTxt = createToggleCard(VisualPage, 100, 44, "발광 (Highlight)",  "CHAMS OUTLINE")
local LaserCard,     LasLed,  LasStroke,  LasPill,  LasPillTxt  = createToggleCard(VisualPage, 150, 44, "시선 레이저",        "HEAD LOOK RAY")

-- MOVE
local SpeedCard, SpdLed, SpdStroke, SpdPill, SpdPillTxt = createToggleCard(MovePage, 0,   38, "스피드 핵",   "HOTKEY: L")
local JumpCard,  JmpLed, JmpStroke, JmpPill, JmpPillTxt = createToggleCard(MovePage, 42,  38, "점프력 강화", "HOTKEY: B")
local SpinCard,  SpnLed, SpnStroke, SpnPill, SpnPillTxt = createToggleCard(MovePage, 84,  38, "스핀 회전",   "ROOT Y-SPIN + REAR")
local FlyCard,   FlyLed, FlyStroke, FlyPill, FlyPillTxt = createToggleCard(MovePage, 126, 38, "플라이",      "WASD + SPACE/CTRL")

local function createValueBoxCard(posY: number, title: string, defaultVal: number, onChanged: (number) -> ())
	local wrap = Instance.new("Frame")
	wrap.Size = UDim2.new(1, 0, 0, 40)
	wrap.Position = UDim2.fromOffset(0, posY)
	wrap.BackgroundColor3 = Color3.fromRGB(17, 20, 29)
	wrap.Parent = MovePage
	Instance.new("UICorner", wrap).CornerRadius = UDim.new(0, 9)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.6, 0, 1, 0)
	lbl.Position = UDim2.fromOffset(12, 0)
	lbl.BackgroundTransparency = 1
	lbl.TextColor3 = Color3.fromRGB(190, 200, 220)
	lbl.TextSize = 11
	lbl.Font = Enum.Font.GothamBold
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = title
	lbl.Parent = wrap

	local box = Instance.new("TextBox")
	box.Size = UDim2.fromOffset(80, 24)
	box.Position = UDim2.new(1, -92, 0.5, -12)
	box.BackgroundColor3 = Color3.fromRGB(26, 31, 43)
	box.TextColor3 = CYAN
	box.TextSize = 12
	box.Font = Enum.Font.Code
	box.ClearTextOnFocus = false
	box.Text = tostring(defaultVal)
	box.Parent = wrap
	Instance.new("UICorner", box).CornerRadius = UDim.new(0, 6)

	box.FocusLost:Connect(function()
		local num = tonumber(box.Text)
		if num and num > 0 then onChanged(num) else box.Text = tostring(defaultVal) end
	end)
end

createValueBoxCard(172, "스피드 수치", speedSetting, function(v) speedSetting = v end)
createValueBoxCard(216, "점프력 수치", jumpSetting,  function(v) jumpSetting = v end)
createValueBoxCard(260, "스핀 속도",   spinSpeed,    function(v) spinSpeed = v end)
createValueBoxCard(304, "플라이 속도", flySpeed,     function(v) flySpeed = v end)

-- MISC
local AntiKickCard, KickLed, KickStroke, KickPill, KickPillTxt = createToggleCard(MiscPage, 0, 44, "안티킥 가드", "LOCAL KICK HOOK")

local function createActionBtn(posY: number, label: string, accentColor: Color3, cb: () -> ())
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, 0, 0, 42)
	b.Position = UDim2.fromOffset(0, posY)
	b.BackgroundColor3 = Color3.fromRGB(22, 26, 36)
	b.TextColor3 = accentColor
	b.TextSize = 11.5
	b.Font = Enum.Font.GothamBold
	b.Text = label
	b.Parent = MiscPage
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 9)
	b.MouseButton1Click:Connect(cb)
	return b
end

local function installAntiKickGuard(): boolean
	if hookInstalled then return true end
	if typeof(hookmetamethod) ~= "function" or typeof(getnamecallmethod) ~= "function" then return false end
	local ok = pcall(function()
		oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
			local method = getnamecallmethod()
			if antiKickEnabled and self == LocalPlayer and (method == "Kick" or method == "kick") then return nil end
			return oldNamecall(self, ...)
		end)
		hookInstalled = true
	end)
	return ok and hookInstalled
end

local function rejoinServer()
	pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer) end)
end

local function hopServer()
	local req = (syn and syn.request) or (http and http.request) or request or http_request
	if typeof(req) ~= "function" then rejoinServer(); return end
	task.spawn(function()
		local url = string.format("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100", game.PlaceId)
		local ok, res = pcall(function() return req({ Url = url, Method = "GET" }) end)
		if not ok or not res or not res.Body then rejoinServer(); return end
		local decodedOk, data = pcall(function() return HttpService:JSONDecode(res.Body) end)
		if not decodedOk or type(data) ~= "table" or type(data.data) ~= "table" then rejoinServer(); return end
		for _, server in ipairs(data.data) do
			if type(server) == "table" and server.id ~= game.JobId and tonumber(server.playing) and tonumber(server.maxPlayers) and server.playing < server.maxPlayers then
				pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, server.id, LocalPlayer) end)
				return
			end
		end
		rejoinServer()
	end)
end

createActionBtn(54,  "REJOIN CURRENT SERVER", CYAN, rejoinServer)
createActionBtn(104, "SERVER HOP",            ACCENT, hopServer)

local fovCircle = nil
pcall(function()
	if Drawing and Drawing.new then
		fovCircle = Drawing.new("Circle")
		fovCircle.Thickness = 2
		fovCircle.NumSides = 64
		fovCircle.Filled = false
		fovCircle.Transparency = 0.9
		fovCircle.Visible = true
	end
end)

local function removeModelCache(model)
	if espCache[model] then
		pcall(function() espCache[model].box:Remove(); espCache[model].nameText:Remove() end)
		espCache[model] = nil
	end
	if highlightCache[model] then pcall(function() highlightCache[model]:Destroy() end); highlightCache[model] = nil end
	if laserCache[model] then pcall(function() laserCache[model].line:Remove() end); laserCache[model] = nil end
	if modelConnections[model] then
		for _, conn in ipairs(modelConnections[model]) do pcall(function() conn:Disconnect() end) end
		modelConnections[model] = nil
	end
end

local function setSpin(enabled: boolean)
	spinEnabled = enabled
	if spinConn then spinConn:Disconnect(); spinConn = nil end
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then hum.AutoRotate = not enabled end
	setCardState(spinEnabled, SpnLed, SpnStroke, SpnPill, SpnPillTxt, ACCENT)
	if not enabled then return end
	spinConn = RunService.RenderStepped:Connect(function(dt)
		local c = LocalPlayer.Character
		local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
		local h = c and c:FindFirstChildOfClass("Humanoid")
		if not root or not h then return end
		h.AutoRotate = false
		root.CFrame = root.CFrame * CFrame.Angles(0, spinSpeed * dt, 0)
	end)
end

local function setFly(enabled: boolean)
	flyEnabled = enabled
	if flyConn then flyConn:Disconnect(); flyConn = nil end
	if flyBV then pcall(function() flyBV:Destroy() end); flyBV = nil end
	if flyBG then pcall(function() flyBG:Destroy() end); flyBG = nil end

	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then hum.PlatformStand = false end
	setCardState(flyEnabled, FlyLed, FlyStroke, FlyPill, FlyPillTxt, Color3.fromRGB(110, 255, 184))
	if not enabled or not hrp or not hum then return end

	flyBV = Instance.new("BodyVelocity")
	flyBV.MaxForce = Vector3.new(1e9, 1e9, 1e9)
	flyBV.Velocity = Vector3.zero
	flyBV.Parent = hrp

	flyBG = Instance.new("BodyGyro")
	flyBG.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
	flyBG.P = 9e4
	flyBG.CFrame = hrp.CFrame
	flyBG.Parent = hrp
	hum.PlatformStand = true

	flyConn = RunService.RenderStepped:Connect(function()
		Camera = Workspace.CurrentCamera
		if not Camera or not hrp.Parent or not flyBV or not flyBG then return end
		local dir = Vector3.zero
		if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir += Camera.CFrame.LookVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir -= Camera.CFrame.LookVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir -= Camera.CFrame.RightVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir += Camera.CFrame.RightVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.yAxis end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then dir -= Vector3.yAxis end
		flyBV.Velocity = (dir.Magnitude > 0) and (dir.Unit * flySpeed) or Vector3.zero
		flyBG.CFrame = Camera.CFrame
	end)
end

local respawnConn = LocalPlayer.CharacterAdded:Connect(function()
	task.defer(function()
		if spinEnabled then setSpin(true) end
		if flyEnabled then setFly(true) end
	end)
end)

local function cleanupAll()
	lockedTarget, lastAimedModel, lastLockedTarget = nil, nil, nil
	killAnimToken += 1
	streakCount = 0
	if KillBanner then KillBanner.Visible = false end
	setSpin(false)
	setFly(false)
	setSniperHudActive(false)
	if respawnConn then respawnConn:Disconnect(); respawnConn = nil end
	for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
	table.clear(connections)
	for model in pairs(modelConnections) do removeModelCache(model) end
	table.clear(espCache); table.clear(highlightCache); table.clear(laserCache); table.clear(trackedHealth)
	if fovCircle then pcall(function() fovCircle.Visible = false; fovCircle:Remove() end); fovCircle = nil end
	if ScreenGui and ScreenGui.Parent then ScreenGui:Destroy() end
end

CloseButton.MouseButton1Click:Connect(cleanupAll)

PlayerAimCard.MouseButton1Click:Connect(function() playerAimbotEnabled = not playerAimbotEnabled; setCardState(playerAimbotEnabled, PlayerLed, PlayerStroke, PlayerPill, PlayerPillTxt) end)
AiAimCard.MouseButton1Click:Connect(function() aiAimbotEnabled = not aiAimbotEnabled; setCardState(aiAimbotEnabled, AiLed, AiStroke, AiPill, AiPillTxt) end)
NoRecoilCard.MouseButton1Click:Connect(function() noRecoilEnabled = not noRecoilEnabled; setCardState(noRecoilEnabled, RecoilLed, RecoilStroke, RecoilPill, RecoilPillTxt) end)
FastFireCard.MouseButton1Click:Connect(function() fastFireEnabled = not fastFireEnabled; setCardState(fastFireEnabled, FireLed, FireStroke, FirePill, FirePillTxt) end)
SniperCard.MouseButton1Click:Connect(function() sniperMotionEnabled = not sniperMotionEnabled; setCardState(sniperMotionEnabled, SniperLed, SniperStroke, SniperPill, SniperPillTxt, ACCENT); if not sniperMotionEnabled then setSniperHudActive(false) elseif isHoldingRightClick then setSniperHudActive(true) end end)
FovCard.MouseButton1Click:Connect(function() fovCircleEnabled = not fovCircleEnabled; setCardState(fovCircleEnabled, FovLed, FovStroke, FovPill, FovPillTxt) end)
EspCard.MouseButton1Click:Connect(function() espEnabled = not espEnabled; setCardState(espEnabled, EspLed, EspStroke, EspPill, EspPillTxt) end)
HealthEspCard.MouseButton1Click:Connect(function() healthEspEnabled = not healthEspEnabled; setCardState(healthEspEnabled, HelLed, HelStroke, HelPill, HelPillTxt) end)
HighlightCard.MouseButton1Click:Connect(function() highlightEnabled = not highlightEnabled; setCardState(highlightEnabled, HighLed, HighStroke, HighPill, HighPillTxt) end)
LaserCard.MouseButton1Click:Connect(function() laserEnabled = not laserEnabled; setCardState(laserEnabled, LasLed, LasStroke, LasPill, LasPillTxt) end)

local function toggleSpeed() speedEnabled = not speedEnabled; setCardState(speedEnabled, SpdLed, SpdStroke, SpdPill, SpdPillTxt, Color3.fromRGB(110, 255, 184)) end
local function toggleJump()  jumpEnabled = not jumpEnabled;   setCardState(jumpEnabled,  JmpLed, JmpStroke, JmpPill, JmpPillTxt, Color3.fromRGB(110, 255, 184)) end

SpeedCard.MouseButton1Click:Connect(toggleSpeed)
JumpCard.MouseButton1Click:Connect(toggleJump)
SpinCard.MouseButton1Click:Connect(function() setSpin(not spinEnabled) end)
FlyCard.MouseButton1Click:Connect(function() setFly(not flyEnabled) end)

AntiKickCard.MouseButton1Click:Connect(function()
	if not antiKickEnabled then
		if not installAntiKickGuard() then KickPillTxt.Text = "N/A"; return end
		antiKickEnabled = true
	else
		antiKickEnabled = false
	end
	setCardState(antiKickEnabled, KickLed, KickStroke, KickPill, KickPillTxt, Color3.fromRGB(110, 255, 184))
end)

table.insert(connections, UserInputService.InputBegan:Connect(function(input, gp)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		isHoldingRightClick = true; setSniperHudActive(true); updateMetaHeader()
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		if sniperMotionEnabled and isHoldingRightClick and chargeProgress >= 0.999 then resetChargeState() end
	end
	if gp then return end
	if input.KeyCode == Enum.KeyCode.Insert then setUiVisible(not Frame.Visible)
	elseif input.KeyCode == Enum.KeyCode.L then toggleSpeed()
	elseif input.KeyCode == Enum.KeyCode.B then toggleJump()
	end
end))

table.insert(connections, UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		isHoldingRightClick = false; lockedTarget = nil; lastLockedTarget = nil; setSniperHudActive(false); updateMetaHeader()
	end
end))

local function isPlayerModel(model) return Players:GetPlayerFromCharacter(model) ~= nil end
local function getHeadAimPos(headPart) return headPart.Position + Vector3.new(0, HEAD_Y_OFFSET, 0) end

local function isVisible(aimPos, characterModel)
	local cameraPos = Camera.CFrame.Position
	local direction = aimPos - cameraPos
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {LocalPlayer.Character, characterModel}
	local result = Workspace:Raycast(cameraPos, direction, params)
	return not result or result.Instance:IsDescendantOf(characterModel)
end

local function isTargetValid(headPart)
	if not headPart or not headPart.Parent or headPart.Name ~= "Head" then return false end
	local model = headPart.Parent
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or model == LocalPlayer.Character then return false end
	local targetIsPlayer = isPlayerModel(model)
	if not ((playerAimbotEnabled and targetIsPlayer) or (aiAimbotEnabled and not targetIsPlayer)) then return false end
	return isVisible(getHeadAimPos(headPart), model)
end

local function refreshTargetModels()
	local nextList, seen = {}, {}
	for _, obj in ipairs(Workspace:GetDescendants()) do
		if obj:IsA("Model") and obj ~= LocalPlayer.Character and not seen[obj] then
			local hum = obj:FindFirstChildOfClass("Humanoid")
			local hrp = obj:FindFirstChild("HumanoidRootPart")
			local head = obj:FindFirstChild("Head")
			if hum and hum.Health > 0 and hrp and head then
				seen[obj] = true
				table.insert(nextList, {model = obj, hum = hum, hrp = hrp, head = head})
			end
		end
	end
	cachedModels = nextList
end

local function getClosestVisibleHeadInFOV()
	local closestHead, bestScore = nil, math.huge
	local screenCenter = Vector2.new(Camera.ViewportSize.X * 0.5, Camera.ViewportSize.Y * 0.5)
	local camPos = Camera.CFrame.Position

	for _, entry in ipairs(cachedModels) do
		local head = entry.head
		if head and isTargetValid(head) then
			local aimPos = getHeadAimPos(head)
			local screenPos, onScreen = Camera:WorldToViewportPoint(aimPos)
			local inFront = onScreen and screenPos.Z > 0

			if inFront then
				local dist2D = (Vector2.new(screenPos.X, screenPos.Y) - screenCenter).Magnitude
				if dist2D <= fovRadius and dist2D < bestScore then
					bestScore = dist2D
					closestHead = head
				end
			elseif spinEnabled then
				local dist3D = (aimPos - camPos).Magnitude
				if dist3D <= MAX_DISTANCE and (dist3D + 1000) < bestScore then
					bestScore = dist3D + 1000
					closestHead = head
				end
			end
		end
	end
	return closestHead
end

local function getEspDrawings(targetModel)
	if not espCache[targetModel] then
		local box = Drawing.new("Square"); box.Visible = false; box.Thickness = 1.5; box.Filled = false; box.Transparency = 0.8
		local nameText = Drawing.new("Text"); nameText.Visible = false; nameText.Center = true; nameText.Outline = true; nameText.Size = 14
		espCache[targetModel] = {box = box, nameText = nameText}
	end
	return espCache[targetModel]
end

local function getHighlight(targetModel)
	if not highlightCache[targetModel] then
		local hl = Instance.new("Highlight"); hl.Adornee = targetModel; hl.FillTransparency = 0.5; hl.OutlineTransparency = 0; hl.Parent = parentGui
		highlightCache[targetModel] = hl
	end
	return highlightCache[targetModel]
end

local function getLaserDrawing(targetModel)
	if not laserCache[targetModel] then
		local line = Drawing.new("Line"); line.Visible = false; line.Thickness = 1.5; line.Transparency = 0.8
		laserCache[targetModel] = {line = line}
	end
	return laserCache[targetModel]
end

local rainbowHue = 0
table.insert(connections, RunService.RenderStepped:Connect(function(dt)
	Camera = Workspace.CurrentCamera
	if not Camera then return end

	if fovCircle then
		pcall(function()
			if fovCircleEnabled then
				rainbowHue = (rainbowHue + dt * 0.35) % 1
				fovCircle.Position = Vector2.new(Camera.ViewportSize.X * 0.5, Camera.ViewportSize.Y * 0.5)
				fovCircle.Radius = fovRadius
				fovCircle.Color = Color3.fromHSV(rainbowHue, 1, 1)
				fovCircle.Visible = true
			else
				fovCircle.Visible = false
			end
		end)
	end

	if sniperMotionEnabled and isHoldingRightClick and ScopeOverlay.Visible then
		ScanLine.Position = UDim2.fromScale(0.5, 0.22 + ((os.clock() * 0.9) % 1) * 0.56)
		local prevReady = chargeProgress >= 0.999
		chargeProgress = math.clamp(chargeProgress + (dt / CHARGE_DURATION), 0, 1)
		local nowReady = chargeProgress >= 0.999
		applyHudChargeVisual(chargeProgress, (not prevReady) and nowReady)
		wasChargeReady = nowReady
	end

	local aimActive = playerAimbotEnabled or aiAimbotEnabled
	if espEnabled or healthEspEnabled or highlightEnabled or laserEnabled or aimActive then
		local now = os.clock()
		if now - lastRefresh >= 0.35 then
			lastRefresh = now
			refreshTargetModels()
			checkKills()
		end
	end

	if aimActive and isHoldingRightClick then
		if not isTargetValid(lockedTarget) then lockedTarget = getClosestVisibleHeadInFOV() end
		if lockedTarget then
			if lockedTarget ~= lastLockedTarget then lastLockedTarget = lockedTarget; pulseLockTick() end
			if lockedTarget.Parent and lockedTarget.Parent:IsA("Model") then lastAimedModel = lockedTarget.Parent end
			local aimPos = getHeadAimPos(lockedTarget)
			local screenPos, onScreen = Camera:WorldToViewportPoint(aimPos)
			local inFront = onScreen and screenPos.Z > 0

			if inFront then
				local targetVector = Vector2.new(screenPos.X, screenPos.Y) - Vector2.new(Camera.ViewportSize.X * 0.5, Camera.ViewportSize.Y * 0.5)
				if mousemoverel and targetVector.Magnitude > 0.5 then
					local smoothFactor = aimSensitivity * math.clamp(Camera.FieldOfView / 70, 0.15, 1.0)
					mousemoverel(math.clamp(targetVector.X * smoothFactor, -100, 100), math.clamp(targetVector.Y * smoothFactor, -100, 100))
				end
			elseif spinEnabled then
				local camPos = Camera.CFrame.Position
				local desiredCF = CFrame.lookAt(camPos, aimPos)
				local alpha = math.clamp(dt * (4 + aimSensitivity * 6), 0.05, 0.45)
				Camera.CFrame = Camera.CFrame:Lerp(desiredCF, alpha)
			end
		end
	else
		lockedTarget, lastLockedTarget = nil, nil
	end

	if espEnabled or healthEspEnabled or highlightEnabled or laserEnabled then
		local active = {}
		local camPos = Camera.CFrame.Position
		for _, entry in ipairs(cachedModels) do
			local obj, hum, hrp, head = entry.model, entry.hum, entry.hrp, entry.head
			if obj.Parent and hum.Health > 0 and hrp.Parent and head.Parent then
				local dist = (hrp.Position - camPos).Magnitude
				if dist <= MAX_DISTANCE then
					active[obj] = true
					local targetColor = isPlayerModel(obj) and PLAYER_COLOR or AI_COLOR
					if highlightEnabled then
						local hl = getHighlight(obj); hl.FillColor = targetColor; hl.OutlineColor = targetColor; hl.Enabled = true
					elseif highlightCache[obj] then highlightCache[obj].Enabled = false end

					if espEnabled or healthEspEnabled then
						local drawings = getEspDrawings(obj)
						local hrpPos, onScreen = Camera:WorldToViewportPoint(hrp.Position)
						if onScreen and hrpPos.Z > 0 then
							local headPos = Camera:WorldToViewportPoint(head.Position + Vector3.new(0, 0.6, 0))
							local legPos = Camera:WorldToViewportPoint(hrp.Position - Vector3.new(0, 3, 0))
							local height = math.max(10, math.abs(headPos.Y - legPos.Y))
							local width = height / 2
							if espEnabled then drawings.box.Size = Vector2.new(width, height); drawings.box.Position = Vector2.new(hrpPos.X - width / 2, headPos.Y); drawings.box.Color = targetColor; drawings.box.Visible = true else drawings.box.Visible = false end
							if healthEspEnabled then drawings.nameText.Text = string.format("%s [%d/%d] %.0fm", obj.Name, math.floor(hum.Health), math.floor(hum.MaxHealth), dist); drawings.nameText.Color = targetColor; drawings.nameText.Position = Vector2.new(hrpPos.X, headPos.Y - 18); drawings.nameText.Visible = true else drawings.nameText.Visible = false end
						else drawings.box.Visible = false; drawings.nameText.Visible = false end
					elseif espCache[obj] then espCache[obj].box.Visible = false; espCache[obj].nameText.Visible = false end

					if laserEnabled then
						local data = getLaserDrawing(obj)
						local startWorld = head.Position
						local endWorld = startWorld + (head.CFrame.LookVector * 15)
						local startScreen, startOn = Camera:WorldToViewportPoint(startWorld)
						local endScreen, endOn = Camera:WorldToViewportPoint(endWorld)
						if startOn or endOn then data.line.From = Vector2.new(startScreen.X, startScreen.Y); data.line.To = Vector2.new(endScreen.X, endScreen.Y); data.line.Color = targetColor; data.line.Visible = true else data.line.Visible = false end
					elseif laserCache[obj] then laserCache[obj].line.Visible = false end
				end
			end
		end
		for model in pairs(espCache) do if not active[model] then removeModelCache(model) end end
		for model in pairs(highlightCache) do if not active[model] then removeModelCache(model) end end
		for model in pairs(laserCache) do if not active[model] then removeModelCache(model) end end
	end
end))

table.insert(connections, RunService.Stepped:Connect(function()
	local char = LocalPlayer.Character
	if not char then return end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	if hrp and humanoid then
		if speedEnabled and humanoid.MoveDirection.Magnitude > 0 then
			local currentVel = hrp.AssemblyLinearVelocity
			local moveDir = humanoid.MoveDirection
			hrp.AssemblyLinearVelocity = Vector3.new(moveDir.X * speedSetting, currentVel.Y, moveDir.Z * speedSetting)
		end
		if jumpEnabled then
			local state = humanoid:GetState()
			if state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.Freefall then
				local currentVel = hrp.AssemblyLinearVelocity
				if currentVel.Y > -5 and currentVel.Y < 15 then
					hrp.AssemblyLinearVelocity = Vector3.new(currentVel.X, jumpSetting, currentVel.Z)
				end
			end
		end
	end
end))

setCardState(fovCircleEnabled, FovLed, FovStroke, FovPill, FovPillTxt)
switchTab("COMBAT")
updateMetaHeader()
