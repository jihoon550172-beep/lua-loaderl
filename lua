-- === [APEX SUITE - Unified Combat / Visual / Movement Control Panel] ===
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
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
-- Combat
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
local trackedHealth: {[Humanoid]: number} = {}

-- Visual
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

-- Movement
local speedEnabled = false
local speedSetting = 100
local jumpEnabled = false
local jumpSetting = 55

local frameSkip = 0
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

-- === [숨김 상태 복원용 플로팅 칩] ===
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
local MiniStroke = Instance.new("UIStroke", MiniChip)
MiniStroke.Color = CYAN
MiniStroke.Transparency = 0.55
MiniStroke.Thickness = 1

-- === [미래 저격 차지 HUD 오버레이] ===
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

-- === [메인 패널 (고급 다크 글래스 + 이중 테두리)] ===
local Frame = Instance.new("Frame")
Frame.Size = UDim2.fromOffset(304, 446)
Frame.Position = UDim2.new(0.035, 0, 0.16, 0)
Frame.BackgroundColor3 = Color3.fromRGB(11, 13, 18)
Frame.BackgroundTransparency = 0.04
Frame.Active = true
Frame.Draggable = true
Frame.Parent = ScreenGui
Instance.new("UICorner", Frame).CornerRadius = UDim.new(0, 14)

local OuterStroke = Instance.new("UIStroke", Frame)
OuterStroke.Color = Color3.fromRGB(120, 215, 255)
OuterStroke.Transparency = 0.76
OuterStroke.Thickness = 1

local FrameGrad = Instance.new("UIGradient", Frame)
FrameGrad.Rotation = 145
FrameGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(26, 31, 44)),
	ColorSequenceKeypoint.new(0.55, Color3.fromRGB(14, 17, 24)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(9, 11, 16)),
})

local InnerFrame = Instance.new("Frame")
InnerFrame.Size = UDim2.new(1, -8, 1, -8)
InnerFrame.Position = UDim2.fromOffset(4, 4)
InnerFrame.BackgroundTransparency = 1
InnerFrame.Parent = Frame
Instance.new("UICorner", InnerFrame).CornerRadius = UDim.new(0, 11)

local InnerStroke = Instance.new("UIStroke", InnerFrame)
InnerStroke.Color = Color3.fromRGB(255, 255, 255)
InnerStroke.Transparency = 0.93
InnerStroke.Thickness = 1

-- 상단 헤더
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
local HideStroke = Instance.new("UIStroke", HideButton)
HideStroke.Color = Color3.fromRGB(255, 255, 255)
HideStroke.Transparency = 0.88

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
local CloseStroke = Instance.new("UIStroke", CloseButton)
CloseStroke.Color = Color3.fromRGB(255, 100, 115)
CloseStroke.Transparency = 0.72

-- === [탭 바] ===
local TabBar = Instance.new("Frame")
TabBar.Size = UDim2.new(1, -20, 0, 32)
TabBar.Position = UDim2.fromOffset(10, 62)
TabBar.BackgroundColor3 = Color3.fromRGB(16, 20, 29)
TabBar.Parent = InnerFrame
Instance.new("UICorner", TabBar).CornerRadius = UDim.new(0, 8)
local TabBarStroke = Instance.new("UIStroke", TabBar)
TabBarStroke.Color = Color3.fromRGB(255, 255, 255)
TabBarStroke.Transparency = 0.92

local PagesContainer = Instance.new("Frame")
PagesContainer.Size = UDim2.new(1, -20, 1, -142)
PagesContainer.Position = UDim2.fromOffset(10, 102)
PagesContainer.BackgroundTransparency = 1
PagesContainer.Parent = InnerFrame

local tabs = {}
local pages = {}
local currentTab = "COMBAT"

local function createTab(id: string, label: string, orderIdx: number)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1 / 3, -6, 1, -6)
	btn.Position = UDim2.new((orderIdx - 1) / 3, 3, 0, 3)
	btn.BackgroundColor3 = Color3.fromRGB(26, 32, 45)
	btn.BackgroundTransparency = 1
	btn.TextColor3 = Color3.fromRGB(130, 142, 165)
	btn.TextSize = 10.5
	btn.Font = Enum.Font.GothamBold
	btn.Text = label
	btn.Parent = TabBar
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

	local page = Instance.new("Frame")
	page.Size = UDim2.fromScale(1, 1)
	page.BackgroundTransparency = 1
	page.Visible = false
	page.Parent = PagesContainer

	tabs[id] = btn
	pages[id] = page
	return btn, page
end

local combatTabBtn, CombatPage = createTab("COMBAT", "⚔ COMBAT", 1)
local visualTabBtn, VisualPage = createTab("VISUAL", "👁 VISUAL", 2)
local moveTabBtn,   MovePage   = createTab("MOVE",   "⚡ MOVE",   3)

local function switchTab(id: string)
	currentTab = id
	for k, btn in pairs(tabs) do
		local active = (k == id)
		pages[k].Visible = active
		TweenService:Create(btn, TweenInfo.new(0.14), {
			BackgroundTransparency = active and 0 or 1,
			TextColor3 = active and CYAN or Color3.fromRGB(130, 142, 165),
		}):Play()
	end
end

combatTabBtn.MouseButton1Click:Connect(function() switchTab("COMBAT") end)
visualTabBtn.MouseButton1Click:Connect(function() switchTab("VISUAL") end)
moveTabBtn.MouseButton1Click:Connect(function()   switchTab("MOVE") end)

-- 하단 텔레메트리 푸터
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

-- === [UI 숨기기 / 보이기] ===
local function setUiVisible(visible: boolean)
	Frame.Visible = visible
	MiniChip.Visible = not visible
end

HideButton.MouseButton1Click:Connect(function() setUiVisible(false) end)
MiniChip.MouseButton1Click:Connect(function() setUiVisible(true) end)

-- === [헤더 상태 업데이트] ===
local function updateMetaHeader()
	local count = (playerAimbotEnabled and 1 or 0)
		+ (aiAimbotEnabled and 1 or 0)
		+ (noRecoilEnabled and 1 or 0)
		+ (fastFireEnabled and 1 or 0)
		+ (sniperMotionEnabled and 1 or 0)
		+ (espEnabled and 1 or 0)
		+ (healthEspEnabled and 1 or 0)
		+ (highlightEnabled and 1 or 0)
		+ (laserEnabled and 1 or 0)
		+ (speedEnabled and 1 or 0)
		+ (jumpEnabled and 1 or 0)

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

-- === [카드형 토글 빌더] ===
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

	card.MouseEnter:Connect(function()
		TweenService:Create(card, TweenInfo.new(0.14), { BackgroundColor3 = Color3.fromRGB(26, 31, 43) }):Play()
	end)
	card.MouseLeave:Connect(function()
		TweenService:Create(card, TweenInfo.new(0.14), { BackgroundColor3 = Color3.fromRGB(19, 23, 32) }):Play()
	end)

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

-- === [COMBAT TAB] ===
local PlayerAimCard, PlayerLed, PlayerStroke, PlayerPill, PlayerPillTxt = createToggleCard(CombatPage, 0,   38, "플레이어 에임봇", "PVP · HEAD ONLY")
local AiAimCard,     AiLed,     AiStroke,     AiPill,     AiPillTxt     = createToggleCard(CombatPage, 43,  38, "AI 에임봇",        "PVE · HEAD ONLY")
local NoRecoilCard,  RecoilLed, RecoilStroke, RecoilPill, RecoilPillTxt = createToggleCard(CombatPage, 86,  38, "반동 제거",        "RECOIL · SPREAD 0")
local FastFireCard,  FireLed,   FireStroke,   FirePill,   FirePillTxt   = createToggleCard(CombatPage, 129, 38, "초고속 연사",      "COOLDOWN 0.001")
local SniperCard,    SniperLed, SniperStroke, SniperPill, SniperPillTxt = createToggleCard(CombatPage, 172, 38, "미래 저격 모션",   "RMB CHARGE HUD")

local SensContainer = Instance.new("Frame")
SensContainer.Size = UDim2.new(1, 0, 0, 78)
SensContainer.Position = UDim2.fromOffset(0, 218)
SensContainer.BackgroundColor3 = Color3.fromRGB(17, 20, 29)
SensContainer.Parent = CombatPage
Instance.new("UICorner", SensContainer).CornerRadius = UDim.new(0, 9)
local SensStroke = Instance.new("UIStroke", SensContainer)
SensStroke.Color = Color3.fromRGB(255, 255, 255)
SensStroke.Transparency = 0.91

local SensTitle = Instance.new("TextLabel")
SensTitle.Size = UDim2.new(0.55, 0, 0, 18)
SensTitle.Position = UDim2.fromOffset(12, 7)
SensTitle.BackgroundTransparency = 1
SensTitle.TextColor3 = Color3.fromRGB(155, 168, 192)
SensTitle.TextSize = 10
SensTitle.Font = Enum.Font.GothamBold
SensTitle.TextXAlignment = Enum.TextXAlignment.Left
SensTitle.Text = "SENSITIVITY (0.01~5.00)"
SensTitle.Parent = SensContainer

local SensInput = Instance.new("TextBox")
SensInput.Size = UDim2.fromOffset(58, 20)
SensInput.Position = UDim2.new(1, -70, 0, 6)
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
BarTrack.Position = UDim2.fromOffset(12, 32)
BarTrack.BackgroundColor3 = Color3.fromRGB(32, 38, 52)
BarTrack.BorderSizePixel = 0
BarTrack.Parent = SensContainer
Instance.new("UICorner", BarTrack).CornerRadius = UDim.new(1, 0)

local BarFill = Instance.new("Frame")
BarFill.Size = UDim2.fromScale(aimSensitivity / 5, 1)
BarFill.BackgroundColor3 = CYAN
BarFill.BorderSizePixel = 0
BarFill.Parent = BarTrack
Instance.new("UICorner", BarFill).CornerRadius = UDim.new(1, 0)

local function createStepBtn(text: string, posX: number, width: number)
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(width, 24)
	b.Position = UDim2.new(posX, 0, 0, 44)
	b.BackgroundColor3 = Color3.fromRGB(28, 33, 46)
	b.TextColor3 = Color3.fromRGB(224, 232, 246)
	b.TextSize = 10
	b.Font = Enum.Font.GothamBold
	b.Text = text
	b.Parent = SensContainer
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	return b
end

local MinusFineBtn = createStepBtn("-.01", 0.04, 46)
local MinusBigBtn  = createStepBtn("-.5",  0.23, 40)
local PlusBigBtn   = createStepBtn("+.5",  0.40, 40)
local PlusFineBtn  = createStepBtn("+.01", 0.57, 46)
local ResetBtn     = createStepBtn("MIN",  0.77, 48)

local function refreshSensUi()
	aimSensitivity = math.clamp(math.floor(aimSensitivity * 100 + 0.5) / 100, 0.01, 5.00)
	SensInput.Text = string.format("%.2f", aimSensitivity)
	TweenService:Create(BarFill, TweenInfo.new(0.12), { Size = UDim2.fromScale(aimSensitivity / 5, 1) }):Play()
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

-- === [VISUAL TAB] ===
local EspCard,       EspLed,  EspStroke,  EspPill,  EspPillTxt  = createToggleCard(VisualPage, 0,   44, "ESP 박스",          "2D BOUNDING BOX")
local HealthEspCard, HelLed,  HelStroke,  HelPill,  HelPillTxt  = createToggleCard(VisualPage, 50,  44, "이름 및 체력",       "NAME · HP · DIST")
local HighlightCard, HighLed, HighStroke, HighPill, HighPillTxt = createToggleCard(VisualPage, 100, 44, "발광 (Highlight)",  "CHAMS OUTLINE")
local LaserCard,     LasLed,  LasStroke,  LasPill,  LasPillTxt  = createToggleCard(VisualPage, 150, 44, "시선 레이저",        "HEAD LOOK RAY")

-- === [MOVE TAB] ===
local SpeedCard, SpdLed, SpdStroke, SpdPill, SpdPillTxt = createToggleCard(MovePage, 0,  44, "스피드 핵",   "HOTKEY: L")
local JumpCard,  JmpLed, JmpStroke, JmpPill, JmpPillTxt = createToggleCard(MovePage, 50, 44, "점프력 강화", "HOTKEY: B")

local function createValueBoxCard(posY: number, title: string, defaultVal: number, onChanged: (number) -> ())
	local wrap = Instance.new("Frame")
	wrap.Size = UDim2.new(1, 0, 0, 48)
	wrap.Position = UDim2.fromOffset(0, posY)
	wrap.BackgroundColor3 = Color3.fromRGB(17, 20, 29)
	wrap.Parent = MovePage
	Instance.new("UICorner", wrap).CornerRadius = UDim.new(0, 9)
	local s = Instance.new("UIStroke", wrap)
	s.Color = Color3.fromRGB(255, 255, 255)
	s.Transparency = 0.91

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.6, 0, 1, 0)
	lbl.Position = UDim2.fromOffset(12, 0)
	lbl.BackgroundTransparency = 1
	lbl.TextColor3 = Color3.fromRGB(190, 200, 220)
	lbl.TextSize = 11.5
	lbl.Font = Enum.Font.GothamBold
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = title
	lbl.Parent = wrap

	local box = Instance.new("TextBox")
	box.Size = UDim2.fromOffset(80, 26)
	box.Position = UDim2.new(1, -92, 0.5, -13)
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
		if num and num > 0 then
			onChanged(num)
		else
			box.Text = tostring(defaultVal)
		end
	end)
end

createValueBoxCard(108, "스피드 수치", speedSetting, function(v) speedSetting = v end)
createValueBoxCard(162, "점프력 수치", jumpSetting,  function(v) jumpSetting = v end)

-- === [Visual 캐시 정리 함수] ===
local function removeModelCache(model)
	if espCache[model] then
		pcall(function() espCache[model].box:Remove() end)
		pcall(function() espCache[model].nameText:Remove() end)
		espCache[model] = nil
	end
	if highlightCache[model] then
		pcall(function() highlightCache[model]:Destroy() end)
		highlightCache[model] = nil
	end
	if laserCache[model] then
		pcall(function() laserCache[model].line:Remove() end)
		laserCache[model] = nil
	end
	if modelConnections[model] then
		for _, conn in ipairs(modelConnections[model]) do
			pcall(function() conn:Disconnect() end)
		end
		modelConnections[model] = nil
	end
end

local function cleanupAll()
	lockedTarget = nil
	lastAimedModel = nil
	lastLockedTarget = nil
	setSniperHudActive(false)

	for _, c in ipairs(connections) do
		pcall(function() c:Disconnect() end)
	end
	table.clear(connections)

	for model in pairs(modelConnections) do
		removeModelCache(model)
	end
	for model in pairs(espCache) do removeModelCache(model) end
	for model in pairs(highlightCache) do removeModelCache(model) end
	for model in pairs(laserCache) do removeModelCache(model) end
	table.clear(espCache)
	table.clear(highlightCache)
	table.clear(laserCache)

	if ScreenGui and ScreenGui.Parent then
		ScreenGui:Destroy()
	end
end

CloseButton.MouseButton1Click:Connect(cleanupAll)

-- === [토글 이벤트 연결] ===
PlayerAimCard.MouseButton1Click:Connect(function()
	playerAimbotEnabled = not playerAimbotEnabled
	setCardState(playerAimbotEnabled, PlayerLed, PlayerStroke, PlayerPill, PlayerPillTxt)
	if not playerAimbotEnabled and not aiAimbotEnabled then lockedTarget = nil end
end)

AiAimCard.MouseButton1Click:Connect(function()
	aiAimbotEnabled = not aiAimbotEnabled
	setCardState(aiAimbotEnabled, AiLed, AiStroke, AiPill, AiPillTxt)
	if not playerAimbotEnabled and not aiAimbotEnabled then lockedTarget = nil end
end)

NoRecoilCard.MouseButton1Click:Connect(function()
	noRecoilEnabled = not noRecoilEnabled
	setCardState(noRecoilEnabled, RecoilLed, RecoilStroke, RecoilPill, RecoilPillTxt)
end)

FastFireCard.MouseButton1Click:Connect(function()
	fastFireEnabled = not fastFireEnabled
	setCardState(fastFireEnabled, FireLed, FireStroke, FirePill, FirePillTxt)
end)

SniperCard.MouseButton1Click:Connect(function()
	sniperMotionEnabled = not sniperMotionEnabled
	setCardState(sniperMotionEnabled, SniperLed, SniperStroke, SniperPill, SniperPillTxt, ACCENT)
	if not sniperMotionEnabled then
		setSniperHudActive(false)
	elseif isHoldingRightClick then
		setSniperHudActive(true)
	end
end)

EspCard.MouseButton1Click:Connect(function()
	espEnabled = not espEnabled
	setCardState(espEnabled, EspLed, EspStroke, EspPill, EspPillTxt)
	if not espEnabled then
		for _, data in pairs(espCache) do
			if data.box then data.box.Visible = false end
		end
	end
end)

HealthEspCard.MouseButton1Click:Connect(function()
	healthEspEnabled = not healthEspEnabled
	setCardState(healthEspEnabled, HelLed, HelStroke, HelPill, HelPillTxt)
	if not healthEspEnabled then
		for _, data in pairs(espCache) do
			if data.nameText then data.nameText.Visible = false end
		end
	end
end)

HighlightCard.MouseButton1Click:Connect(function()
	highlightEnabled = not highlightEnabled
	setCardState(highlightEnabled, HighLed, HighStroke, HighPill, HighPillTxt)
	if not highlightEnabled then
		for _, hl in pairs(highlightCache) do
			if hl then hl.Enabled = false end
		end
	end
end)

LaserCard.MouseButton1Click:Connect(function()
	laserEnabled = not laserEnabled
	setCardState(laserEnabled, LasLed, LasStroke, LasPill, LasPillTxt)
	if not laserEnabled then
		for _, data in pairs(laserCache) do
			if data.line then data.line.Visible = false end
		end
	end
end)

local function toggleSpeed()
	speedEnabled = not speedEnabled
	setCardState(speedEnabled, SpdLed, SpdStroke, SpdPill, SpdPillTxt, Color3.fromRGB(110, 255, 184))
end

local function toggleJump()
	jumpEnabled = not jumpEnabled
	setCardState(jumpEnabled, JmpLed, JmpStroke, JmpPill, JmpPillTxt, Color3.fromRGB(110, 255, 184))
end

SpeedCard.MouseButton1Click:Connect(toggleSpeed)
JumpCard.MouseButton1Click:Connect(toggleJump)

-- === [입력 처리] ===
table.insert(connections, UserInputService.InputBegan:Connect(function(input, gp)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		isHoldingRightClick = true
		setSniperHudActive(true)
		updateMetaHeader()
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		if sniperMotionEnabled and isHoldingRightClick and chargeProgress >= 0.999 then
			resetChargeState()
		end
	end
	if gp then return end
	if input.KeyCode == Enum.KeyCode.Insert then
		setUiVisible(not Frame.Visible)
	elseif input.KeyCode == Enum.KeyCode.L then
		toggleSpeed()
	elseif input.KeyCode == Enum.KeyCode.B then
		toggleJump()
	end
end))

table.insert(connections, UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		isHoldingRightClick = false
		lockedTarget = nil
		lastLockedTarget = nil
		setSniperHudActive(false)
		updateMetaHeader()
	end
end))

-- === [Combat 로직] ===
local function playKillHighlight(model: Model?)
	killCount += 1
	KillBadge.Text = "KILLS " .. tostring(killCount)
	KillBadge.TextColor3 = Color3.fromRGB(255, 235, 160)
	TweenService:Create(KillBadge, TweenInfo.new(0.35), { TextColor3 = Color3.fromRGB(255, 185, 85) }):Play()

	if model and model.Parent then
		local hl = Instance.new("Highlight")
		hl.Adornee = model
		hl.FillColor = Color3.fromRGB(255, 140, 0)
		hl.OutlineColor = Color3.fromRGB(255, 255, 255)
		hl.FillTransparency = 0.35
		hl.OutlineTransparency = 0
		hl.Parent = CoreGui
		task.delay(HIGHLIGHT_SEC, function()
			if hl and hl.Parent then hl:Destroy() end
		end)
	end
end

local function triggerKillHighlight(model: Model?)
	local now = os.clock()
	if now - lastKillTime < KILL_COOLDOWN then return end
	lastKillTime = now
	playKillHighlight(model)
end

local function checkKills()
	for _, obj in ipairs(Workspace:GetDescendants()) do
		if obj:IsA("Humanoid") then
			local model = obj.Parent
			if model and model:IsA("Model") and model ~= LocalPlayer.Character then
				local prev = trackedHealth[obj]
				local hp = obj.Health
				if prev ~= nil and prev > 0 and hp <= 0 then
					if model == lastAimedModel or isHoldingRightClick then
						triggerKillHighlight(model)
					end
				end
				trackedHealth[obj] = hp
			end
		end
	end
end

local function applyWeaponMods(tool: Instance?)
	if not tool then return end
	for _, desc in ipairs(tool:GetDescendants()) do
		if desc:IsA("NumberValue") or desc:IsA("IntValue") then
			local n = desc.Name:lower()
			if noRecoilEnabled and (n:find("recoil") or n:find("spread") or n:find("kick")) then
				pcall(function() desc.Value = 0 end)
			end
			if fastFireEnabled and (n:find("cooldown") or n:find("firerate") or n:find("fire_rate") or n:find("delay") or n:find("interval")) then
				pcall(function() desc.Value = 0.001 end)
			end
		end
	end
	pcall(function()
		for attrName, val in pairs(tool:GetAttributes()) do
			local n = tostring(attrName):lower()
			if type(val) == "number" then
				if noRecoilEnabled and (n:find("recoil") or n:find("spread") or n:find("kick")) then
					tool:SetAttribute(attrName, 0)
				end
				if fastFireEnabled and (n:find("cooldown") or n:find("delay") or n:find("interval")) then
					tool:SetAttribute(attrName, 0.001)
				end
			end
		end
	end)
end

local function scanTools()
	if not (noRecoilEnabled or fastFireEnabled) then return end
	local char = LocalPlayer.Character
	if char then
		for _, child in ipairs(char:GetChildren()) do
			if child:IsA("Tool") then applyWeaponMods(child) end
		end
	end
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	if backpack then
		for _, child in ipairs(backpack:GetChildren()) do
			if child:IsA("Tool") then applyWeaponMods(child) end
		end
	end
end

local function isPlayerModel(model)
	return Players:GetPlayerFromCharacter(model) ~= nil
end

local function getHeadPart(model)
	local head = model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then return head end
	return nil
end

local function getHeadAimPos(headPart)
	return headPart.Position + Vector3.new(0, HEAD_Y_OFFSET, 0)
end

local function isVisible(aimPos, characterModel)
	local cameraPos = Camera.CFrame.Position
	local direction = aimPos - cameraPos
	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude
	raycastParams.FilterDescendantsInstances = {LocalPlayer.Character, characterModel}

	local raycastResult = Workspace:Raycast(cameraPos, direction, raycastParams)
	return not raycastResult or raycastResult.Instance:IsDescendantOf(characterModel)
end

local function isTargetValid(headPart)
	if not headPart or not headPart.Parent or headPart.Name ~= "Head" then return false end
	local model = headPart.Parent
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or model == LocalPlayer.Character then return false end

	local targetIsPlayer = isPlayerModel(model)
	local isValidMode = (playerAimbotEnabled and targetIsPlayer) or (aiAimbotEnabled and not targetIsPlayer)
	if not isValidMode then return false end

	return isVisible(getHeadAimPos(headPart), model)
end

local function getClosestVisibleHeadInFOV()
	local closestHead = nil
	local shortestDistance = math.huge
	local screenCenter = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)

	local function scanFolder(parent)
		for _, obj in ipairs(parent:GetChildren()) do
			if obj:IsA("Model") then
				local head = getHeadPart(obj)
				if head and isTargetValid(head) then
					local screenPos, onScreen = Camera:WorldToViewportPoint(getHeadAimPos(head))
					if onScreen and screenPos.Z > 0 then
						local distance = (Vector2.new(screenPos.X, screenPos.Y) - screenCenter).Magnitude
						if distance < shortestDistance then
							shortestDistance = distance
							closestHead = head
						end
					end
				end
			end
			if obj:IsA("Folder") or obj:IsA("Model") then scanFolder(obj) end
		end
	end

	scanFolder(Workspace)
	return closestHead
end

-- === [Visual 로직] ===
local function bindModelCleanup(model, humanoid)
	if modelConnections[model] then return end
	local conns = {}
	if humanoid then
		table.insert(conns, humanoid.Died:Connect(function()
			removeModelCache(model)
		end))
	end
	table.insert(conns, model.AncestryChanged:Connect(function(_, parent)
		if not parent then
			removeModelCache(model)
		end
	end))
	modelConnections[model] = conns
end

local function refreshTargetModels()
	local nextList = {}
	local seen = {}
	for _, obj in ipairs(Workspace:GetDescendants()) do
		if obj:IsA("Model") and obj ~= LocalPlayer.Character and not seen[obj] then
			local hum = obj:FindFirstChildOfClass("Humanoid")
			local hrp = obj:FindFirstChild("HumanoidRootPart")
			local head = obj:FindFirstChild("Head")
			if hum and hum.Health > 0 and hrp and head then
				seen[obj] = true
				table.insert(nextList, {model = obj, hum = hum, hrp = hrp, head = head})
				bindModelCleanup(obj, hum)
			end
		end
	end
	cachedModels = nextList
end

local function getEspDrawings(targetModel)
	if not espCache[targetModel] then
		local box = Drawing.new("Square")
		box.Visible = false
		box.Thickness = 1.5
		box.Filled = false
		box.Transparency = 0.8

		local nameText = Drawing.new("Text")
		nameText.Visible = false
		nameText.Center = true
		nameText.Outline = true
		nameText.Size = 14

		espCache[targetModel] = {box = box, nameText = nameText}
	end
	return espCache[targetModel]
end

local function getHighlight(targetModel)
	if not highlightCache[targetModel] then
		local hl = Instance.new("Highlight")
		hl.Adornee = targetModel
		hl.FillTransparency = 0.5
		hl.OutlineTransparency = 0
		hl.Parent = parentGui
		highlightCache[targetModel] = hl
	end
	return highlightCache[targetModel]
end

local function getLaserDrawing(targetModel)
	if not laserCache[targetModel] then
		local line = Drawing.new("Line")
		line.Visible = false
		line.Thickness = 1.5
		line.Transparency = 0.8
		laserCache[targetModel] = {line = line}
	end
	return laserCache[targetModel]
end

-- === [메인 RenderStepped 루프 (Combat + Visual)] ===
table.insert(connections, RunService.RenderStepped:Connect(function(dt)
	Camera = Workspace.CurrentCamera
	if not Camera then return end

	-- 1) 미래 저격 HUD
	if sniperMotionEnabled and isHoldingRightClick and ScopeOverlay.Visible then
		local scanPos = 0.22 + ((os.clock() * 0.9) % 1) * 0.56
		ScanLine.Position = UDim2.fromScale(0.5, scanPos)

		local prevReady = chargeProgress >= 0.999
		chargeProgress = math.clamp(chargeProgress + (dt / CHARGE_DURATION), 0, 1)
		local nowReady = chargeProgress >= 0.999
		applyHudChargeVisual(chargeProgress, (not prevReady) and nowReady)
		wasChargeReady = nowReady
	end

	-- 2) 무기 모딩 & 킬 체크
	frameSkip += 1
	if frameSkip % 2 == 0 then scanTools() end
	if frameSkip % 6 == 0 then checkKills() end

	-- 3) 에임봇
	local aimActive = playerAimbotEnabled or aiAimbotEnabled
	if aimActive and isHoldingRightClick then
		if not isTargetValid(lockedTarget) then
			lockedTarget = getClosestVisibleHeadInFOV()
		end
		if lockedTarget then
			if lockedTarget ~= lastLockedTarget then
				lastLockedTarget = lockedTarget
				pulseLockTick()
			end
			if lockedTarget.Parent and lockedTarget.Parent:IsA("Model") then
				lastAimedModel = lockedTarget.Parent
			end
			local aimPos = getHeadAimPos(lockedTarget)
			local screenPos, onScreen = Camera:WorldToViewportPoint(aimPos)
			if onScreen and screenPos.Z > 0 then
				local screenCenter = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
				local targetVector = Vector2.new(screenPos.X, screenPos.Y) - screenCenter
				if mousemoverel and targetVector.Magnitude > 0.5 then
					local fovScale = math.clamp(Camera.FieldOfView / 70, 0.15, 1.0)
					local smoothFactor = aimSensitivity * fovScale
					mousemoverel(
						math.clamp(targetVector.X * smoothFactor, -100, 100),
						math.clamp(targetVector.Y * smoothFactor, -100, 100)
					)
				end
			end
		end
	else
		lockedTarget = nil
		lastLockedTarget = nil
	end

	-- 4) Visual (ESP / Highlight / Laser)
	if espEnabled or healthEspEnabled or highlightEnabled or laserEnabled then
		local now = os.clock()
		if now - lastRefresh >= 0.35 then
			lastRefresh = now
			refreshTargetModels()
		end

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
						local hl = getHighlight(obj)
						hl.FillColor = targetColor
						hl.OutlineColor = targetColor
						hl.Enabled = true
					elseif highlightCache[obj] then
						highlightCache[obj].Enabled = false
					end

					if espEnabled or healthEspEnabled then
						local drawings = getEspDrawings(obj)
						local hrpPos, onScreen = Camera:WorldToViewportPoint(hrp.Position)
						if onScreen and hrpPos.Z > 0 then
							local headPos = Camera:WorldToViewportPoint(head.Position + Vector3.new(0, 0.6, 0))
							local legPos = Camera:WorldToViewportPoint(hrp.Position - Vector3.new(0, 3, 0))
							local height = math.max(10, math.abs(headPos.Y - legPos.Y))
							local width = height / 2

							if espEnabled then
								drawings.box.Size = Vector2.new(width, height)
								drawings.box.Position = Vector2.new(hrpPos.X - width / 2, headPos.Y)
								drawings.box.Color = targetColor
								drawings.box.Visible = true
							else
								drawings.box.Visible = false
							end

							if healthEspEnabled then
								drawings.nameText.Text = string.format("%s [%d/%d] %.0fm", obj.Name, math.floor(hum.Health), math.floor(hum.MaxHealth), dist)
								drawings.nameText.Color = targetColor
								drawings.nameText.Position = Vector2.new(hrpPos.X, headPos.Y - 18)
								drawings.nameText.Visible = true
							else
								drawings.nameText.Visible = false
							end
						else
							drawings.box.Visible = false
							drawings.nameText.Visible = false
						end
					elseif espCache[obj] then
						espCache[obj].box.Visible = false
						espCache[obj].nameText.Visible = false
					end

					if laserEnabled then
						local data = getLaserDrawing(obj)
						local startWorld = head.Position
						local endWorld = startWorld + (head.CFrame.LookVector * 15)
						local startScreen, startOn = Camera:WorldToViewportPoint(startWorld)
						local endScreen, endOn = Camera:WorldToViewportPoint(endWorld)
						if startOn or endOn then
							data.line.From = Vector2.new(startScreen.X, startScreen.Y)
							data.line.To = Vector2.new(endScreen.X, endScreen.Y)
							data.line.Color = targetColor
							data.line.Visible = true
						else
							data.line.Visible = false
						end
					elseif laserCache[obj] then
						laserCache[obj].line.Visible = false
					end
				end
			end
		end

		for model in pairs(espCache) do
			if not active[model] then removeModelCache(model) end
		end
		for model in pairs(highlightCache) do
			if not active[model] then removeModelCache(model) end
		end
		for model in pairs(laserCache) do
			if not active[model] then removeModelCache(model) end
		end
	end
end))

-- === [Movement Stepped 루프] ===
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

switchTab("COMBAT")
updateMetaHeader()
