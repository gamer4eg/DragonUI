local addon = select(2, ...)
local L = addon.L

-- ============================================================================
-- BONUS WIDGETS MODULE
-- ============================================================================
-- Editor Mode positions for Blizzard widgets that keep their own frame:
--   garrisonAbility -> DraenorZoneAbilityFrame ("Garrison Ability" button)
--   talkingHead     -> TalkingHeadFrame (Blizzard_TalkingHeadUI dialog)
-- Both frames are created by LoadOnDemand Blizzard addons, so every apply
-- re-checks for the real frame and re-hooks once it exists.
-- The Blizzard default position is kept until the user drags the overlay:
-- only then do the saved coordinates take over the real widget.
-- ============================================================================

local BonusWidgets = {
    initialized = false,
    applied = false,
    applying = false,
    anchors = {},
    hooked = {},
}
addon.BonusWidgetsModule = BonusWidgets

local WIDGETS = {
    {
        key = "garrisonAbility",
        overlayName = "GarrisonAbilityOverlay",
        label = "Garrison Ability",
        width = 64,
        height = 64,
        getFrame = function()
            return _G.DraenorZoneAbilityFrame or _G.GarrisonZoneAbilityFrame
        end,
    },
    {
        key = "talkingHead",
        overlayName = "TalkingHeadOverlay",
        label = "Talking Head",
        width = 570,
        height = 155,
        getFrame = function()
            return _G.TalkingHeadFrame
        end,
    },
}

local function GetWidgetConfig(key)
    return addon.db and addon.db.profile and addon.db.profile.widgets
        and addon.db.profile.widgets[key]
end

-- Blizzard's managers (AlertFrame for the talking head, UIParent's position
-- manager for the zone ability) re-anchor these widgets on every update.
-- Detach them so the saved coordinates stay the last word.
local function DetachFromPositionManagers(frame)
    if frame.ignoreFramePositionManager == nil then
        frame.ignoreFramePositionManager = true
    end

    local alertFrame = _G.AlertFrame
    if frame == _G.TalkingHeadFrame and alertFrame and alertFrame.alertFrameSubSystems then
        for index = #alertFrame.alertFrameSubSystems, 1, -1 do
            local subsystem = alertFrame.alertFrameSubSystems[index]
            if subsystem and subsystem.anchorFrame == frame then
                table.remove(alertFrame.alertFrameSubSystems, index)
            end
        end
    end
end

local function ApplyPosition(def)
    if not BonusWidgets.applied or InCombatLockdown() then return end

    local cfg = GetWidgetConfig(def.key)
    if not cfg or not cfg.custom or not cfg.anchor then return end

    local frame = def.getFrame()
    if not frame then return end

    DetachFromPositionManagers(frame)

    BonusWidgets.applying = true
    frame:ClearAllPoints()
    frame:SetPoint(cfg.anchor, UIParent, cfg.anchor, cfg.posX or 0, cfg.posY or 0)
    BonusWidgets.applying = false
end

local function HookFrame(def)
    local frame = def.getFrame()
    if not frame or BonusWidgets.hooked[def.key] then return end
    BonusWidgets.hooked[def.key] = true

    -- Blizzard re-anchors the widget after us (AlertFrame_Update,
    -- UIParent_ManageFramePositions) — restore as soon as that happens.
    hooksecurefunc(frame, "SetPoint", function()
        if BonusWidgets.applying then return end
        ApplyPosition(def)
    end)

    frame:HookScript("OnShow", function()
        ApplyPosition(def)
    end)
end

local function ApplyAll()
    if not BonusWidgets.applied then return end
    for _, def in ipairs(WIDGETS) do
        HookFrame(def)
        ApplyPosition(def)
    end
end

local function ScheduleApply()
    if not BonusWidgets.applied then return end

    ApplyAll()
    if addon.core and addon.core.ScheduleTimer then
        addon.core:ScheduleTimer(ApplyAll, 0.1)
        addon.core:ScheduleTimer(ApplyAll, 0.5)
    end
end

local function ShowOverlay(def)
    local overlay = BonusWidgets.anchors[def.key]
    if not overlay then return end

    local cfg = GetWidgetConfig(def.key)
    local anchor = (cfg and cfg.anchor) or "BOTTOM"
    local posX = (cfg and cfg.posX) or 0
    local posY = (cfg and cfg.posY) or 0

    overlay:SetSize(def.width, def.height)
    overlay:ClearAllPoints()
    overlay:SetPoint(anchor, UIParent, anchor, posX, posY)
    overlay:Show()

    -- Remember where we put it: only a real drag may take over the widget
    overlay._startPosition = { anchor, posX, posY }

    if addon.SetNinesliceState then addon.SetNinesliceState(overlay, false) end
    if addon.ShowNineslice then addon.ShowNineslice(overlay) end
    if overlay.editorText then overlay.editorText:Show() end
end

local function HideOverlay(def)
    local overlay = BonusWidgets.anchors[def.key]
    if not overlay then return end

    overlay:Hide()
    if addon.HideNineslice then addon.HideNineslice(overlay) end
    if overlay.editorText then overlay.editorText:Hide() end

    local cfg = GetWidgetConfig(def.key)
    local start = overlay._startPosition
    local point, _, relPoint, x, y = overlay:GetPoint(1)

    if cfg and start and point and (
        point ~= start[1] or relPoint ~= start[1]
        or math.abs((x or 0) - start[2]) > 0.5
        or math.abs((y or 0) - start[3]) > 0.5
    ) then
        cfg.custom = true
        cfg.anchor = point
    end

    ApplyPosition(def)
end

local function CreateOverlay(def)
    if BonusWidgets.anchors[def.key] then return BonusWidgets.anchors[def.key] end
    if not addon.CreateUIFrame then return end

    local overlay = addon.CreateUIFrame(def.width, def.height, def.overlayName)
    overlay:Hide()

    -- Readable label instead of the raw frame name (no locale keys for these)
    if overlay.editorText then
        local ok, text = pcall(function() return L and L[def.label] end)
        overlay.editorText:SetText((ok and text) or def.label)
    end

    BonusWidgets.anchors[def.key] = overlay
    return overlay
end

local function RegisterWidget(def)
    local overlay = CreateOverlay(def)
    if not overlay or overlay.DragonUIBonusRegistered then return end
    overlay.DragonUIBonusRegistered = true

    addon:RegisterEditableFrame({
        name = def.key,
        frame = overlay,
        configPath = { "widgets", def.key },
        -- The Blizzard widget may be missing (addon not loaded, not in a
        -- garrison) — the outline still has to be there to place it.
        editorVisible = function() return true end,

        showTest = function() ShowOverlay(def) end,
        hideTest = function() HideOverlay(def) end,

        module = BonusWidgets,
    })
end

local function InstallTalkingHeadHook()
    if BonusWidgets.playCurrentHooked then return end
    if not _G.TalkingHeadFrame_PlayCurrent then return end
    BonusWidgets.playCurrentHooked = true
    hooksecurefunc("TalkingHeadFrame_PlayCurrent", ScheduleApply)
end

local function Init()
    if BonusWidgets.initialized then return end
    BonusWidgets.initialized = true

    for _, def in ipairs(WIDGETS) do
        RegisterWidget(def)
    end

    BonusWidgets.applied = true

    if addon.db and addon.db.RegisterCallback then
        addon.db.RegisterCallback(BonusWidgets, "OnProfileChanged", ScheduleApply)
        addon.db.RegisterCallback(BonusWidgets, "OnProfileCopied", ScheduleApply)
        addon.db.RegisterCallback(BonusWidgets, "OnProfileReset", ScheduleApply)
    end

    InstallTalkingHeadHook()
    ScheduleApply()
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("TALKINGHEAD_REQUESTED")
eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_LOGIN" then
        Init()
        return
    end

    if not BonusWidgets.applied then return end

    if event == "ADDON_LOADED" then
        if arg1 ~= "Blizzard_TalkingHeadUI"
            and arg1 ~= "Blizzard_GarrisonUI"
            and arg1 ~= "Blizzard_GarrisonBase"
            and arg1 ~= "Blizzard_OrderHallUI" then
            return
        end
    end

    InstallTalkingHeadHook()
    ScheduleApply()
end)
BonusWidgets.eventFrame = eventFrame
