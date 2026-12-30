-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Wewoc (github.com/wewoc)
-- HealObserver: shows the mana of the focus target or of a chosen group member (WoW Forever and Retail).
-- Mana values are secret on this client: they are handed to the game's own widgets and never compared or calculated with.
-- The buffs of the focus can only be read outside combat, so drinking is only reported there.

local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local DRINK_SPELL = 430                          -- "Drink", for its name in the client language

local TEXT = (GetLocale() == "deDE")
    and { drinking = "TRINKT", options = "HealObserver Optionen", yellow = "Gelb unter", red = "Rot unter",
        percent = "Prozentwert anzeigen", aggroBlink = "Aggro: blinken", aggroSound = "Aggro: Ton",
        defaults = "Standardwerte", blink = "blinken", watching = "beobachtet %s.", watchEnd = "Auswahl beendet, es gilt wieder /focus.",
        notInGroup = "Das Ziel ist kein Mitglied deiner Gruppe.", openOptions = "Optionen öffnen",
        help = { "Zeigt das Mana deines Heilers: dein Fokusziel oder ein gewähltes Gruppenmitglied.",
            "|cffffd100Befehle|r",
            "/focus : das aktuelle Ziel beobachten",
            "/clearfocus : Fokus aufheben",
            "/ho watch : das Gruppenmitglied im Ziel beobachten, ohne den Fokus zu belegen",
            "/ho watch ohne Ziel : diese Auswahl beenden, es gilt wieder der Fokus",
            "/ho oder /healobserver : Optionen",
            "|cffffd100Fenster|r",
            "Ziehen verschiebt es, die Ecke unten rechts ändert die Größe.",
            "Das Schloss fixiert es, das Zahnrad öffnet die Optionen." } }
    or { drinking = "DRINKING", options = "HealObserver Options", yellow = "Yellow below", red = "Red below",
        percent = "Show percent", aggroBlink = "Aggro: blink", aggroSound = "Aggro: sound",
        defaults = "Defaults", blink = "blink", watching = "watching %s.", watchEnd = "selection ended, /focus applies again.",
        notInGroup = "The target is not a member of your group.", openOptions = "Open options",
        help = { "Shows your healer's mana: your focus target or a chosen group member.",
            "|cffffd100Commands|r",
            "/focus : watch the current target",
            "/clearfocus : clear the focus",
            "/ho watch : watch the targeted group member, leaving your focus free",
            "/ho watch without a target : end this selection, the focus applies again",
            "/ho or /healobserver : options",
            "|cffffd100Window|r",
            "Drag to move it, use the lower right corner to resize it.",
            "The lock button fixes it, the gear button opens the options." } }

local DEFAULTS = { yellowOn = true, redOn = true, redBlink = false, yellow = 50, red = 25, showPercent = true, aggroBlink = true, aggroSound = true }
local HIT_SECONDS = 5                            -- how long one hit on the focus keeps the warning up

local unit = "focus"                             -- whom the window shows: "focus" or "party1" to "party4"
local inCombat = false
local drinking = false
local drinkNames = { ["Drink"] = true, ["Trinken"] = true }
local curve
local blinkCurve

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
bar:SetStatusBarColor(0.2, 0.4, 1)               -- stays without a color curve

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

-- Blinking blue border inside the window below the red threshold. The game picks the visibility from the
-- secret mana value; the addon only blinks the frame and never learns whether anything is visible.
local low = CreateFrame("Frame", nil, window)
low:SetAllPoints()
low:Hide()
local lowEdges = {}

local function LowEdge(point, otherPoint, width, height)
    local line = low:CreateTexture(nil, "OVERLAY")
    line:SetColorTexture(1, 1, 1, 1)
    line:SetVertexColor(0, 0, 0, 0)
    line:SetPoint(point)
    line:SetPoint(otherPoint)
    if width then line:SetWidth(width) end
    if height then line:SetHeight(height) end
    lowEdges[#lowEdges + 1] = line
end
LowEdge("TOPLEFT", "TOPRIGHT", nil, 4)
LowEdge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 4)
LowEdge("TOPLEFT", "BOTTOMLEFT", 4, nil)
LowEdge("TOPRIGHT", "BOTTOMRIGHT", 4, nil)

local lowTime = 0
low:SetScript("OnUpdate", function(self, elapsed)
    lowTime = lowTime + elapsed
    self:SetAlpha((lowTime * 2) % 1 < 0.5 and 1 or 0.1)
end)

local function BuildBlinkCurve()                 -- transparent above the red threshold
    local db = HealObserverDB
    if not db.redBlink then return nil end
    local ok, result = pcall(function()
        local blue, clear = CreateColor(0.2, 0.7, 1, 1), CreateColor(0, 0, 0, 0)  -- blue: red is the aggro warning
        local c = C_CurveUtil.CreateColorCurve()
        c:SetType(Enum.LuaCurveType.Step)
        c:AddPoint(0, blue)
        c:AddPoint(db.red / 100, clear)
        return c
    end)
    return ok and result or nil
end

local function UpdateBlink()
    local ok = blinkCurve and not drinking and pcall(function()    -- the drink hint takes this place
        local color = UnitPowerPercent(unit, MANA, false, blinkCurve)
        for _, line in ipairs(lowEdges) do line:SetVertexColor(color:GetRGBA()) end
    end)
    if ok then low:Show() else low:Hide() end
end

local function BuildCurve()                      -- only the thresholds switched on change the color, mana blue otherwise
    local db = HealObserverDB
    if not (db.yellowOn or db.redOn) then return nil end
    local ok, result = pcall(function()
        local red, yellow, blue = CreateColor(1, 0.1, 0.1, 1), CreateColor(1, 0.85, 0, 1), CreateColor(0.2, 0.4, 1, 1)
        local c = C_CurveUtil.CreateColorCurve()
        c:SetType(Enum.LuaCurveType.Step)
        c:AddPoint(0, db.redOn and red or yellow)
        if db.redOn then c:AddPoint(db.red / 100, db.yellowOn and yellow or blue) end
        if db.yellowOn then c:AddPoint(db.yellow / 100, blue) end
        return c
    end)
    return ok and result or nil
end

local function UpdateMana()
    pcall(function()
        bar:SetMinMaxValues(0, UnitPowerMax(unit, MANA))
        bar:SetValue(UnitPower(unit, MANA))
    end)
    pcall(function()
        percent:SetFormattedText("%.0f%%", UnitPowerPercent(unit, MANA, false, CurveConstants and CurveConstants.ScaleTo100))
    end)
    if curve then
        pcall(function()
            local color = UnitPowerPercent(unit, MANA, false, curve)
            bar:GetStatusBarTexture():SetVertexColor(color:GetRGBA())
        end)
    end
    UpdateBlink()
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
    local ok, status = pcall(UnitThreatSituation, unit)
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
options:SetSize(260, 262)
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

local yellowSlider = Slider(-58, 10, 95, function(value)
    HealObserverDB.yellow = value
    if HealObserverDB.red >= value then HealObserverDB.red = value - 5 end
end)
local redSlider = Slider(-112, 5, 90, function(value)
    HealObserverDB.red = value
    if HealObserverDB.yellow <= value then HealObserverDB.yellow = value + 5 end
end)

local function ThresholdCheck(top, slider)       -- the slider's caption sits beside the box that switches it
    local box = CreateFrame("CheckButton", nil, options, "UICheckButtonTemplate")
    box:SetPoint("TOPLEFT", 16, top)
    slider.label:ClearAllPoints()
    slider.label:SetPoint("LEFT", box, "RIGHT", 4, 0)
    return box
end
local yellowCheck = ThresholdCheck(-28, yellowSlider)
local redCheck = ThresholdCheck(-82, redSlider)

local redBlinkCheck = CreateFrame("CheckButton", nil, options, "UICheckButtonTemplate")
redBlinkCheck:SetPoint("TOPLEFT", 164, -82)
local blinkText = redBlinkCheck:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
blinkText:SetPoint("LEFT", redBlinkCheck, "RIGHT", 4, 0)
blinkText:SetText(TEXT.blink)

local check = CreateFrame("CheckButton", nil, options, "UICheckButtonTemplate")
check:SetPoint("TOPLEFT", 16, -138)
local checkText = check:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
checkText:SetPoint("LEFT", check, "RIGHT", 4, 0)
checkText:SetText(TEXT.percent)

local aggroCheck = CreateFrame("CheckButton", nil, options, "UICheckButtonTemplate")
aggroCheck:SetPoint("TOPLEFT", 16, -166)
local aggroText = aggroCheck:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
aggroText:SetPoint("LEFT", aggroCheck, "RIGHT", 4, 0)
aggroText:SetText(TEXT.aggroBlink)

local soundCheck = CreateFrame("CheckButton", nil, options, "UICheckButtonTemplate")
soundCheck:SetPoint("TOPLEFT", 16, -194)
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
    yellowCheck:SetChecked(db.yellowOn)
    redCheck:SetChecked(db.redOn)
    redBlinkCheck:SetChecked(db.redBlink)
    for slider, on in pairs({ [yellowSlider] = db.yellowOn, [redSlider] = db.redOn or db.redBlink }) do
        if on then slider:Enable() else slider:Disable() end    -- a threshold without color and blinking is greyed out
        slider:SetAlpha(on and 1 or 0.4)
    end
    check:SetChecked(db.showPercent)
    aggroCheck:SetChecked(db.aggroBlink)
    soundCheck:SetChecked(db.aggroSound)
    refreshing = false
    UpdateAggro()
    yellowSlider.label:SetText(TEXT.yellow .. " " .. db.yellow .. " %")
    redSlider.label:SetText(TEXT.red .. " " .. db.red .. " %")
    if db.showPercent then percent:Show() else percent:Hide() end
    curve = BuildCurve()
    blinkCurve = BuildBlinkCurve()
    if not curve then bar:SetStatusBarColor(0.2, 0.4, 1) end    -- takes back the last warning color
    UpdateMana()
end

local function LoadSettings()                    -- anything missing or impossible becomes the default
    local db = HealObserverDB
    for _, key in ipairs({ "yellowOn", "redOn", "redBlink" }) do
        if type(db[key]) ~= "boolean" then db[key] = DEFAULTS[key] end
    end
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

yellowCheck:SetScript("OnClick", function(self)
    HealObserverDB.yellowOn = self:GetChecked() and true or false
    Apply()
end)
redCheck:SetScript("OnClick", function(self)
    HealObserverDB.redOn = self:GetChecked() and true or false
    Apply()
end)
redBlinkCheck:SetScript("OnClick", function(self)
    HealObserverDB.redBlink = self:GetChecked() and true or false
    Apply()
end)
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

---------------------------------------------------------------------------
-- Drinking
---------------------------------------------------------------------------

local function FocusIsDrinking()
    if inCombat then return false end
    for index = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, "HELPFUL")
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
    UpdateBlink()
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
    local exists = UnitExists(unit)
    if IsSecret(exists) or not exists then
        SetDrinking(false)
        SetAggro(false)
        window:Hide()
        return
    end
    window:Show()
    local name = UnitName(unit)                  -- may be secret: handed to the widget, never looked at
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

---------------------------------------------------------------------------
-- Whom to watch
---------------------------------------------------------------------------

-- "/ho watch" remembers a group member by name; without one, or while that player is not in the
-- group, the focus target is shown. An addon cannot set the focus itself.
local UNIT_EVENTS = { "UNIT_AURA", "UNIT_THREAT_SITUATION_UPDATE", "UNIT_COMBAT", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER" }

local function RegisterUnit()
    for _, event in ipairs(UNIT_EVENTS) do
        events:UnregisterEvent(event)
        events:RegisterUnitEvent(event, unit)
    end
end

local function FullName(token)                   -- nil if the game gives no readable name
    local ok, name, realm = pcall(UnitName, token)
    if not ok or IsSecret(name) or type(name) ~= "string" then return nil end
    if not IsSecret(realm) and type(realm) == "string" and realm ~= "" then name = name .. "-" .. realm end
    return name
end

local function FindInGroup(wanted)
    for index = 1, 4 do
        local token = "party" .. index
        local exists = UnitExists(token)
        if not IsSecret(exists) and exists then
            local name = FullName(token)
            if name == wanted then return token end
            if not name and token == unit then return token end     -- a hidden name does not end the watch
        end
    end
end

local function Retarget()
    local wanted = HealObserverDB.watch
    local found = wanted and FindInGroup(wanted) or "focus"
    if found == unit then return end
    if found == "focus" or unit == "focus" then SetDrinking(false) end    -- another player; a new group slot is not
    SetAggro(false)
    hitUntil = 0
    unit = found
    RegisterUnit()
end

local function Say(message)
    print("|cff33ccffHealObserver|r " .. message)
end

local function Watch()
    local exists = UnitExists("target")
    local name = nil
    if not IsSecret(exists) and exists then
        name = FullName("target")
        if not name or not FindInGroup(name) then return Say(TEXT.notInGroup) end
    end
    HealObserverDB.watch = name                  -- no target ends the selection
    SetDrinking(false)
    SetAggro(false)
    hitUntil = 0
    Retarget()
    Refresh()
    Say(name and TEXT.watching:format(name) or TEXT.watchEnd)
end

SLASH_HEALOBSERVER1 = "/ho"
SLASH_HEALOBSERVER2 = "/healobserver"
SlashCmdList.HEALOBSERVER = function(message)
    if string.lower(message or ""):match("^%s*watch%s*$") then Watch() else ToggleOptions() end
end

---------------------------------------------------------------------------
-- Help page in the game's addon settings
---------------------------------------------------------------------------

local function BuildHelp()                       -- only explains; the options stay in their own window
    if type(Settings) ~= "table" or not Settings.RegisterCanvasLayoutCategory then return end
    local panel = CreateFrame("Frame", nil, UIParent)
    panel:Hide()

    local head = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    head:SetPoint("TOPLEFT", 16, -16)
    head:SetText("HealObserver")

    local above = head
    for index, text in ipairs(TEXT.help) do
        local line = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        line:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, (index == 1 or text:find("|c", 1, true)) and -18 or -7)
        line:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
        line:SetJustifyH("LEFT")
        line:SetText(text)
        above = line
    end

    local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    open:SetSize(160, 24)
    open:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -22)
    open:SetText(TEXT.openOptions)
    open:SetScript("OnClick", function()
        options:Show()
        options:Raise()
    end)

    panel.OnCommit, panel.OnDefault, panel.OnRefresh = function() end, function() end, function() end
    Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(panel, "HealObserver"))
end

---------------------------------------------------------------------------
-- Event handling
---------------------------------------------------------------------------

events:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if arg1 == "HealObserver" then
            RestorePlace()
            LoadSettings()
            pcall(BuildHelp)                     -- without the page everything else still works
        end
        return
    elseif event == "PLAYER_REGEN_DISABLED" then
        inCombat = true
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
    elseif event == "PLAYER_ENTERING_WORLD" then
        inCombat = InCombatLockdown() and true or false
        curve = curve or BuildCurve()
        Retarget()
        local ok, name = pcall(C_Spell.GetSpellName, DRINK_SPELL)
        if ok and not IsSecret(name) and name then drinkNames[name] = true end
    elseif event == "GROUP_ROSTER_UPDATE" or event == "UNIT_NAME_UPDATE" then
        Retarget()
    elseif event == "PLAYER_FOCUS_CHANGED" then
        if unit ~= "focus" then return end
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
events:RegisterEvent("UNIT_NAME_UPDATE")        -- any unit: the watched player's name may arrive late
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_FOCUS_CHANGED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
RegisterUnit()
