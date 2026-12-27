-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Wewoc (github.com/wewoc)
-- HealObserver: shows the mana of the focus target (WoW Forever).
-- Mana values are secret on this client: they are handed to the game's own widgets and never compared or calculated with.
-- The buffs of the focus can only be read outside combat, so drinking is only reported there.

local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local DRINK_SPELL = 430                          -- "Drink", for its name in the client language

local TEXT = (GetLocale() == "deDE")
    and { drinking = "TRINKT", options = "HealObserver Optionen", yellow = "Gelb unter", red = "Rot unter",
        percent = "Prozentwert anzeigen", aggroBlink = "Aggro: blinken", aggroSound = "Aggro: Ton",
        defaults = "Standardwerte" }
    or { drinking = "DRINKING", options = "HealObserver Options", yellow = "Yellow below", red = "Red below",
        percent = "Show percent", aggroBlink = "Aggro: blink", aggroSound = "Aggro: sound",
        defaults = "Defaults" }

local DEFAULTS = { yellow = 50, red = 25, showPercent = true, aggroBlink = true, aggroSound = true }
local HIT_SECONDS = 5                            -- how long one hit on the focus keeps the warning up

local inCombat = false
local drinking = false
local drinkNames = { ["Drink"] = true, ["Trinken"] = true }
local curve

local function IsSecret(v)
    return type(issecretvalue) == "function" and issecretvalue(v) and true or false
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

local window = CreateFrame("Frame", "HealObserverWindow", UIParent)
window:SetSize(240, 72)
window:SetPoint("CENTER", 0, 150)
window:SetClampedToScreen(true)
window:SetMovable(true)
window:SetResizable(true)
pcall(window.SetResizeBounds, window, 140, 54, 600, 200)
window:RegisterForDrag("LeftButton")
window:Hide()

local back = window:CreateTexture(nil, "BACKGROUND")
back:SetAllPoints()
back:SetColorTexture(0, 0, 0, 0.7)

local bar = CreateFrame("StatusBar", nil, window)
bar:SetPoint("TOPLEFT", 8, -28)                 -- below the title; grows with the window
bar:SetPoint("BOTTOMRIGHT", -8, 8)
bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
bar:SetStatusBarColor(0.2, 0.4, 1)               -- stays if the client offers no color curve

local percent = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
percent:SetPoint("CENTER")

local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOPLEFT", 46, -8)
title:SetPoint("TOPRIGHT", -46, -8)
title:SetWordWrap(false)

-- Drink hint: a blue border, a cup and a word, all on one child frame that pulses as a whole.
local hint = CreateFrame("Frame", nil, window)
hint:SetAllPoints()
hint:Hide()

local function Edge(point, otherPoint, width, height)
    local line = hint:CreateTexture(nil, "OVERLAY")
    line:SetColorTexture(0.2, 0.7, 1, 1)
    line:SetPoint(point)
    line:SetPoint(otherPoint)
    if width then line:SetWidth(width) end
    if height then line:SetHeight(height) end
end
Edge("TOPLEFT", "TOPRIGHT", nil, 3)
Edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 3)
Edge("TOPLEFT", "BOTTOMLEFT", 3, nil)
Edge("TOPRIGHT", "BOTTOMRIGHT", 3, nil)

local word = hint:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
word:SetPoint("TOP", 10, -6)
word:SetTextColor(0.4, 0.8, 1)
word:SetText(TEXT.drinking)

local cup = hint:CreateTexture(nil, "OVERLAY")
cup:SetTexture("Interface\\Icons\\INV_Drink_07")
cup:SetSize(18, 18)
cup:SetPoint("RIGHT", word, "LEFT", -6, 0)

local pulse = 0
hint:SetScript("OnUpdate", function(self, elapsed)
    pulse = pulse + elapsed
    self:SetAlpha(0.65 + 0.35 * math.cos(pulse * 4))
end)

---------------------------------------------------------------------------
-- Moving, resizing, locking
---------------------------------------------------------------------------

local lockButton = CreateFrame("Button", nil, window)
lockButton:SetSize(20, 20)
lockButton:SetPoint("TOPRIGHT", -4, -4)

local grip = CreateFrame("Button", nil, window)
grip:SetSize(16, 16)
grip:SetPoint("BOTTOMRIGHT", -1, 1)
grip:SetFrameLevel(bar:GetFrameLevel() + 5)
grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")

local moving = false

local function SavePlace()
    local point, _, relPoint, x, y = window:GetPoint(1)
    local db = HealObserverDB
    db.point, db.relPoint, db.x, db.y = point, relPoint, x, y
    db.width, db.height = window:GetSize()
end

local function StopMoving()
    if not moving then return end
    moving = false
    window:StopMovingOrSizing()
    SavePlace()
end

local function ApplyLock()
    local locked = HealObserverDB.locked
    window:EnableMouse(not locked)               -- a locked window lets clicks through
    if locked then grip:Hide() else grip:Show() end
    lockButton:SetNormalTexture(locked and "Interface\\Buttons\\LockButton-Locked-Up"
        or "Interface\\Buttons\\LockButton-Unlocked-Up")
end

local function RestorePlace()
    HealObserverDB = HealObserverDB or {}
    local db = HealObserverDB
    if db.width and db.height then window:SetSize(db.width, db.height) end
    if db.point then
        window:ClearAllPoints()
        window:SetPoint(db.point, UIParent, db.relPoint, db.x, db.y)
    end
    ApplyLock()
end

window:SetScript("OnDragStart", function()
    if HealObserverDB.locked then return end
    moving = true
    window:StartMoving()
end)
window:SetScript("OnDragStop", StopMoving)
window:SetScript("OnHide", StopMoving)          -- the focus may be cleared while dragging
grip:SetScript("OnMouseDown", function()
    if HealObserverDB.locked then return end
    moving = true
    window:StartSizing("BOTTOMRIGHT")
end)
grip:SetScript("OnMouseUp", StopMoving)
lockButton:SetScript("OnClick", function()
    StopMoving()
    HealObserverDB.locked = not HealObserverDB.locked
    ApplyLock()
end)

---------------------------------------------------------------------------
-- Mana
---------------------------------------------------------------------------

local function BuildCurve()                      -- red below the lower threshold, yellow below the upper one, mana blue above
    local ok, result = pcall(function()
        local c = C_CurveUtil.CreateColorCurve()
        c:SetType(Enum.LuaCurveType.Step)
        c:AddPoint(0, CreateColor(1, 0.1, 0.1, 1))
        c:AddPoint(HealObserverDB.red / 100, CreateColor(1, 0.85, 0, 1))
        c:AddPoint(HealObserverDB.yellow / 100, CreateColor(0.2, 0.4, 1, 1))
        return c
    end)
    return ok and result or nil
end

local function UpdateMana()
    pcall(function()
        bar:SetMinMaxValues(0, UnitPowerMax("focus", MANA))
        bar:SetValue(UnitPower("focus", MANA))
    end)
    pcall(function()
        percent:SetFormattedText("%.0f%%", UnitPowerPercent("focus", MANA, false, CurveConstants and CurveConstants.ScaleTo100))
    end)
    if curve then
        pcall(function()
            local color = UnitPowerPercent("focus", MANA, false, curve)
            bar:GetStatusBarTexture():SetVertexColor(color:GetRGBA())
        end)
    end
end

---------------------------------------------------------------------------
-- Aggro
---------------------------------------------------------------------------

-- Blinking red frame around the window while an enemy targets the focus.
local alarm = CreateFrame("Frame", nil, window)
alarm:SetPoint("TOPLEFT", -5, 5)
alarm:SetPoint("BOTTOMRIGHT", 5, -5)
alarm:Hide()

local fill = alarm:CreateTexture(nil, "BACKGROUND")
fill:SetAllPoints()
fill:SetColorTexture(1, 0, 0, 0.25)

local function RedEdge(point, otherPoint, width, height)
    local line = alarm:CreateTexture(nil, "OVERLAY")
    line:SetColorTexture(1, 0.05, 0.05, 1)
    line:SetPoint(point)
    line:SetPoint(otherPoint)
    if width then line:SetWidth(width) end
    if height then line:SetHeight(height) end
end
RedEdge("TOPLEFT", "TOPRIGHT", nil, 5)
RedEdge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 5)
RedEdge("TOPLEFT", "BOTTOMLEFT", 5, nil)
RedEdge("TOPRIGHT", "BOTTOMRIGHT", 5, nil)

local blink = 0
alarm:SetScript("OnUpdate", function(self, elapsed)
    blink = blink + elapsed
    self:SetAlpha((blink * 3) % 1 < 0.5 and 1 or 0.1)
end)

local aggro = false
local lastAlarm = -100
local hitUntil = 0

local function SetAggro(now)
    if now and not aggro then
        blink = 0
        if HealObserverDB.aggroSound and GetTime() - lastAlarm >= 3 then    -- a flickering threat must not repeat the sound
            lastAlarm = GetTime()
            pcall(PlaySound, (SOUNDKIT and SOUNDKIT.ALARM_CLOCK_WARNING_3) or 12889, "Master")
        end
    end
    aggro = now
    if now and HealObserverDB.aggroBlink then alarm:Show() else alarm:Hide() end
end

-- Status 2 and 3 mean an enemy has the unit as its target. A secret or missing status never warns.
-- The game gives threat only for a fight the player is part of. Outside it a hit on the focus counts instead.
local function FocusIsAttacked()
    local ok, status = pcall(UnitThreatSituation, "focus")
    if ok and not IsSecret(status) and type(status) == "number" and status >= 2 then return true end
    return not inCombat and GetTime() < hitUntil
end

local function UpdateAggro()
    local wanted = HealObserverDB.aggroBlink or HealObserverDB.aggroSound
    SetAggro(wanted and FocusIsAttacked() or false)
end

---------------------------------------------------------------------------
-- Options
---------------------------------------------------------------------------

local options = CreateFrame("Frame", "HealObserverOptions", UIParent)
options:SetSize(260, 246)
options:SetPoint("CENTER", 0, -40)
options:SetFrameStrata("DIALOG")
options:SetClampedToScreen(true)
options:EnableMouse(true)
options:SetMovable(true)
options:RegisterForDrag("LeftButton")
options:SetScript("OnDragStart", options.StartMoving)
options:SetScript("OnDragStop", options.StopMovingOrSizing)
options:Hide()
tinsert(UISpecialFrames, "HealObserverOptions")  -- Escape closes it

local shade = options:CreateTexture(nil, "BACKGROUND")
shade:SetAllPoints()
shade:SetColorTexture(0, 0, 0, 0.85)

local heading = options:CreateFontString(nil, "OVERLAY", "GameFontNormal")
heading:SetPoint("TOP", 0, -10)
heading:SetText(TEXT.options)

local close = CreateFrame("Button", nil, options, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", 0, 0)

local refreshing = false                         -- true while the widgets are set from the saved values
local Apply

local function Slider(top, lowest, highest, onChange)
    local slider = CreateFrame("Slider", nil, options)
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(220, 16)
    slider:SetPoint("TOP", 0, top)
    slider:SetMinMaxValues(lowest, highest)
    slider:SetValueStep(5)
    slider:SetObeyStepOnDrag(true)
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    track:SetHeight(4)
    track:SetColorTexture(0.5, 0.5, 0.5, 0.8)
    local label = slider:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("BOTTOM", slider, "TOP", 0, 2)
    slider.label = label
    slider:SetScript("OnValueChanged", function(_, value)
        if refreshing then return end
        onChange(math.floor(value / 5 + 0.5) * 5)
        Apply()
    end)
    return slider
end

local yellowSlider = Slider(-50, 10, 95, function(value)
    HealObserverDB.yellow = value
    if HealObserverDB.red >= value then HealObserverDB.red = value - 5 end
end)
local redSlider = Slider(-95, 5, 90, function(value)
    HealObserverDB.red = value
    if HealObserverDB.yellow <= value then HealObserverDB.yellow = value + 5 end
end)

local check = CreateFrame("CheckButton", nil, options, "UICheckButtonTemplate")
check:SetPoint("TOPLEFT", 16, -122)
local checkText = check:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
checkText:SetPoint("LEFT", check, "RIGHT", 4, 0)
checkText:SetText(TEXT.percent)

local aggroCheck = CreateFrame("CheckButton", nil, options, "UICheckButtonTemplate")
aggroCheck:SetPoint("TOPLEFT", 16, -150)
local aggroText = aggroCheck:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
aggroText:SetPoint("LEFT", aggroCheck, "RIGHT", 4, 0)
aggroText:SetText(TEXT.aggroBlink)

local soundCheck = CreateFrame("CheckButton", nil, options, "UICheckButtonTemplate")
soundCheck:SetPoint("TOPLEFT", 16, -178)
local soundText = soundCheck:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
soundText:SetPoint("LEFT", soundCheck, "RIGHT", 4, 0)
soundText:SetText(TEXT.aggroSound)

local reset = CreateFrame("Button", nil, options, "UIPanelButtonTemplate")
reset:SetSize(130, 22)
reset:SetPoint("BOTTOM", 0, 10)
reset:SetText(TEXT.defaults)

function Apply()                                 -- widgets, curve and window follow the saved values
    local db = HealObserverDB
    refreshing = true
    yellowSlider:SetValue(db.yellow)
    redSlider:SetValue(db.red)
    check:SetChecked(db.showPercent)
    aggroCheck:SetChecked(db.aggroBlink)
    soundCheck:SetChecked(db.aggroSound)
    refreshing = false
    UpdateAggro()
    yellowSlider.label:SetText(TEXT.yellow .. " " .. db.yellow .. " %")
    redSlider.label:SetText(TEXT.red .. " " .. db.red .. " %")
    if db.showPercent then percent:Show() else percent:Hide() end
    curve = BuildCurve()
    UpdateMana()
end

local function LoadSettings()                    -- anything missing or impossible becomes the default
    local db = HealObserverDB
    if type(db.showPercent) ~= "boolean" then db.showPercent = DEFAULTS.showPercent end
    for _, key in ipairs({ "aggroBlink", "aggroSound" }) do
        if type(db[key]) ~= "boolean" then
            if type(db.aggro) == "boolean" then db[key] = db.aggro else db[key] = DEFAULTS[key] end
        end
    end
    db.aggro = nil                               -- the single switch of 0.4.0 and 0.5.0
    local yellow, red = db.yellow, db.red
    if type(yellow) ~= "number" or type(red) ~= "number" or red < 5 or yellow > 95 or red >= yellow then
        db.yellow, db.red = DEFAULTS.yellow, DEFAULTS.red
    end
    Apply()
end

check:SetScript("OnClick", function(self)
    HealObserverDB.showPercent = self:GetChecked() and true or false
    Apply()
end)
aggroCheck:SetScript("OnClick", function(self)
    HealObserverDB.aggroBlink = self:GetChecked() and true or false
    Apply()
end)
soundCheck:SetScript("OnClick", function(self)
    HealObserverDB.aggroSound = self:GetChecked() and true or false
    Apply()
end)
reset:SetScript("OnClick", function()
    for key, value in pairs(DEFAULTS) do HealObserverDB[key] = value end
    Apply()
end)

local function ToggleOptions()
    if options:IsShown() then options:Hide() else options:Show() end
end

local gear = CreateFrame("Button", nil, window)
gear:SetSize(16, 16)
gear:SetPoint("TOPRIGHT", -26, -6)
gear:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
gear:SetScript("OnClick", ToggleOptions)

SLASH_HEALOBSERVER1 = "/ho"
SLASH_HEALOBSERVER2 = "/healobserver"
SlashCmdList.HEALOBSERVER = ToggleOptions

---------------------------------------------------------------------------
-- Drinking
---------------------------------------------------------------------------

local function FocusIsDrinking()
    if inCombat then return false end
    for index = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "focus", index, "HELPFUL")
        if not ok or IsSecret(aura) or type(aura) ~= "table" then return false end
        local name = aura.name
        if not IsSecret(name) and name and drinkNames[name] then return true end
    end
    return false
end

local function SetDrinking(now)
    if now and not drinking then
        pulse = 0
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master")
    end
    drinking = now
    if now then                                  -- the cup and word take the place of the name
        hint:Show()
        title:Hide()
    else
        hint:Hide()
        title:Show()
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local function Refresh()
    local exists = UnitExists("focus")
    if IsSecret(exists) or not exists then
        SetDrinking(false)
        SetAggro(false)
        window:Hide()
        return
    end
    window:Show()
    local name = UnitName("focus")               -- may be secret: handed to the widget, never looked at
    pcall(title.SetText, title, name)
    UpdateMana()
    UpdateAggro()
    SetDrinking(FocusIsDrinking())
end

local sum = 0
window:SetScript("OnUpdate", function(_, elapsed)    -- runs only while the window is shown
    sum = sum + elapsed
    if sum < 0.2 then return end
    sum = 0
    UpdateMana()
    UpdateAggro()                                -- the threat event is not relied on for the focus
end)

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if arg1 == "HealObserver" then
            RestorePlace()
            LoadSettings()
        end
        return
    elseif event == "PLAYER_REGEN_DISABLED" then
        inCombat = true
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
    elseif event == "PLAYER_ENTERING_WORLD" then
        inCombat = InCombatLockdown() and true or false
        curve = curve or BuildCurve()
        local ok, name = pcall(C_Spell.GetSpellName, DRINK_SPELL)
        if ok and not IsSecret(name) and name then drinkNames[name] = true end
    elseif event == "PLAYER_FOCUS_CHANGED" then
        SetDrinking(false)
        SetAggro(false)
        hitUntil = 0
    elseif event == "UNIT_COMBAT" then           -- arg2 is what happened; the amount stays secret
        if not IsSecret(arg2) and arg2 == "WOUND" then
            hitUntil = GetTime() + HIT_SECONDS
            if window:IsShown() then UpdateAggro() end
        end
        return
    elseif event == "UNIT_POWER_FREQUENT" or event == "UNIT_MAXPOWER" then
        UpdateMana()
        return
    end
    Refresh()
end)

events:RegisterEvent("ADDON_LOADED")
events:RegisterUnitEvent("UNIT_NAME_UPDATE", "focus")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_FOCUS_CHANGED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterUnitEvent("UNIT_AURA", "focus")
events:RegisterUnitEvent("UNIT_THREAT_SITUATION_UPDATE", "focus")
events:RegisterUnitEvent("UNIT_COMBAT", "focus")
events:RegisterUnitEvent("UNIT_POWER_FREQUENT", "focus")
events:RegisterUnitEvent("UNIT_MAXPOWER", "focus")
