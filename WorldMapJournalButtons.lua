local _,ns=...

local SIZE,GAP=30,4

-- Find a gap down the left edge in viewport units. Addons can parent their
-- controls to the map, the viewport, or a full-size overlay at another scale.
-- Skip the scrolling canvas entirely: its children are geographic pins.
local function freeSlots(map,viewport,ownButtons,count)
    local offsets={}
    local left,bottom,width,height=viewport:GetRect()
    if not left or width<SIZE+2*GAP or height<SIZE+2*GAP then return offsets end
    local top,scale=bottom+height,viewport:GetEffectiveScale()
    local canvas=map:GetCanvas()
    local intervals={}
    local function collect(parent,depth)
        for _,frame in ipairs({parent:GetChildren()}) do
            if frame~=canvas and not ownButtons[frame] and not frame:IsForbidden() and frame:IsShown() then
                local ok,x,y,w,h=pcall(frame.GetRect,frame)
                if ok and (not canaccessallvalues or canaccessallvalues(x,y,w,h)) and x and w>0 and h>0 then
                    local ratio=frame:GetEffectiveScale()/scale
                    x,y,w,h=x*ratio,y*ratio,w*ratio,h*ratio
                    if x<left+SIZE+2*GAP and x+w>left and y<top and y+h>bottom then
                        if frame==viewport or (w>=width-2*GAP and h>=height-2*GAP) then
                            if depth<3 then collect(frame,depth+1) end
                        else
                            -- OneForAll anchors its button to the lowest shortcut.
                            -- Moving to avoid that button would move it along with us.
                            local readable,_,relativeTo=pcall(frame.GetPoint,frame)
                            if not (readable and (not canaccessallvalues or canaccessallvalues(relativeTo)) and ownButtons[relativeTo]) then
                                intervals[#intervals+1]={top-y-h,top-y}
                            end
                        end
                    end
                end
            end
        end
    end
    collect(map,0)
    table.sort(intervals,function(a,b) return a[1]<b[1] end)
    local offset=GAP
    local function fillUntil(limit)
        while #offsets<count and offset+SIZE+GAP<=limit do
            offsets[#offsets+1]=offset
            offset=offset+SIZE+GAP
        end
    end
    for _,occupied in ipairs(intervals) do
        fillUntil(occupied[1])
        if #offsets==count then return offsets end
        offset=math.max(offset,occupied[2]+GAP)
    end
    fillUntil(height)
    return offsets
end

function ns.InitializeWorldMapJournalButtons(journal,shell,ledger,gathering)
    local map,viewport,layout,zone,drawer
    local ownButtons,active={},{}
    local shortcuts={
        {section="bestiary",name="AzerothFieldbookWorldMapBestiaryButton",setting=journal.GetWorldMapBestiaryButton,
            journal=journal,subject="creature",plural="creatures",entryKey="creatureID"},
        {section="merchants",name="AzerothFieldbookWorldMapMerchantButton",setting=journal.GetWorldMapMerchantButton,
            journal=ledger and ledger.journal,pins=ledger and ledger.mapPins,subject="merchant",plural="contacts",entryKey="contactID"},
        {section="gathering",name="AzerothFieldbookWorldMapGatheringButton",setting=journal.GetWorldMapGatheringButton,
            journal=gathering and gathering.journal,pins=gathering and gathering.mapPins,subject="gathering",plural="resources",entryKey="resourceID"},
    }
    local function enabled(shortcut)
        return not ns.InitializationBlocked and shell:IsSectionEnabled(shortcut.section) and shortcut.setting(journal)
    end
    local function currentZone()
        return ns.CreatureLocations.BrowsedZoneName(map:GetMapID())
    end
    local function showingZone(shortcut,name)
        return shell:IsSectionShown(shortcut.section) and shell.sections[shortcut.section].definition.getFilteredZone()==name
    end
    local function hideTooltip(button)
        if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
    end
    local function openJournal(section,context)
        if not shell:ShowSection(section,context) then return end
        if journal:GetCloseMapOnJournalOpen() then
            HideUIPanel(map)
        else
            shell:GetFrame():Raise()
        end
    end
    -- The optional shortcut and the contact layer have independent switches.
    -- Pins follow the same close-map preference even with the shortcut hidden.
    if ledger and ledger.mapPins then
        ledger.mapPins.onOpenContact=function(id)
            if drawer and drawer.open then drawer:ClearSearchFocus() end
            openJournal("merchants",{contactID=id})
        end
    end
    local function openEntry(shortcut,id)
        -- A deleted or newly excluded entry can still have a row until the next refresh.
        if not enabled(shortcut) then return end
        if shortcut.section=="bestiary" then
            if not journal:GetCreatureName(id) or journal:IsFactionAffiliated(id) then return end
        elseif shortcut.section=="merchants" then
            if not shortcut.journal:Get(id) then return end
        elseif not shortcut.journal.entries[id] then return end
        openJournal(shortcut.section,{[shortcut.entryKey]=id})
    end
    local function tooltip(button)
        local shortcut=ownButtons[button]
        if not zone or not shortcut then return end
        GameTooltip:SetOwner(button,"ANCHOR_RIGHT")
        GameTooltip:SetText("Azeroth Fieldbook • "..shortcut.title)
        local current=drawer and drawer.open and drawer.shortcut==shortcut
        GameTooltip:AddLine(current and "Left-click to close the drawer and clear the overlay."
            or "Left-click to open the "..shortcut.subject.." drawer for "..zone..".",1,0.82,0.35,true)
        if showingZone(shortcut,zone) then
            GameTooltip:AddLine("Already showing "..zone..". Right-click to close Azeroth Fieldbook.",1,1,1,true)
        else
            GameTooltip:AddLine("Right-click to open the "..shortcut.title.." for "..zone..".",1,1,1,true)
        end
        GameTooltip:Show()
    end
    local function setTop(button,offset)
        if offset==button.lastTop then return end
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT",viewport,"TOPLEFT",GAP,-offset)
        button.lastTop=offset
    end
    local function place()
        local offsets=map:IsShown() and freeSlots(map,viewport,ownButtons,math.max(1,#active)) or {}
        for i,button in ipairs(active) do
            local offset=offsets[i]
            if offset then setTop(button,offset) end
            button:SetShown(offset~=nil)
        end
        -- Hidden frames still anchor other addons. Align their bottoms with
        -- the last visible shortcut, or just above the first free slot.
        if offsets[1] then
            local top=#active>0 and offsets[#offsets] or offsets[1]-GAP-SIZE
            for _,shortcut in ipairs(shortcuts) do
                local button=shortcut.button
                if button and not button:IsShown() then setTop(button,top) end
            end
        end
        -- Resolve the drawer after the map and shortcut visibility have settled.
        -- A reopened map can briefly have no zone or no room for the button.
        if not drawer or not (drawer:IsShown() or drawer.suspended) then return end
        local current=drawer.shortcut
        if not enabled(current) then drawer:Close(true)
        elseif not map:IsShown() then drawer:Suspend()
        elseif zone and current.button:IsShown() then
            if drawer.suspended then drawer:Open(current,map:GetMapID(),zone)
            elseif drawer.open then drawer:Refresh(map:GetMapID(),zone) end
        elseif not drawer.suspended then drawer:Close(true) end
    end
    local function refresh()
        if not layout then return end
        zone=map:IsShown() and currentZone() or nil
        active={}
        for _,shortcut in ipairs(shortcuts) do
            local button=shortcut.button
            if button then
                if zone and enabled(shortcut) then active[#active+1]=button else button:Hide() end
            end
        end
        layout:SetShown(#active>0)
        place()
        for _,button in ipairs(active) do
            if button:IsShown() and GameTooltip:IsOwned(button) then tooltip(button) end
        end
    end
    ns.RefreshWorldMapJournalButtons=refresh
    local function createButton(shortcut)
        local button=CreateFrame("Button",shortcut.name,viewport)
        ownButtons[button]=shortcut
        shortcut.button=button
        shortcut.title=shell.sections[shortcut.section].definition.title
        button:SetSize(SIZE,SIZE)
        button:SetFrameStrata("HIGH")
        button:RegisterForClicks("LeftButtonUp","RightButtonUp")
        local icon=button:CreateTexture(nil,"ARTWORK")
        icon:SetSize(21,21)
        icon:SetPoint("CENTER")
        icon:SetTexture(shell.sections[shortcut.section].definition.icon)
        local mask=button:CreateMaskTexture()
        mask:SetAllPoints(icon)
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
        icon:AddMaskTexture(mask)
        local border=button:CreateTexture(nil,"OVERLAY")
        border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
        border:SetPoint("TOPLEFT")
        border:SetSize(51,51)
        button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
        button:SetScript("OnEnter",tooltip)
        button:SetScript("OnLeave",hideTooltip)
        button:SetScript("OnHide",hideTooltip)
        button:SetScript("OnClick",function(_,mouseButton)
            local name=enabled(shortcut) and currentZone()
            if not name then return end
            if mouseButton~="RightButton" then
                if not drawer then
                    drawer=ns.CreateWorldMapJournalDrawer(map,journal,SIZE+2*GAP,openEntry)
                    ownButtons[drawer]=true
                end
                if drawer.open and drawer.shortcut==shortcut then drawer:Close()
                else drawer:Open(shortcut,map:GetMapID(),name) end
                hideTooltip(button)
                return
            end
            hideTooltip(button)
            if showingZone(shortcut,name) then
                shell:Hide()
                return
            end
            openJournal(shortcut.section,{zone=name})
        end)
    end
    local loader=CreateFrame("Frame")
    local function attach()
        map=WorldMapFrame
        if not map or not map.ScrollContainer then return end
        loader:UnregisterEvent("ADDON_LOADED")
        viewport=map.ScrollContainer
        for _,shortcut in ipairs(shortcuts) do
            if shortcut.journal and shell.sections[shortcut.section] then
                createButton(shortcut)
                ns.RegisterSectionVisibilityListener(shortcut.section,refresh)
            end
        end
        -- Other addons may move or toggle a control while this map stays open.
        -- Keep checking even when every slot is occupied, so the button returns.
        layout=CreateFrame("Frame",nil,viewport)
        local elapsed=0
        layout:SetScript("OnUpdate",function(_,dt)
            elapsed=elapsed+dt
            if elapsed>=0.5 then elapsed=0;place() end
        end)
        map:HookScript("OnShow",refresh)
        map:HookScript("OnHide",refresh)
        hooksecurefunc(map,"OnMapChanged",refresh)
        refresh()
    end
    loader:RegisterEvent("ADDON_LOADED")
    loader:SetScript("OnEvent",attach)
    attach()
end
