local addon = select(2, ...);
local L = addon.L

local function GetTrackerFrame()
    return _G.WatchFrame or _G.ObjectiveTrackerFrame
end

-- =============================================================================
-- DRAGONUI QUEST TRACKER MODULE 
-- =============================================================================

local QuestTrackerModule = {
    initialized = false,
    applied = false,
    originalWatchFramePoint = nil,
}
addon.QuestTrackerModule = QuestTrackerModule

-- Register with ModuleRegistry (if available)
if addon.RegisterModule then
    addon:RegisterModule("questtracker", QuestTrackerModule,
        addon.L["Quest Tracker"],
        addon.L["Quest tracker positioning and styling"])
end

QuestTrackerModule.questTrackerFrame = nil

-- =============================================================================
-- MODULE ENABLED CHECK
-- =============================================================================
local function IsModuleEnabled()
    return addon:IsModuleEnabled("questtracker")
end

-- =============================================================================
-- CONFIG SYSTEM
-- =============================================================================
local function GetQuestTrackerConfig()
    if not (addon.db and addon.db.profile and addon.db.profile.questtracker) then
        return -210, -255, "TOPRIGHT", true
    end
    local config = addon.db.profile.questtracker
    return config.x or -210, config.y or -255, config.anchor or "TOPRIGHT", config.show_header ~= false
end

local function GetQuestFontSize()
    if addon.db and addon.db.profile and addon.db.profile.questtracker then
        return addon.db.profile.questtracker.font_size or 11
    end
    return 11
end

-- =============================================================================
-- FORMATTING & COMPACTING
-- =============================================================================
local function ApplyQuestTrackerFontsAndLayout()
    local targetSize = GetQuestFontSize()
    local lineSets = { WATCHFRAME_QUESTLINES, WATCHFRAME_ACHIEVEMENTLINES }

    for _, lineSet in ipairs(lineSets) do
        if lineSet then
            for _, line in ipairs(lineSet) do
                if line then
                    line:SetHeight(targetSize + 1)
                    
                    if line.text then
                        line.text:SetWordWrap(false)
                        line.text:SetHeight(targetSize + 1)
                        if line.text.GetFont then
                            local fp, _, fl = line.text:GetFont()
                            if fp then line.text:SetFont(fp, targetSize, fl) end
                        end
                    end
                    if line.dash then
                        line.dash:SetWordWrap(false)
                        line.dash:SetHeight(targetSize + 1)
                        if line.dash.GetFont then
                            local fp, _, fl = line.dash:GetFont()
                            if fp then line.dash:SetFont(fp, targetSize, fl) end
                        end
                    end
                end
            end
        end
    end

    local title = WatchFrameTitle
    if title and title.GetFont then
        local path, _, flags = title:GetFont()
        if path then
            title:SetFont(path, 12, flags)
        end
    end
end

-- =============================================================================
-- TIMER FUNCTIONS FOR 3.3.5 COMPATIBILITY
-- =============================================================================
local timerFrames = {}
local function ScheduleTimer(delay, func)
    if _G.C_Timer and _G.C_Timer.After then
        _G.C_Timer.After(delay, func)
        return
    end
    local timerFrame = CreateFrame("Frame")
    local elapsed = 0
    timerFrame:SetScript("OnUpdate", function(self, delta)
        elapsed = elapsed + delta
        if elapsed >= delay then
            func()
            self:Hide()
            self:SetScript("OnUpdate", nil)
            timerFrames[self] = nil
        end
    end)
    timerFrame:Show()
    timerFrames[timerFrame] = true
end

-- =============================================================================
-- REPLACE BLIZZARD FRAME
-- =============================================================================
local watchFrameAttached = false
local QUESTTRACKER_MAX_HEIGHT = 600
local QUESTTRACKER_WIDTH = 320

local function ReplaceBlizzardFrame(frame)
    local watchFrame = GetTrackerFrame()
    if not watchFrame then return end

    watchFrame:SetClampedToScreen(false)

    if not watchFrameAttached then
        watchFrame:SetAlpha(0)
        watchFrame:EnableMouse(false)
        if watchFrame.BlocksFrame and watchFrame.BlocksFrame.EnableMouse then
            watchFrame.BlocksFrame:EnableMouse(false)
        end
        if watchFrame.HeaderMenu and watchFrame.HeaderMenu.EnableMouse then
            watchFrame.HeaderMenu:EnableMouse(false)
        end
        if watchFrame.HeaderMenu and watchFrame.HeaderMenu.MinimizeButton then
            watchFrame.HeaderMenu.MinimizeButton:EnableMouse(true)
            watchFrame.HeaderMenu.MinimizeButton:SetFrameLevel((watchFrame:GetFrameLevel() or 1) + 10)
        end
        watchFrame:SetMovable(true)
        watchFrame:SetUserPlaced(true)
        watchFrame:ClearAllPoints()
        watchFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
        if _G.WatchFrame then
            watchFrame:SetWidth(QUESTTRACKER_WIDTH)
            watchFrame:SetHeight(QUESTTRACKER_MAX_HEIGHT)
        end

        if WatchFrameLines and WatchFrameHeader then
            WatchFrameLines:ClearAllPoints()
            WatchFrameLines:SetPoint("TOPLEFT", WatchFrameHeader, 'BOTTOMLEFT', 0, -2)
        end

        ScheduleTimer(0.1, function()
            if QuestTrackerModule.SyncHoverVisibility then
                QuestTrackerModule:SyncHoverVisibility()
            else
                watchFrame:SetAlpha(1)
            end
        end)
        watchFrameAttached = true
    else
        watchFrame:SetUserPlaced(true)
        watchFrame:ClearAllPoints()
        watchFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
        if _G.WatchFrame then
            watchFrame:SetWidth(QUESTTRACKER_WIDTH)
            watchFrame:SetHeight(QUESTTRACKER_MAX_HEIGHT)
        end
    end
end

-- =============================================================================
-- QUEST COUNTING FUNCTIONS
-- =============================================================================
local function GetTrackedQuestsCount()
    local count = 0
    local success, numWatches = pcall(GetNumQuestWatches)
    if success and numWatches then
        for i = 1, numWatches do
            local questIndex = GetQuestIndexForWatch(i)
            if questIndex and IsQuestWatched(questIndex) then
                count = count + 1
            end
        end
    end
    return count
end

-- =============================================================================
-- QUEST TRACKER STYLING
-- =============================================================================
local function ApplyCollapseExpandButtonArt()
    local btn = WatchFrameCollapseExpandButton
    if not btn then return end

    local collapsed = GetTrackerFrame() and GetTrackerFrame().collapsed
    local normalAtlas = collapsed and 'QuestTracker-Expand' or 'QuestTracker-Collapse'
    local pushedAtlas = collapsed and 'QuestTracker-Expand-Pressed' or 'QuestTracker-Collapse-Pressed'

    local function skinTex(tex, atlas)
        if not tex or not addon.functions.atlas_unpack then return end
        local path, _, _, left, right, top, bottom = addon.functions.atlas_unpack(atlas)
        if not path then return end
        tex:SetTexture(path)
        tex:SetTexCoord(left, right, top, bottom)
        tex:SetAllPoints(btn)
    end

    skinTex(btn:GetNormalTexture(), normalAtlas)
    skinTex(btn:GetPushedTexture(), pushedAtlas)
    local disabled = btn:GetDisabledTexture()
    if disabled then
        skinTex(disabled, normalAtlas)
        disabled:SetDesaturated(true)
    end

    local hi = btn:GetHighlightTexture()
    if hi then
        skinTex(hi, 'QuestTracker-Red-Highlight')
        hi:SetBlendMode('ADD')
    end
end

local function ApplyQuestTrackerStyling()
    local watchFrame = GetTrackerFrame()
    if not watchFrame or not watchFrame:IsShown() then return end
    if not WatchFrameCollapseExpandButton then return end

    local trackedQuestsCount = GetTrackedQuestsCount()

    local headerWidth = QUESTTRACKER_WIDTH
    local btnW = 16
    local btnH = 16
    local btn = WatchFrameCollapseExpandButton
    local headerHeight = 26

    watchFrame.background = watchFrame.background or watchFrame:CreateTexture(nil, 'BACKGROUND')
    local background = watchFrame.background

    pcall(background.set_atlas, background, 'QuestTracker-Header', true)

    btn:SetSize(btnW, btnH)
    btn:ClearAllPoints()
    btn:SetPoint('TOPRIGHT', watchFrame, 'TOPRIGHT', -8, -4)

    if WatchFrameHeader then
        WatchFrameHeader:ClearAllPoints()
        WatchFrameHeader:SetPoint('TOPLEFT', watchFrame, 'TOPLEFT', 0, -2)
    end
    if WatchFrameTitle and WatchFrameHeader then
        WatchFrameTitle:ClearAllPoints()
        WatchFrameTitle:SetPoint('TOPLEFT', WatchFrameHeader, 'TOPLEFT', 0, 0)
    end
    background:ClearAllPoints()
    background:SetPoint('TOPLEFT', watchFrame, 'TOPLEFT', 0, 0)
    background:SetSize(headerWidth, headerHeight)
    background:SetAlpha(0.9)
    ApplyCollapseExpandButtonArt()

    local _, _, _, showHeader = GetQuestTrackerConfig()
    local questHelperLoaded = IsAddOnLoaded and IsAddOnLoaded("QuestHelper")

    if trackedQuestsCount > 0 and showHeader and not questHelperLoaded then
        background:Show()
    else
        background:Hide()
    end
end

-- =============================================================================
-- ENHANCED UPDATE FUNCTION WITH PROTECTION
-- =============================================================================
local updateInProgress = false
local lastUpdateTime = 0

local function ForceUpdateQuestTracker()
    if updateInProgress then return end
    
    local now = GetTime()
    if now - lastUpdateTime < 0.05 then return end
    
    updateInProgress = true
    lastUpdateTime = now
    
    if GetTrackerFrame() then
        GetTrackerFrame():SetWidth(QUESTTRACKER_WIDTH)
        GetTrackerFrame():SetHeight(QUESTTRACKER_MAX_HEIGHT)
    end

    ApplyQuestTrackerFontsAndLayout()
    pcall(ApplyQuestTrackerStyling)
    
    updateInProgress = false
end

-- =============================================================================
-- POSITION UPDATE
-- =============================================================================
local function UpdateQuestTrackerPosition()
    if QuestTrackerModule.questTrackerFrame then
        local x, y, anchor = GetQuestTrackerConfig()
        QuestTrackerModule.questTrackerFrame:SetWidth(QUESTTRACKER_WIDTH)
        QuestTrackerModule.questTrackerFrame:ClearAllPoints()
        QuestTrackerModule.questTrackerFrame:SetPoint(anchor, UIParent, anchor, x, y)
    end
end

-- =============================================================================
-- DRAGONUI REFRESH FUNCTION
-- =============================================================================
function addon.RefreshQuestTracker()
    if not IsModuleEnabled() then return end
    if not QuestTrackerModule.initialized then QuestTrackerModule:Initialize() end
    
    UpdateQuestTrackerPosition()
    ForceUpdateQuestTracker()
    ScheduleTimer(0.05, ForceUpdateQuestTracker)
end

local lastContentBottom = nil

local watchFrameContentHoverProxy = {
    IsVisible = function() return GetTrackerFrame() and GetTrackerFrame():IsVisible() end,
    IsMouseOver = function()
        if not GetTrackerFrame() or not lastContentBottom then return false end
        local top, left, right = GetTrackerFrame():GetTop(), GetTrackerFrame():GetLeft(), GetTrackerFrame():GetRight()
        if not (top and left and right) then return false end
        local scale = UIParent:GetEffectiveScale()
        local x, y = GetCursorPosition()
        x, y = x / scale, y / scale
        return x >= left and x <= right and y >= top and y >= lastContentBottom
    end,
    HookScript = function(_, ...) return GetTrackerFrame():HookScript(...) end,
    EnableMouse = function(_, ...) return GetTrackerFrame():EnableMouse(...) end,
}

-- =============================================================================
-- INITIALIZATION
-- =============================================================================
function QuestTrackerModule:Initialize()
    if addon.LogDiag then addon.LogDiag('QUESTTRACKER', 'Initialize called initialized=' .. tostring(self.initialized) .. ' enabled=' .. tostring(IsModuleEnabled())) end
    if self.initialized then return end
    
    if not IsModuleEnabled() then
        return
    end

    self.questTrackerFrame = CreateFrame('Frame', 'DragonUI_QuestTrackerFrame', UIParent)
    self.questTrackerFrame:SetSize(QUESTTRACKER_WIDTH, 200)
    self.questTrackerFrame:SetFrameLevel(100)
    self.questTrackerFrame:SetFrameStrata('FULLSCREEN')
    self.questTrackerFrame:EnableMouse(false)
    self.questTrackerFrame:SetMovable(false)
    self.questTrackerFrame:SetClampedToScreen(false)
    
    if addon.AddNineslice then
        addon.AddNineslice(self.questTrackerFrame)
        addon.SetNinesliceState(self.questTrackerFrame, false)
        addon.HideNineslice(self.questTrackerFrame)
        self.questTrackerFrame.editorTexture = self.questTrackerFrame.NineSlice and self.questTrackerFrame.NineSlice.Center
    end
    
    do
        local L = addon.L
        local fontString = self.questTrackerFrame:CreateFontString(nil, "OVERLAY", 'GameFontNormalLarge')
        fontString:SetPoint("CENTER", self.questTrackerFrame, "CENTER", 0, 0)
        fontString:SetText(L and L["Quest Tracker"] or "Quest Tracker")
        fontString:Hide()
        self.questTrackerFrame.editorText = fontString
    end

    if GetTrackerFrame() then
        local point, relativeTo, relativePoint, x, y = GetTrackerFrame():GetPoint()
        self.originalWatchFramePoint = { point, relativeTo, relativePoint, x, y }
    end

    UpdateQuestTrackerPosition()
    ReplaceBlizzardFrame(self.questTrackerFrame)

    if addon.RegisterEditableFrame then
        addon:RegisterEditableFrame({
            name = "questtracker",
            frame = self.questTrackerFrame,
            blizzardFrame = GetTrackerFrame(),
            configPath = nil,
            showTest = function()
                QuestTrackerModule:ShowEditorTest()
            end,
            hideTest = function()
                QuestTrackerModule:HideEditorTest(true)
            end,
            onShow = function()
                self.questTrackerFrame:SetClampedToScreen(false)
                if GetTrackerFrame() then GetTrackerFrame():SetClampedToScreen(false) end
            end,
            onHide = function()
                self.questTrackerFrame:SetClampedToScreen(false)
                if GetTrackerFrame() then GetTrackerFrame():SetClampedToScreen(false) end
                UpdateQuestTrackerPosition()
                ReplaceBlizzardFrame(QuestTrackerModule.questTrackerFrame)
                ForceUpdateQuestTracker()
            end,
            module = QuestTrackerModule
        })
    end

    self.initialized = true
    self.applied = true

    ApplyQuestTrackerFontsAndLayout()

    if addon.VisibilityFade and GetTrackerFrame() then
        addon.VisibilityFade.Register("questtracker", GetTrackerFrame(), {
            dbTable = function()
                if not IsModuleEnabled() then return nil end
                return addon.db and addon.db.profile and addon.db.profile.questtracker
            end,
            hoverFrames = {
                watchFrameContentHoverProxy,
                WatchFrameHeader,
                WatchFrameCollapseExpandButton,
                _G.ObjectiveTrackerFrame and _G.ObjectiveTrackerFrame.HeaderMenu,
                _G.ObjectiveTrackerFrame and _G.ObjectiveTrackerFrame.HeaderMenu and _G.ObjectiveTrackerFrame.HeaderMenu.MinimizeButton,
            },
            enableMouse = false,
            clickThrough = false,
            mouseSafeInCombat = true,
        })
    end

    self:SyncHoverVisibility()
end

local function SyncQuestLineHoverButtons()
    if not (addon.VisibilityFade and GetTrackerFrame()) then return end
    local found = {}
    for i = 1, 40 do
        local link = _G["WatchFrameLinkButton" .. i]
        if link then table.insert(found, link) end
        local item = _G["WatchFrameItem" .. i]
        if item then table.insert(found, item) end
    end
    if #found > 0 then
        addon.VisibilityFade.AddHoverFrames("questtracker", found)
    end
end

local function SyncQuestTrackerHitRect()
    if not _G.WatchFrame then return end
    if not GetTrackerFrame() then return end
    local top = GetTrackerFrame():GetTop()
    local frameBottom = GetTrackerFrame():GetBottom()
    if not (top and frameBottom) then return end

    local function ExcludeEntireFrame()
        GetTrackerFrame():SetHitRectInsets(0, 0, 0, math.max(0, top - frameBottom))
        lastContentBottom = nil
    end

    local contentBottom = nil
    if WatchFrameHeader and WatchFrameHeader:IsShown() then
        contentBottom = WatchFrameHeader:GetBottom()
    end

    if GetTrackerFrame().collapsed then
        if not contentBottom then
            ExcludeEntireFrame()
        else
            GetTrackerFrame():SetHitRectInsets(0, 0, 0, math.max(0, (contentBottom - frameBottom) - 4))
            lastContentBottom = contentBottom
        end
        return
    end

    local function considerLines(lineSet)
        if not lineSet then return end
        for _, line in pairs(lineSet) do
            if line and line.IsShown and line:IsShown() then
                local b = line:GetBottom()
                if b and (not contentBottom or b < contentBottom) then
                    contentBottom = b
                end
            end
        end
    end
    considerLines(WATCHFRAME_QUESTLINES)
    considerLines(WATCHFRAME_ACHIEVEMENTLINES)
    for i = 1, 40 do
        local item = _G["WatchFrameItem" .. i]
        if item and item:IsShown() then
            local b = item:GetBottom()
            if b and (not contentBottom or b < contentBottom) then
                contentBottom = b
            end
        end
    end

    if not contentBottom then
        ExcludeEntireFrame()
        return
    end

    local bottomInset = math.max(0, (contentBottom - frameBottom) - 4)
    GetTrackerFrame():SetHitRectInsets(0, 0, 0, bottomInset)
    lastContentBottom = contentBottom
end

function QuestTrackerModule:SyncHoverVisibility()
    if not GetTrackerFrame() then return end
    if addon.VisibilityFade then
        addon.VisibilityFade.Update("questtracker")
    end
    SyncQuestTrackerHitRect()
end

-- =============================================================================
-- APPLY/RESTORE SYSTEM
-- =============================================================================
function QuestTrackerModule:ApplySystem()
    if self.applied then return end
    
    if not self.initialized then
        self:Initialize()
        return
    end
    
    if self.questTrackerFrame then
        ReplaceBlizzardFrame(self.questTrackerFrame)
        UpdateQuestTrackerPosition()
        ForceUpdateQuestTracker()
    end

    self.applied = true
    self:SyncHoverVisibility()
end

function QuestTrackerModule:RestoreSystem()
    if not self.applied then return end
    
    if GetTrackerFrame() and self.originalWatchFramePoint then
        GetTrackerFrame():ClearAllPoints()
        local p = self.originalWatchFramePoint
        GetTrackerFrame():SetPoint(p[1], p[2] or UIParent, p[3], p[4], p[5])
        GetTrackerFrame():SetAlpha(1)
        GetTrackerFrame():EnableMouse(true)
        GetTrackerFrame():SetUserPlaced(false)
    end

    if addon.VisibilityFade then
        addon.VisibilityFade.Reset("questtracker")
    end

    if GetTrackerFrame() and GetTrackerFrame().background then
        GetTrackerFrame().background:Hide()
    end

    if WatchFrameHeader then
        WatchFrameHeader:ClearAllPoints()
        WatchFrameHeader:SetPoint('TOPLEFT', GetTrackerFrame(), 'TOPLEFT', 0, -6)
    end
    if WatchFrameTitle and WatchFrameHeader then
        WatchFrameTitle:ClearAllPoints()
        WatchFrameTitle:SetPoint('TOPLEFT', WatchFrameHeader, 'TOPLEFT', 0, 0)
    end
    if WatchFrameCollapseExpandButton then
        WatchFrameCollapseExpandButton:SetSize(16, 16)
        WatchFrameCollapseExpandButton:ClearAllPoints()
        WatchFrameCollapseExpandButton:SetPoint('TOPRIGHT', GetTrackerFrame(), 'TOPRIGHT', -12, -5)
    end
    
    self.applied = false
end

-- =============================================================================
-- HOOK SYSTEM
-- =============================================================================
local hooksInstalled = false

local function InstallQuestTrackerHooks()
    if not GetTrackerFrame() or hooksInstalled then return end

    if WatchFrame_Collapse then
        hooksecurefunc('WatchFrame_Collapse', function(self)
            if self then
                self:SetWidth(QUESTTRACKER_WIDTH)
            end
            if IsModuleEnabled() then
                ApplyCollapseExpandButtonArt()
                SyncQuestTrackerHitRect()
            end
        end)
    end

    if WatchFrame_Expand then
        hooksecurefunc('WatchFrame_Expand', function()
            if IsModuleEnabled() then
                ApplyCollapseExpandButtonArt()
                SyncQuestTrackerHitRect()
            end
        end)
    end

    local watchFrameHookActive = false
    if WatchFrame_Update then
        hooksecurefunc('WatchFrame_Update', function()
            if watchFrameHookActive then return end
            if not IsModuleEnabled() then return end
            if not QuestTrackerModule.initialized then return end

            local watchFrame = GetTrackerFrame()
            if not watchFrame then return end

            watchFrame:SetWidth(QUESTTRACKER_WIDTH)
            watchFrame:SetHeight(QUESTTRACKER_MAX_HEIGHT)

            watchFrameHookActive = true

            local prevLine = nil
            local lineSets = { WATCHFRAME_QUESTLINES, WATCHFRAME_ACHIEVEMENTLINES }
            
            for _, lineSet in ipairs(lineSets) do
                if lineSet then
                    for i = 1, #lineSet do
                        local line = lineSet[i]
                        if line and line:IsShown() then
                            line:SetWidth(QUESTTRACKER_WIDTH - 20)
                            if line.text then 
                                line.text:SetWidth(QUESTTRACKER_WIDTH - 30) 
                                line.text:SetWordWrap(false)
                            end
                            
                            line:ClearAllPoints()
                            if not prevLine then
                                if WatchFrameHeader then
                                    line:SetPoint("TOPLEFT", WatchFrameHeader, "BOTTOMLEFT", 0, -4)
                                end
                            else
                                line:SetPoint("TOPLEFT", prevLine, "BOTTOMLEFT", 0, 1)
                            end
                            prevLine = line
                        end
                    end
                end
            end

            ApplyQuestTrackerFontsAndLayout()
            pcall(ApplyQuestTrackerStyling)

            SyncQuestLineHoverButtons()
            SyncQuestTrackerHitRect()

            watchFrameHookActive = false
        end)
    end

    -- 7.3.5 moved these into C_QuestLog; hooking a missing global would throw.
    if AddQuestWatch then
        hooksecurefunc('AddQuestWatch', function(questIndex)
            ScheduleTimer(0.05, ForceUpdateQuestTracker)
        end)
    end

    if RemoveQuestWatch then
        hooksecurefunc('RemoveQuestWatch', function(questIndex)
            ScheduleTimer(0.05, ForceUpdateQuestTracker)
        end)
    end

    if AddTrackedAchievement then
        hooksecurefunc('AddTrackedAchievement', function()
            ScheduleTimer(0.05, ForceUpdateQuestTracker)
        end)
    end

    if RemoveTrackedAchievement then
        hooksecurefunc('RemoveTrackedAchievement', function()
            ScheduleTimer(0.05, ForceUpdateQuestTracker)
        end)
    end
    
    if AbandonQuest then
        hooksecurefunc('AbandonQuest', function()
            ScheduleTimer(0.05, ForceUpdateQuestTracker)
        end)
    end
    
    if QuestLog_Update then
        hooksecurefunc('QuestLog_Update', function()
            ScheduleTimer(0.05, ForceUpdateQuestTracker)
        end)
    end

    if _G.ObjectiveTracker_Update then
        hooksecurefunc("ObjectiveTracker_Update", function()
            if IsModuleEnabled() and QuestTrackerModule.initialized and QuestTrackerModule.questTrackerFrame and _G.ObjectiveTrackerFrame then
                _G.ObjectiveTrackerFrame:ClearAllPoints()
                _G.ObjectiveTrackerFrame:SetPoint("TOPLEFT", QuestTrackerModule.questTrackerFrame, "TOPLEFT", 0, 0)
            end
        end)
    end

    if UIParent_ManageFramePositions then
        hooksecurefunc("UIParent_ManageFramePositions", function()
            if not IsModuleEnabled() then return end
            if not QuestTrackerModule.initialized then return end
            if QuestTrackerModule.questTrackerFrame then
                ReplaceBlizzardFrame(QuestTrackerModule.questTrackerFrame)
            end
            if GetTrackerFrame() then
                GetTrackerFrame():SetWidth(QUESTTRACKER_WIDTH)
                GetTrackerFrame():SetHeight(QUESTTRACKER_MAX_HEIGHT)
            end
        end)
    end

    if WatchFrameItem_UpdateCooldown then
        local original = WatchFrameItem_UpdateCooldown
        WatchFrameItem_UpdateCooldown = function(self)
            local ok = pcall(original, self)
            if not ok and self and self.Cooldown then
                self.Cooldown:Hide()
            end
        end
    end

    hooksInstalled = true
end

-- =============================================================================
-- EDITOR MODE FUNCTIONS
-- =============================================================================
function QuestTrackerModule:ShowEditorTest()
    if self.questTrackerFrame then
        self.questTrackerFrame:SetMovable(true)
        self.questTrackerFrame:EnableMouse(true)
        self.questTrackerFrame:RegisterForDrag("LeftButton")
        self.questTrackerFrame:SetClampedToScreen(false)
        
        if GetTrackerFrame() then
            self.questTrackerFrame:SetSize(QUESTTRACKER_WIDTH, 200)
            GetTrackerFrame():SetClampedToScreen(false)
        end
        
        if self.questTrackerFrame.NineSlice and addon.ShowNineslice then
            addon.SetNinesliceState(self.questTrackerFrame, false)
            addon.ShowNineslice(self.questTrackerFrame)
        end
        
        if self.questTrackerFrame.editorText then
            self.questTrackerFrame.editorText:Show()
        end

        self.questTrackerFrame:SetScript("OnMouseDown", function(frame, button)
            if button == "LeftButton" and addon.SelectEditorFrame then
                addon.SelectEditorFrame(frame)
            end
        end)

        self.questTrackerFrame:SetScript("OnDragStart", function(frame)
            frame:StartMoving()
            if addon.selectedEditorFrame ~= frame and addon.SelectEditorFrame then
                addon.SelectEditorFrame(frame)
            end
            if addon.ClearSelectionTint then
                addon.ClearSelectionTint(frame)
            end
        end)

        self.questTrackerFrame:SetScript("OnDragStop", function(frame)
            frame:StopMovingOrSizing()
            frame:SetScript("OnUpdate", nil)
            if addon.ApplySelectionTint then
                addon.ApplySelectionTint(frame)
            end

            local left = frame:GetLeft()
            local top = frame:GetTop()
            local uTop = UIParent:GetTop()
            if left and top and uTop then
                local frameScale = frame:GetEffectiveScale()
                local uiScale = UIParent:GetEffectiveScale()
                local x = (left * frameScale) / frameScale
                local y = (top * frameScale - uTop * uiScale) / frameScale

                x = math.floor(x + 0.5)
                y = math.floor(y + 0.5)

                frame:ClearAllPoints()
                frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, y)
                frame:SetUserPlaced(false)

                if addon.db and addon.db.profile then
                    if not addon.db.profile.questtracker then
                        addon.db.profile.questtracker = {}
                    end
                    addon.db.profile.questtracker.anchor = "TOPLEFT"
                    addon.db.profile.questtracker.x = x
                    addon.db.profile.questtracker.y = y
                end
            end
        end)
    end
end

function QuestTrackerModule:HideEditorTest(savePosition)
    if self.questTrackerFrame then
        self.questTrackerFrame:SetMovable(false)
        self.questTrackerFrame:EnableMouse(false)
        self.questTrackerFrame:SetScript("OnDragStart", nil)
        self.questTrackerFrame:SetScript("OnDragStop", nil)
        self.questTrackerFrame:SetScript("OnMouseDown", nil)
        
        if self.questTrackerFrame.NineSlice and addon.HideNineslice then
            addon.HideNineslice(self.questTrackerFrame)
        end
        if self.questTrackerFrame.editorText then
            self.questTrackerFrame.editorText:Hide()
        end

        if savePosition then
            UpdateQuestTrackerPosition()
        end
    end
end

-- =============================================================================
-- EVENT SYSTEM
-- =============================================================================
local function OnPlayerEnteringWorld()
    if IsModuleEnabled() and not QuestTrackerModule.initialized then QuestTrackerModule:Initialize() end
    if not IsModuleEnabled() then return end

    ApplyQuestTrackerFontsAndLayout()
    ScheduleTimer(0.1, ApplyQuestTrackerFontsAndLayout)
    ScheduleTimer(0.3, ApplyQuestTrackerFontsAndLayout)

    ScheduleTimer(0.3, function()
        if QuestTrackerModule.initialized and QuestTrackerModule.questTrackerFrame then
            UpdateQuestTrackerPosition()
            ReplaceBlizzardFrame(QuestTrackerModule.questTrackerFrame)
        end
    end)
    
    if not hooksInstalled then
        ScheduleTimer(1.0, function()
            InstallQuestTrackerHooks()
            ForceUpdateQuestTracker()
        end)
    end
end

local lastQuestUpdate = 0
local previousQuestCount = 0

local function OnQuestLogUpdate()
    if not IsModuleEnabled() then return end
    
    local now = GetTime()
    if now - lastQuestUpdate < 0.05 then return end
    lastQuestUpdate = now
    
    local currentQuestCount = GetTrackedQuestsCount()
    if currentQuestCount ~= previousQuestCount then
        previousQuestCount = currentQuestCount
        ScheduleTimer(0.05, ForceUpdateQuestTracker)
    end
end

addon.package:RegisterEvents(function()
    if IsModuleEnabled() then
        QuestTrackerModule:Initialize()
    end
end, 'PLAYER_LOGIN')

addon.package:RegisterEvents(OnPlayerEnteringWorld, 'PLAYER_ENTERING_WORLD')
addon.package:RegisterEvents(OnQuestLogUpdate, 'QUEST_LOG_UPDATE')