local addon = select(2, ...)

-- ============================================================================
-- DragonUI - WoW 7.3.5 (Legion) Compatibility Layer
-- Provides safe wrappers for APIs changed or removed between 3.3.5a and 7.3.5
-- without mutating global Blizzard namespaces (avoids UI taint).
-- ============================================================================

local _, _, _, buildToc = GetBuildInfo()
addon.IsLegion = (buildToc or 0) >= 70000

local SOUNDKIT_FALLBACKS = {
    igMainMenuOptionCheckBoxOn  = 856,
    igMainMenuOptionCheckBoxOff = 857,
    igMainMenuOption            = 852,
    igMainMenuOpen              = 850,
    igCharacterInfoTab          = 841,
    igBackPackOpen              = 862,
    igBackPackClose             = 863,
    GuildVaultOpen              = 12188,
    GuildVaultClose             = 12189,
    RaidWarning                 = 8959,
}

local SOUNDKIT_KEYS = {
    igMainMenuOptionCheckBoxOn  = "IG_MAINMENU_OPTION_CHECKBOX_ON",
    igMainMenuOptionCheckBoxOff = "IG_MAINMENU_OPTION_CHECKBOX_OFF",
    igMainMenuOption            = "IG_MAINMENU_OPTION",
    igMainMenuOpen              = "IG_MAINMENU_OPEN",
    igCharacterInfoTab          = "IG_CHARACTER_INFO_TAB",
    igBackPackOpen              = "IG_BACKPACK_OPEN",
    igBackPackClose             = "IG_BACKPACK_CLOSE",
    GuildVaultOpen              = "GUILD_VAULT_OPEN",
    GuildVaultClose             = "GUILD_VAULT_CLOSE",
    RaidWarning                 = "RAID_WARNING",
}

local origPlaySound = _G.PlaySound

function addon.PlaySound(soundKey, channel)
    if not origPlaySound then return end
    if type(soundKey) == "number" then
        return pcall(origPlaySound, soundKey, channel)
    end
    local kitKey = SOUNDKIT_KEYS[soundKey]
    local kitId = (_G.SOUNDKIT and kitKey and _G.SOUNDKIT[kitKey]) or SOUNDKIT_FALLBACKS[soundKey]
    if kitId then
        return pcall(origPlaySound, kitId, channel)
    end
    if not addon.IsLegion then
        return pcall(origPlaySound, soundKey, channel)
    end
end

-- Scoped PlaySound wrapper: only active while DragonUIOptionsPanel is open so
-- Blizzard's GameMenuFrame (Logout/Quit) never gets tainted by a hooked global PlaySound.
local function WrappedPlaySound(soundKey, channel, ...)
    if type(soundKey) == "string" then
        local kitKey = SOUNDKIT_KEYS[soundKey]
        local kitId = (_G.SOUNDKIT and kitKey and _G.SOUNDKIT[kitKey]) or SOUNDKIT_FALLBACKS[soundKey]
        if kitId then
            return origPlaySound(kitId, channel, ...)
        end
        return
    end
    return origPlaySound(soundKey, channel, ...)
end

function addon.EnablePlaySoundCompat()
    if addon.IsLegion and origPlaySound then
        _G.PlaySound = WrappedPlaySound
    end
end

function addon.DisablePlaySoundCompat()
    if addon.IsLegion and origPlaySound then
        _G.PlaySound = origPlaySound
    end
end

function addon.GetNumPartyMembers()
    if _G.GetNumSubgroupMembers then
        return _G.GetNumSubgroupMembers() or 0
    end
    if _G.GetNumPartyMembers then
        return _G.GetNumPartyMembers() or 0
    end
    return 0
end

function addon.GetNumRaidMembers()
    if _G.IsInRaid then
        if _G.IsInRaid() then
            return (_G.GetNumGroupMembers and _G.GetNumGroupMembers()) or 0
        end
        return 0
    end
    if _G.GetNumRaidMembers then
        return _G.GetNumRaidMembers() or 0
    end
    return 0
end

function addon.UnitIsTapDenied(unit)
    if _G.UnitIsTapDenied then
        return _G.UnitIsTapDenied(unit) and true or false
    end
    if _G.UnitIsTapped and _G.UnitIsTappedByPlayer then
        return (_G.UnitIsTapped(unit) and not _G.UnitIsTappedByPlayer(unit)) and true or false
    end
    return false
end

function addon.GetComboPoints(unit, target)
    if addon.IsLegion and _G.UnitPower then
        return _G.UnitPower(unit or "player", 4) or 0
    end
    if _G.GetComboPoints then
        return _G.GetComboPoints(unit or "player", target or "target") or 0
    end
    return 0
end

function addon.GetCalendarDay()
    if _G.C_Calendar and _G.C_Calendar.GetDate then
        local d = _G.C_Calendar.GetDate()
        if d and d.monthDay then
            return d.monthDay
        end
    end
    if _G.CalendarGetDate then
        local _, _, day = _G.CalendarGetDate()
        if day then return day end
    end
    return tonumber(date("%d")) or 1
end

function addon.SafeRegisterEvent(frame, event)
    if frame and frame.RegisterEvent and event then
        return pcall(frame.RegisterEvent, frame, event)
    end
    return false
end


-- ============================================================================
-- DragonUI - Diagnostic Logger & Copyable Log Window (/duilog)
-- ============================================================================
addon._diagLog = addon._diagLog or {}

function addon.LogDiag(tag, msg)
    local t = addon._diagLog
    local ts = (GetTime and string.format("%.2f", GetTime())) or "0.00"
    t[#t + 1] = string.format("[%s][%s] %s", ts, tostring(tag), tostring(msg))
end

addon.LogDiag("BOOT", string.format("Build=%s IsLegion=%s", tostring(select(1, GetBuildInfo())), tostring(addon.IsLegion)))

-- Hook addon:Error when available so any module errors are also captured
local hookFrame = CreateFrame("Frame")
hookFrame:RegisterEvent("PLAYER_LOGIN")
hookFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
hookFrame:SetScript("OnEvent", function(self, event)
    addon.LogDiag("EVENT", event .. " IsLoggedIn=" .. tostring(IsLoggedIn and IsLoggedIn()))
    if event == "PLAYER_LOGIN" and addon.Error and not addon._diagErrorHooked then
        addon._diagErrorHooked = true
        local origErr = addon.Error
        addon.Error = function(selfArg, msg, ...)
            addon.LogDiag("ERROR", tostring(msg))
            return origErr(selfArg, msg, ...)
        end
    end
end)

local diagWindow
local function BuildDiagText()
    local lines = {}
    lines[#lines + 1] = "=== DragonUI 7.3.5 Diagnostic Log ==="
    lines[#lines + 1] = "Client: " .. tostring(select(1, GetBuildInfo())) .. " TOC=" .. tostring(select(4, GetBuildInfo()))
    lines[#lines + 1] = "InCombat=" .. tostring(InCombatLockdown and InCombatLockdown())
    if _G.LibStub then
        local ag, agMin = _G.LibStub("AceGUI-3.0", true)
        local adb, adbMin = _G.LibStub("AceDB-3.0", true)
        lines[#lines + 1] = string.format("Libs: AceGUI-3.0=%s AceDB-3.0=%s OptionsLoaded=%s",
            tostring(agMin), tostring(adbMin), tostring(_G.IsAddOnLoaded and _G.IsAddOnLoaded("DragonUI_Options")))
    end
    if addon.db and addon.db.GetCurrentProfile then
        lines[#lines + 1] = "CurrentProfile=" .. tostring(addon.db:GetCurrentProfile())
    end

    -- Profile module states
    if addon.db and addon.db.profile then
        local mods = addon.db.profile.modules or {}
        lines[#lines + 1] = "--- Modules Enabled ---"
        for _, k in ipairs({"micromenu", "buffs", "minimap", "questtracker", "mainbars", "buttons", "bagster", "noop", "vehicle"}) do
            local m = mods[k]
            local en = m and m.enabled
            lines[#lines + 1] = string.format("  %s: profile.modules=%s, IsModuleEnabled=%s", k, tostring(en), tostring(addon.IsModuleEnabled and addon:IsModuleEnabled(k)))
        end
        if addon.db.profile.buffs then
            lines[#lines + 1] = "  profile.buffs.enabled=" .. tostring(addon.db.profile.buffs.enabled)
        end
    else
        lines[#lines + 1] = "addon.db.profile is NIL"
    end

    -- Key frames check
    lines[#lines + 1] = "--- Key Frames ---"
    local checkFrames = {
        "pUiMicroMenu", "pUiBagsBar", "pUiArrowManager", "pUiMainBar",
        "CharacterMicroButton", "MainMenuBarBackpackButton",
        "BuffFrame", "TemporaryEnchantFrame", "ObjectiveTrackerFrame"
    }
    for _, fn in ipairs(checkFrames) do
        local f = _G[fn]
        if f then
            local p = f.GetParent and f:GetParent()
            local pname = p and (p.GetName and p:GetName() or "<anon>") or "nil"
            local w, h = 0, 0
            if f.GetSize then w, h = f:GetSize() end
            lines[#lines + 1] = string.format("  %s: shown=%s alpha=%.2f size=%.0fx%.0f parent=%s",
                fn, tostring(f.IsShown and f:IsShown()), tonumber(f.GetAlpha and f:GetAlpha() or 0) or 0, w or 0, h or 0, tostring(pname))
        else
            lines[#lines + 1] = "  " .. fn .. ": NIL"
        end
    end

    -- EditableFrames
    lines[#lines + 1] = "--- EditableFrames ---"
    if addon.EditableFrames then
        for name, data in pairs(addon.EditableFrames) do
            local fr = data and data.frame
            local w, h = 0, 0
            if fr and fr.GetSize then w, h = fr:GetSize() end
            lines[#lines + 1] = string.format("  %s: frame=%s size=%.0fx%.0f hasTarget=%s",
                tostring(name), tostring(fr and (fr:GetName() or "anon") or "nil"), w or 0, h or 0, tostring(data and data.hasTarget))
        end
    else
        lines[#lines + 1] = "  EditableFrames is NIL"
    end

        -- ActionBar & Mouse Overlap diagnostics
    lines[#lines + 1] = "--- ActionBar & Mouse Check ---"
    local abNames = {
        "ActionButton1", "ActionButton2", "pUiMainBar", "pUiMainBarArt",
        "MainMenuBar", "MainMenuBarArtFrame", "OverrideActionBar",
        "BonusActionBarFrame", "PossessBarFrame", "DragonUI_MainBar",
        "DragonUI_XPBar", "DragonUI_RepBar"
    }
    for _, fn in ipairs(abNames) do
        local f = _G[fn]
        if f then
            local p = f.GetParent and f:GetParent()
            local pname = p and (p.GetName and p:GetName() or "<anon>") or "nil"
            local strata = f.GetFrameStrata and f:GetFrameStrata() or "?"
            local lvl = f.GetFrameLevel and f:GetFrameLevel() or -1
            local mouse = f.IsMouseEnabled and f:IsMouseEnabled()
            local shown = f.IsShown and f:IsShown()
            local alpha = f.GetAlpha and f:GetAlpha() or 0
            lines[#lines + 1] = string.format("  %s: shown=%s mouse=%s strata=%s lvl=%d alpha=%.2f parent=%s",
                fn, tostring(shown), tostring(mouse), tostring(strata), lvl, alpha, tostring(pname))
        end
    end
    local ab1 = _G.ActionButton1
    if ab1 and ab1.GetCenter and _G.EnumerateFrames then
        local cx, cy = ab1:GetCenter()
        if cx and cy then
            lines[#lines + 1] = string.format("  ActionButton1 center=(%.1f, %.1f) page=%s action=%s",
                cx, cy, tostring(ab1:GetAttribute("actionpage")), tostring(ab1.action))
            local f = _G.EnumerateFrames()
            local hits = 0
            while f do
                if f.IsShown and f:IsShown() and f.IsMouseEnabled and f:IsMouseEnabled() and f.GetRect then
                    local l, b, w, h = f:GetRect()
                    if l and w and h and w > 0 and h > 0 and cx >= l and cx <= (l + w) and cy >= b and cy <= (b + h) then
                        local fname = (f.GetName and f:GetName()) or "<anon>"
                        local fstrata = f.GetFrameStrata and f:GetFrameStrata() or "?"
                        local flvl = f.GetFrameLevel and f:GetFrameLevel() or -1
                        lines[#lines + 1] = string.format("  OVERLAP: %s strata=%s lvl=%d size=%.0fx%.0f", fname, tostring(fstrata), flvl, w, h)
                        hits = hits + 1
                        if hits >= 20 then break end
                    end
                end
                f = _G.EnumerateFrames(f)
            end
        end
    end

    -- XP / Rep Bar diagnostics
    lines[#lines + 1] = "--- XP & Rep Check ---"
    local wName, wStand, wMin, wMax, wVal = GetWatchedFactionInfo()
    local xStyle = addon.db and addon.db.profile and addon.db.profile.xprepbar and addon.db.profile.xprepbar.style
    lines[#lines + 1] = string.format("  style=%s lvl=%s xp=%s/%s watchedFaction=%s (%s/%s)",
        tostring(xStyle), tostring(UnitLevel("player")), tostring(UnitXP("player")), tostring(UnitXPMax("player")),
        tostring(wName), tostring(wVal and wMin and (wVal - wMin) or "nil"), tostring(wMax and wMin and (wMax - wMin) or "nil"))
    lines[#lines + 1] = string.format("  dualOffset=%s defPos(main=%s,xp=%s,rep=%s,bl=%s,br=%s)",
        tostring(addon.GetDualBarVerticalOffset and addon.GetDualBarVerticalOffset()),
        tostring(addon.IsWidgetAtDefaultPosition and addon.IsWidgetAtDefaultPosition("mainbar")),
        tostring(addon.IsWidgetAtDefaultPosition and addon.IsWidgetAtDefaultPosition("xpbar")),
        tostring(addon.IsWidgetAtDefaultPosition and addon.IsWidgetAtDefaultPosition("repbar")),
        tostring(addon.IsWidgetAtDefaultPosition and addon.IsWidgetAtDefaultPosition("bottombarleft")),
        tostring(addon.IsWidgetAtDefaultPosition and addon.IsWidgetAtDefaultPosition("bottombarright")))
    for _, bn in ipairs({"DragonUI_DFXPBar", "DragonUI_DFRepBar", "DragonUI_XPBar", "DragonUI_RepBar", "ReputationWatchBar", "DragonUI_MainBar", "DragonUI_BottomBarLeft", "DragonUI_BottomBarRight"}) do
        local bf = _G[bn]
        if bf then
            local pt, _, rpt, px, py = bf:GetPoint(1)
            lines[#lines + 1] = string.format("  %s: shown=%s alpha=%.2f pt=%s(%s, %.1f, %.1f)",
                bn, tostring(bf:IsShown()), bf:GetAlpha() or 0, tostring(pt), tostring(rpt), px or 0, py or 0)
        end
    end

    -- Event log
    lines[#lines + 1] = "--- Trace Log ---"
    for i = 1, #addon._diagLog do
        lines[#lines + 1] = addon._diagLog[i]
    end
    return table.concat(lines, "\n")
end

local function ShowDiagWindow()
    if not diagWindow then
        local f = CreateFrame("Frame", "DragonUI_DiagLogFrame", UIParent)
        f:SetSize(640, 440)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 32,
            insets = { left = 8, right = 8, top = 8, bottom = 8 },
        })

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOP", 0, -14)
        title:SetText("DragonUI Diagnostic Log (Ctrl+C to copy)")

        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -4, -4)

        local sf = CreateFrame("ScrollFrame", "DragonUI_DiagScrollFrame", f, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 16, -42)
        sf:SetPoint("BOTTOMRIGHT", -36, 44)

        local eb = CreateFrame("EditBox", "DragonUI_DiagEditBox", sf)
        eb:SetMultiLine(true)
        eb:SetFontObject(ChatFontNormal)
        eb:SetWidth(570)
        eb:SetAutoFocus(true)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        sf:SetScrollChild(eb)
        f.editBox = eb

        local selBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        selBtn:SetSize(130, 24)
        selBtn:SetPoint("BOTTOMLEFT", 16, 12)
        selBtn:SetText("Select All")
        selBtn:SetScript("OnClick", function()
            eb:SetFocus()
            eb:HighlightText()
        end)

        diagWindow = f
    end

    local text = BuildDiagText()
    diagWindow.editBox:SetText(text)
    diagWindow:Show()
    diagWindow.editBox:SetFocus()
    diagWindow.editBox:HighlightText()
end

SLASH_DUILOG1 = "/duilog"
SlashCmdList["DUILOG"] = function()
    ShowDiagWindow()
end


-- Capture ALL Lua errors (including AceGUI / DragonUI_Options / Blizzard UI) into /duilog
if _G.geterrorhandler and _G.seterrorhandler and not addon._diagGlobalErrHooked then
    addon._diagGlobalErrHooked = true
    local prevHandler = _G.geterrorhandler()
    _G.seterrorhandler(function(msg)
        if addon.LogDiag then
            addon.LogDiag("LUA_ERR", tostring(msg))
        end
        if prevHandler then
            return prevHandler(msg)
        end
    end)
end
