--[[
  DragonUI - Target Frame Module (target.lua)

  Target-specific configuration and hooks passed to the
  UF.TargetStyle closure factory defined in target_style.lua.
]]

local addon = select(2, ...)
local UF = addon.UF

-- ============================================================================
-- BLIZZARD FRAME CACHE
-- ============================================================================

local TargetFrame                      = _G.TargetFrame
local TargetFrameHealthBar             = _G.TargetFrameHealthBar
local TargetFrameManaBar               = _G.TargetFrameManaBar
local TargetFramePortrait              = _G.TargetFramePortrait
local TargetFrameTextureFrameName      = _G.TargetFrameTextureFrameName
local TargetFrameTextureFrameLevelText = _G.TargetFrameTextureFrameLevelText
local TargetFrameNameBackground        = _G.TargetFrameNameBackground

local FocusFrame = _G.FocusFrame

-- Detached ToT/FoT aura layout hook (safe: post-hook only, no ToT/FoT Hide/Show)
local MAX_TARGET_BUFFS = _G.MAX_TARGET_BUFFS or 32
local MAX_TARGET_DEBUFFS = _G.MAX_TARGET_DEBUFFS or 16
local AURA_OFFSET_Y = _G.AURA_OFFSET_Y or 3
local AURA_START_X = _G.AURA_START_X or 5
local AURA_START_Y = _G.AURA_START_Y or 32
local SMALL_AURA_SIZE = _G.SMALL_AURA_SIZE or 17
local LARGE_AURA_SIZE = _G.LARGE_AURA_SIZE or 21
local DEFAULT_AURA_ROW_WIDTH = 122

local function IsToTDetached()
    local cfg = addon.db and addon.db.profile and addon.db.profile.unitframe and addon.db.profile.unitframe.tot
    return cfg and cfg.override == true
end

local function IsToFDetached()
    local cfg = addon.db and addon.db.profile and addon.db.profile.unitframe and addon.db.profile.unitframe.fot
    return cfg and cfg.override == true
end

local function ShouldUseDetachedAuraLayout(frame)
    if frame == TargetFrame then
        return IsToTDetached()
    end
    if frame == FocusFrame then
        return IsToFDetached()
    end
    return false
end

local PLAYER_CAST_UNITS = { player = true, pet = true, vehicle = true }

-- Returns buffSize, debuffSize when custom sizing is active; nil when Blizzard defaults apply.
local function GetCustomAuraSizes()
    local cfg = addon.db and addon.db.profile and addon.db.profile.modules
        and addon.db.profile.modules.auracooldowns
    if not cfg or cfg.enabled ~= true or cfg.icons_enabled ~= true then
        return nil
    end

    local function Resolve(block)
        local sub = cfg[block] or {}
        local size = tonumber(sub.icon_size) or 0
        local scale = tonumber(sub.icon_scale) or 1
        if size <= 0 then
            size = SMALL_AURA_SIZE
        end
        size = math.floor(size * scale + 0.5)
        if size < 8 then
            size = 8
        end
        return size
    end

    local buffSize = Resolve("buffs")
    local debuffSize = Resolve("debuffs")
    if buffSize == SMALL_AURA_SIZE and debuffSize == SMALL_AURA_SIZE then
        return nil
    end

    return buffSize, debuffSize
end

addon.GetCustomAuraSizes = GetCustomAuraSizes

-- ============================================================================
-- AURA FILTERING & RE-ANCHORING LOGIC
-- ============================================================================

local function FilterTargetAuras(frame)
    if not frame or not frame.unit or not UnitExists(frame.unit) then
        return
    end
    if frame:GetName() ~= "TargetFrame" then
        return
    end

    local unit = frame.unit
    local selfName = frame:GetName()
    local cfgModules = addon.db and addon.db.profile and addon.db.profile.modules and addon.db.profile.modules.auracooldowns
    local ignoreKeepers = cfgModules and cfgModules.target and cfgModules.target.ignore_keepers_aura == true

    local targetCfg = addon.db and addon.db.profile and addon.db.profile.unitframe and addon.db.profile.unitframe.target
    local onlyMine = targetCfg and targetCfg.onlyMine == true

    -- Проверяем, является ли цель враждебной.
    -- Если да — фильтрацию баффов "onlyMine" не применяем, чтобы видеть баффы боссов/врагов.
    local isEnemy = UnitCanAttack("player", unit) or UnitIsEnemy("player", unit)
    local filterBuffs = onlyMine and not isEnemy

    -- 1. Фильтрация баффов и дебаффов
    local hasHiddenBuffs = false
    for i = 1, MAX_TARGET_BUFFS do
        local buff = _G[selfName .. "Buff" .. i]
        if not buff then break end
        if buff:IsShown() then
            local name, _, _, _, _, _, _, caster = UnitBuff(unit, i)
            local isKeeper = ignoreKeepers and name and strsub(name, 1, 8) == "Keeper's"
            local isNotMine = filterBuffs and (not caster or not PLAYER_CAST_UNITS[caster])

            if isKeeper or isNotMine then
                buff:Hide()
                hasHiddenBuffs = true
            end
        end
    end

    for i = 1, MAX_TARGET_DEBUFFS do
        local debuff = _G[selfName .. "Debuff" .. i]
        if not debuff then break end
        if debuff:IsShown() then
            local _, _, _, _, _, _, _, caster = UnitDebuff(unit, i)
            -- Дебаффы фильтруются всегда, если опция включена
            if onlyMine and (not caster or not PLAYER_CAST_UNITS[caster]) then
                debuff:Hide()
            end
        end
    end

    -- 2. Перепривязка позиций (чтобы не оставалось зазоров между иконками)
    if not hasHiddenBuffs then
        return
    end

    local detached = ShouldUseDetachedAuraLayout(frame)
    local buffSize, debuffSize = GetCustomAuraSizes()
    if detached or buffSize then
        return
    end

    local lastVisible = nil
    for i = 1, MAX_TARGET_BUFFS do
        local buff = _G[selfName .. "Buff" .. i]
        if not buff then break end
        if buff:IsShown() then
            local prevSlot = _G[selfName .. "Buff" .. (i - 1)]
            if prevSlot and not prevSlot:IsShown() then
                local point, relTo, relPoint = buff:GetPoint(1)
                local sameRow = point == "TOPLEFT" and relTo == prevSlot and relPoint == "TOPRIGHT"
                    and (not lastVisible or math.abs(buff:GetTop() - lastVisible:GetTop()) < 2)
                if sameRow then
                    buff:ClearAllPoints()
                    if lastVisible then
                        buff:SetPoint("TOPLEFT", lastVisible, "TOPRIGHT", 0, 0)
                    else
                        buff:SetPoint("TOPLEFT", frame.buffs, "TOPLEFT", 0, 0)
                    end
                end
            end
            lastVisible = buff
        end
    end
end

local function GetAuraCountsAndSizes(frame)
    local selfName = frame and frame.GetName and frame:GetName()
    local unit = frame and frame.unit
    if not selfName or not unit then
        return 0, 0, {}, {}
    end

    local numBuffs = 0
    local numDebuffs = 0
    local largeBuffList = {}
    local largeDebuffList = {}

    for i = 1, MAX_TARGET_BUFFS do
        local buff = _G[selfName .. "Buff" .. i]
        if not buff then
            break
        end
        if buff:IsShown() then
            numBuffs = i
            local caster = select(8, UnitBuff(unit, i))
            largeBuffList[i] = caster and PLAYER_CAST_UNITS[caster] or false
        end
    end

    for i = 1, MAX_TARGET_DEBUFFS do
        local debuff = _G[selfName .. "Debuff" .. i]
        if not debuff or not debuff:IsShown() then
            break
        end
        numDebuffs = i
        local caster = select(8, UnitDebuff(unit, i))
        largeDebuffList[i] = caster and PLAYER_CAST_UNITS[caster] or false
    end

    return numBuffs, numDebuffs, largeBuffList, largeDebuffList
end

local function UpdateAuraPositionsDetached(self, auraName, numAuras, numOppositeAuras, largeAuraList, updateFunc,
                                           maxRowWidth, offsetX, mirrorAurasVertically, smallSize, largeSize, extraGap)
    local size
    extraGap = extraGap or 0
    local offsetY = AURA_OFFSET_Y + extraGap
    local rowWidth = 0
    local firstAuraOnRow = 0
    local lastVisibleIndex = 0

    for i = 1, numAuras do
        local aura = _G[auraName .. i]
        if not aura or not aura:IsShown() then
            -- Skip hidden auras
        else
            if largeAuraList[i] then
                size = largeSize
                offsetY = AURA_OFFSET_Y + AURA_OFFSET_Y + extraGap
            else
                size = smallSize
            end

            if firstAuraOnRow == 0 then
                rowWidth = size
                self.auraRows = self.auraRows + 1
                firstAuraOnRow = i
            else
                rowWidth = rowWidth + size + offsetX
            end

            if rowWidth > maxRowWidth then
                updateFunc(self, auraName, i, numOppositeAuras, firstAuraOnRow, size, offsetX, offsetY, mirrorAurasVertically, true)
                rowWidth = size
                self.auraRows = self.auraRows + 1
                firstAuraOnRow = i
                offsetY = AURA_OFFSET_Y + extraGap
            else
                updateFunc(self, auraName, i, numOppositeAuras, lastVisibleIndex, size, offsetX, offsetY, mirrorAurasVertically, false)
            end
            lastVisibleIndex = i
        end
    end
end

local function UpdateBuffAnchorDetached(self, buffName, index, numDebuffs, anchorIndex, size, offsetX, offsetY,
                                        mirrorVertically, isNewRow)
    local targetCfg = addon.db and addon.db.profile and addon.db.profile.unitframe and addon.db.profile.unitframe.target
    local aurasOnTop = (self == TargetFrame and targetCfg and targetCfg.aurasOnTop == true)

    local point, relativePoint
    local startY, auraOffsetY

    if aurasOnTop then
        point = "BOTTOM"
        relativePoint = "TOP"
        startY = 2
        offsetY = math.abs(offsetY)
        auraOffsetY = AURA_OFFSET_Y
    elseif mirrorVertically then
        point = "BOTTOM"
        relativePoint = "TOP"
        startY = -15
        offsetY = -offsetY
        auraOffsetY = -AURA_OFFSET_Y
    else
        point = "TOP"
        relativePoint = "BOTTOM"
        startY = AURA_START_Y
        auraOffsetY = AURA_OFFSET_Y
    end

    local buff = _G[buffName .. index]
    if not buff then
        return
    end

    buff:ClearAllPoints()

    if index == 1 then
        if aurasOnTop then
            buff:SetPoint("BOTTOMLEFT", self, "TOPLEFT", AURA_START_X, startY)
        elseif UnitIsFriend("player", self.unit) or numDebuffs == 0 then
            buff:SetPoint(point .. "LEFT", self, relativePoint .. "LEFT", AURA_START_X, startY)
        else
            buff:SetPoint(point .. "LEFT", self.debuffs, relativePoint .. "LEFT", 0, -offsetY)
        end
        self.buffs:SetPoint(point .. "LEFT", buff, point .. "LEFT", 0, 0)
        self.buffs:SetPoint(relativePoint .. "LEFT", buff, relativePoint .. "LEFT", 0, -auraOffsetY)
        self.spellbarAnchor = buff
    elseif isNewRow then
        if aurasOnTop then
            buff:SetPoint("BOTTOMLEFT", _G[buffName .. anchorIndex], "TOPLEFT", 0, offsetY)
        else
            buff:SetPoint(point .. "LEFT", _G[buffName .. anchorIndex], relativePoint .. "LEFT", 0, -offsetY)
        end
        self.buffs:SetPoint(relativePoint .. "LEFT", buff, relativePoint .. "LEFT", 0, -auraOffsetY)
        self.spellbarAnchor = buff
    else
        buff:SetPoint(point .. "LEFT", _G[buffName .. anchorIndex], point .. "RIGHT", offsetX, 0)
    end

    buff:SetWidth(size)
    buff:SetHeight(size)
end

local function UpdateDebuffAnchorDetached(self, debuffName, index, numBuffs, anchorIndex, size, offsetX, offsetY,
                                          mirrorVertically, isNewRow)
    local targetCfg = addon.db and addon.db.profile and addon.db.profile.unitframe and addon.db.profile.unitframe.target
    local aurasOnTop = (self == TargetFrame and targetCfg and targetCfg.aurasOnTop == true)

    local debuff = _G[debuffName .. index]
    local isFriend = UnitIsFriend("player", self.unit)
    local point, relativePoint
    local startY, auraOffsetY

    if aurasOnTop then
        point = "BOTTOM"
        relativePoint = "TOP"
        startY = 2
        offsetY = math.abs(offsetY)
        auraOffsetY = AURA_OFFSET_Y
    elseif mirrorVertically then
        point = "BOTTOM"
        relativePoint = "TOP"
        startY = -15
        offsetY = -offsetY
        auraOffsetY = -AURA_OFFSET_Y
    else
        point = "TOP"
        relativePoint = "BOTTOM"
        startY = AURA_START_Y
        auraOffsetY = AURA_OFFSET_Y
    end

    if not debuff then
        return
    end

    debuff:ClearAllPoints()

    if index == 1 then
        if aurasOnTop then
            if numBuffs > 0 then
                debuff:SetPoint("BOTTOMLEFT", self.buffs, "TOPLEFT", 0, offsetY)
            else
                debuff:SetPoint("BOTTOMLEFT", self, "TOPLEFT", AURA_START_X, startY)
            end
        elseif isFriend and numBuffs > 0 then
            debuff:SetPoint(point .. "LEFT", self.buffs, relativePoint .. "LEFT", 0, -offsetY)
        else
            debuff:SetPoint(point .. "LEFT", self, relativePoint .. "LEFT", AURA_START_X, startY)
        end
        self.debuffs:SetPoint(point .. "LEFT", debuff, point .. "LEFT", 0, 0)
        self.debuffs:SetPoint(relativePoint .. "LEFT", debuff, relativePoint .. "LEFT", 0, -auraOffsetY)
        if isFriend or (not isFriend and numBuffs == 0) then
            self.spellbarAnchor = debuff
        end
    elseif isNewRow then
        if aurasOnTop then
            debuff:SetPoint("BOTTOMLEFT", _G[debuffName .. anchorIndex], "TOPLEFT", 0, offsetY)
        else
            debuff:SetPoint(point .. "LEFT", _G[debuffName .. anchorIndex], relativePoint .. "LEFT", 0, -offsetY)
        end
        self.debuffs:SetPoint(relativePoint .. "LEFT", debuff, relativePoint .. "LEFT", 0, -auraOffsetY)
        if isFriend or (not isFriend and numBuffs == 0) then
            self.spellbarAnchor = debuff
        end
    else
        debuff:SetPoint(point .. "LEFT", _G[debuffName .. anchorIndex], point .. "RIGHT", offsetX, 0)
    end

    debuff:SetWidth(size)
    debuff:SetHeight(size)
    local border = _G[debuffName .. index .. "Border"]
    if border then
        border:SetWidth(size + 2)
        border:SetHeight(size + 2)
    end
end

local function ApplyDragonAuraLayout(frame)
    if not frame or not frame.unit or not UnitExists(frame.unit) then
        return
    end

    local frameName = frame:GetName()
    if frameName ~= "TargetFrame" and frameName ~= "FocusFrame" then
        return
    end

    local targetCfg = addon.db and addon.db.profile and addon.db.profile.unitframe and addon.db.profile.unitframe.target
    local aurasOnTop = (frame == TargetFrame and targetCfg and targetCfg.aurasOnTop == true)

    local detached = ShouldUseDetachedAuraLayout(frame)
    local buffSize, debuffSize = GetCustomAuraSizes()

    if not detached and not buffSize and not aurasOnTop then
        return
    end

    buffSize = buffSize or SMALL_AURA_SIZE
    debuffSize = debuffSize or SMALL_AURA_SIZE
    local largeDelta = LARGE_AURA_SIZE - SMALL_AURA_SIZE

    local numBuffs, numDebuffs, largeBuffList, largeDebuffList = GetAuraCountsAndSizes(frame)
    if numBuffs == 0 and numDebuffs == 0 then
        return
    end

    frame.auraRows = 0
    local mirrorAurasVertically = frame.buffsOnTop and true or false
    frame.spellbarAnchor = nil

    local haveToT = not detached and frame.totFrame and frame.totFrame:IsShown()
    local totRowWidth = frame.TOT_AURA_ROW_WIDTH or 101
    local buffGap = addon.GetAuraChromeGap and addon.GetAuraChromeGap(buffSize + largeDelta) or 0
    local debuffGap = addon.GetAuraChromeGap and addon.GetAuraChromeGap(debuffSize + largeDelta) or 0
    local debuffOffsetX = (detached and 3 or 4) + debuffGap

    local maxRowWidth = (haveToT and not aurasOnTop and totRowWidth) or DEFAULT_AURA_ROW_WIDTH
    UpdateAuraPositionsDetached(frame, frameName .. "Buff", numBuffs, numDebuffs, largeBuffList,
        UpdateBuffAnchorDetached, maxRowWidth, 3 + buffGap, mirrorAurasVertically, buffSize, buffSize + largeDelta,
        buffGap)
    maxRowWidth = (haveToT and not aurasOnTop and frame.auraRows < (_G.NUM_TOT_AURA_ROWS or 2) and totRowWidth) or DEFAULT_AURA_ROW_WIDTH
    UpdateAuraPositionsDetached(frame, frameName .. "Debuff", numDebuffs, numBuffs, largeDebuffList,
        UpdateDebuffAnchorDetached, maxRowWidth, debuffOffsetX, mirrorAurasVertically, debuffSize, debuffSize + largeDelta,
        debuffGap)

    if frame.spellbar and _G.Target_Spellbar_AdjustPosition then
        _G.Target_Spellbar_AdjustPosition(frame.spellbar)
    end
end

function addon.RefreshTargetFocusAuraLayout()
    if type(_G.TargetFrame_UpdateAuras) ~= "function" then
        return
    end
    if TargetFrame and UnitExists("target") then
        _G.TargetFrame_UpdateAuras(TargetFrame)
    end
    if FocusFrame and UnitExists("focus") then
        _G.TargetFrame_UpdateAuras(FocusFrame)
    end
end

local function InstallDetachedAuraLayoutHook()
    if _G.DragonUI_DetachedAuraLayoutHooked then
        return
    end
    if type(_G.TargetFrame_UpdateAuras) ~= "function" then
        return
    end

    hooksecurefunc("TargetFrame_UpdateAuras", FilterTargetAuras)
    hooksecurefunc("TargetFrame_UpdateAuras", ApplyDragonAuraLayout)

    _G.DragonUI_DetachedAuraLayoutHooked = true
end

-- ============================================================================
-- CREATE VIA FACTORY
-- ============================================================================

local api = UF.TargetStyle.Create({
    configKey        = "target",
    unitToken        = "target",
    widgetKey        = "target",
    combatQueueKey   = "target_position",

    blizzFrame       = TargetFrame,
    healthBar        = TargetFrameHealthBar,
    manaBar          = TargetFrameManaBar,
    portrait         = TargetFramePortrait,
    nameText         = TargetFrameTextureFrameName,
    levelText        = TargetFrameTextureFrameLevelText,
    nameBackground   = TargetFrameNameBackground,

    namePrefix       = "Target",
    defaultPos       = { anchor = "TOPLEFT", posX = 250, posY = -4 },
    overlaySize      = { 200, 75 },

    unitChangedEvent = "PLAYER_TARGET_CHANGED",
    extraEvents      = {
        "UNIT_MODEL_CHANGED",
        "UNIT_LEVEL",
        "UNIT_NAME_UPDATE",
        "UNIT_PORTRAIT_UPDATE",
    },

    forceLayoutOnUnitChange = true,
    hasTapDenied            = true,

    hideListFn = function()
        return {
            _G.TargetFrameTextureFrameTexture,
            _G.TargetFrameBackground,
            _G.TargetFrameFlash,
            _G.TargetFrameNumericalThreat,
            TargetFrame.threatNumericIndicator,
            TargetFrame.threatIndicator,
            _G.TargetFrameToTBackground,
            _G.TargetFrameToTTextureFrameTexture,
        }
    end,

    onFamousNpc = function(name, cache)
        local now = GetTime()
        if cache.lastFamousTarget ~= name
           or (now - cache.lastFamousMessage) > 5 then
            cache.lastFamousMessage = now
            cache.lastFamousTarget  = name
        end
    end,

    afterInit = function(ctx)
        if not ctx.Module.threatHooked then
            -- Blizzard keeps re-anchoring and resizing its own flash texture
            -- (SetAllPoints on show, size resets), so the glow jumped and grew.
            -- We draw our own copy on a frame above the border art, keep the
            -- Blizzard texture invisible, and decide visibility from threat.
            --
            -- The art (512x256, 2x) is one piece: a straight part that wraps
            -- the name plate and the bars, and a disc that wraps the portrait.
            -- It is drawn white, so it needs a red vertex color, like the
            -- retail flash which is tinted red by Blizzard.
            -- The plate under the band is red as well, so the band stays a bit
            -- softer than the portrait ring to keep its texture visible.
            local BAND_ALPHA = 0.55
            local DISC_ALPHA = 0.7
            local BAND_COORDS = { 0, 248/512, 0, 113/256 }      -- name plate + bars
            local DISC_COORDS = { 239/512, 375/512, 0, 125/256 } -- portrait disc
            local DISC_SIZE = 64

            local function EnsureThreatGlow()
                if TargetFrame.DragonUI_ThreatGlow then
                    return TargetFrame.DragonUI_ThreatGlow, TargetFrame.DragonUI_ThreatCircle
                end

                local holder = CreateFrame("Frame", "DragonUI_TargetThreatGlowFrame", TargetFrame)
                holder:SetAllPoints(TargetFrame)
                -- Above the DragonUI border art (fram level +1), below icons.
                holder:SetFrameLevel((TargetFrame:GetFrameLevel() or 1) + 2)

                local mirror = holder:CreateTexture("DragonUI_TargetThreatGlow", "OVERLAY", nil, 5)
                mirror:SetTexture(ctx.TEXTURES.THREAT)
                mirror:SetTexCoord(unpack(BAND_COORDS))
                mirror:SetVertexColor(1, 0, 0, 1)
                mirror:SetBlendMode("ADD")
                mirror:SetAlpha(BAND_ALPHA)
                mirror:Hide()

                local circle = holder:CreateTexture("DragonUI_TargetThreatCircle", "OVERLAY", nil, 5)
                circle:SetTexture(ctx.TEXTURES.THREAT)
                circle:SetTexCoord(unpack(DISC_COORDS))
                circle:SetVertexColor(1, 0, 0, 1)
                circle:SetBlendMode("ADD")
                circle:SetAlpha(DISC_ALPHA)
                circle:SetSize(DISC_SIZE, DISC_SIZE)
                circle:Hide()

                TargetFrame.DragonUI_ThreatGlow = mirror
                TargetFrame.DragonUI_ThreatCircle = circle
                return mirror, circle
            end

            local function LayoutThreatGlow()
                local mirror, circle = EnsureThreatGlow()
                if not mirror or not circle then return end
                local portrait = _G.TargetFramePortrait
                local nameBg = _G.TargetFrameNameBackground
                local manaBar = _G.TargetFrameManaBar

                -- The straight part follows the name plate (so a two-line name
                -- stays inside the glow) and ends at the power bar.
                mirror:ClearAllPoints()
                if nameBg and manaBar and portrait then
                    mirror:SetPoint("TOPLEFT", nameBg, "TOPLEFT", 0, 1)
                    -- Bottom follows the power bar (the portrait reaches lower
                    -- than the frame, so anchoring to it made the glow hang).
                    mirror:SetPoint("BOTTOM", manaBar, "BOTTOM", 0, -2)
                    -- Right edge stops at the portrait: the art continues into the disc.
                    mirror:SetPoint("RIGHT", portrait, "LEFT", -1, 0)
                elseif nameBg and manaBar then
                    mirror:SetPoint("TOPLEFT", nameBg, "TOPLEFT", 0, 1)
                    mirror:SetPoint("BOTTOMRIGHT", manaBar, "BOTTOMRIGHT", -2, -2)
                elseif portrait then
                    mirror:SetPoint("TOPLEFT", portrait, "TOPLEFT", -124, 1)
                    mirror:SetPoint("BOTTOMRIGHT", portrait, "BOTTOMRIGHT", -2, -2)
                else
                    mirror:SetSize(188, 67)
                    mirror:SetPoint("CENTER", TargetFrame, "CENTER", 0, 0)
                end

                -- The disc sits on the portrait: its hole is smaller than the
                -- portrait, so the portrait covers the middle of the glow.
                circle:ClearAllPoints()
                circle:SetSize(DISC_SIZE, DISC_SIZE)
                circle:SetPoint("CENTER", portrait or TargetFrame, "CENTER", 0, -1)
            end

            local function UpdateThreatGlow()
                if not TargetFrame then return end
                local mirror, circle = EnsureThreatGlow()
                if not mirror or not circle then return end
                local status = UnitExists("target") and UnitThreatSituation("player", "target")
                if status and status >= 3 then
                    LayoutThreatGlow()
                    mirror:Show()
                    circle:Show()
                else
                    mirror:Hide()
                    circle:Hide()
                end
            end

            -- Keep the Blizzard glow invisible; ours replaces it.
            local function ApplyTargetThreatStyle(threatFlash)
                if threatFlash and threatFlash.GetAlpha and threatFlash:GetAlpha() > 0 then
                    threatFlash:SetAlpha(0)
                end
                UpdateThreatGlow()
            end
            ctx.Module.UpdateThreatGlow = UpdateThreatGlow

            local function HookThreatObject(obj)
                if not obj or obj._duiThreatHooked then return end
                obj._duiThreatHooked = true
                hooksecurefunc(obj, "Show", ApplyTargetThreatStyle)
                if obj.SetAlpha then hooksecurefunc(obj, "SetAlpha", ApplyTargetThreatStyle) end
            end

            hooksecurefunc("TargetFrame_CheckClassification",
                function(self, forceNormalTexture)
                    if self == TargetFrame then
                        if _G.TargetFrameTextureFrameTexture then
                            _G.TargetFrameTextureFrameTexture:SetAlpha(0)
                            _G.TargetFrameTextureFrameTexture:Hide()
                        end
                        if _G.TargetFrameBackground then
                            _G.TargetFrameBackground:SetAlpha(0)
                            _G.TargetFrameBackground:Hide()
                        end
                        ApplyTargetThreatStyle(_G.TargetFrameFlash)
                    end
                end)

            if _G.UnitFrameThreatIndicator_Update then
                hooksecurefunc("UnitFrameThreatIndicator_Update", function(unitFrame)
                    if unitFrame == TargetFrame then
                        ApplyTargetThreatStyle(_G.TargetFrameFlash)
                    end
                end)
            end

            HookThreatObject(_G.TargetFrameFlash)

            local eventsFrame = CreateFrame("Frame")
            eventsFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
            eventsFrame:RegisterEvent("UNIT_THREAT_SITUATION_UPDATE")
            eventsFrame:RegisterEvent("UNIT_THREAT_LIST_UPDATE")
            eventsFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
            eventsFrame:SetScript("OnEvent", function()
                UpdateThreatGlow()
                -- The name plate resizes a moment after the target changes.
                if _G.C_Timer and _G.C_Timer.After then
                    _G.C_Timer.After(0.1, UpdateThreatGlow)
                end
            end)
            ctx.Module.threatEventsFrame = eventsFrame

            UpdateThreatGlow()
            ctx.Module.threatHooked = true
        end

        if not ctx.Module.classificationHooked then
            local delayFrame = CreateFrame("Frame")
            delayFrame:Hide()
            delayFrame.elapsed = 0
            delayFrame:SetScript("OnUpdate", function(self, dt)
                self.elapsed = self.elapsed + dt
                if self.elapsed >= 0.1 then
                    self:Hide()
                    if UnitExists("target") then
                        ctx.UpdateClassification()
                    end
                end
            end)

            if _G.TargetFrame_CheckClassification then
                hooksecurefunc("TargetFrame_CheckClassification",
                    function()
                        if UnitExists("target") then
                            delayFrame.elapsed = 0
                            delayFrame:Show()
                        end
                    end)
            end

            if _G.TargetFrame_Update then
                hooksecurefunc("TargetFrame_Update", function()
                    if UnitExists("target") then
                        ctx.UpdateClassification()
                    end
                end)
            end

            ctx.Module.classificationHooked = true
        end

        InstallDetachedAuraLayoutHook()
     end,

    setupExtraHooks = function(UpdateHealthBarColor, UpdateClassPortrait)
        if not _G.DragonUI_TargetHealthHookSetup then
            hooksecurefunc("UnitFrameHealthBar_Update",
                function(statusbar, unit)
                    if statusbar == TargetFrameHealthBar
                       and unit == "target" then
                        UpdateHealthBarColor()
                    end
                end)

            hooksecurefunc("TargetFrame_Update", function()
                if UnitExists("target") then
                    UpdateHealthBarColor()
                    UpdateClassPortrait()
                end
            end)

            _G.DragonUI_TargetHealthHookSetup = true
        end
    end,

    extraEventHandler = function(event, unitToken, UpdateClassification,
                                  UpdateHealthBarColor, ForceUpdatePowerBar,
                                  textSystem, ...)
        local unit = ...
        if unit ~= unitToken or not UnitExists(unitToken) then return end

        if event == "UNIT_MODEL_CHANGED" then
            UpdateClassification()
            UpdateHealthBarColor()
            if textSystem then textSystem.update() end
        elseif event == "UNIT_LEVEL"
            or event == "UNIT_NAME_UPDATE" then
            UpdateClassification()
        end
    end,
})

-- ============================================================================
-- PUBLIC API
-- ============================================================================

addon.TargetFrame = {
    Refresh                  = api.Refresh,
    RefreshTargetFrame       = api.Refresh,
    Reset                    = api.Reset,
    anchor                   = api.anchor,
    ChangeTargetFrame        = api.Refresh,
    UpdateTargetHealthBarColor = function()
        if UnitExists("target") then
            api.UpdateHealthBarColor()
        end
    end,
    UpdateTargetClassPortrait = api.UpdateClassPortrait,
}

addon.unitframe = addon.unitframe or {}
addon.unitframe.ChangeTargetFrame   = api.Refresh
addon.unitframe.ReApplyTargetFrame  = api.Refresh

function addon:RefreshTargetFrame()
    api.Refresh()
end