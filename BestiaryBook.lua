BINDING_NAME_AZEROTHFIELDBOOK_ATLAS_POINT = "Record Atlas survey point"
local addonName, ns = ...
local defaultModelRotation = math.rad(25)
local defaultCameraScale = 1.25
-- PlayerModel has no projected bounds. Use the verified model file so
-- variants sharing a mesh get the same framing, even for live units.
local centaurModels = {
    [123170]=true, -- Centaur
    [123171]=true, -- CentaurCaster
    [123182]=true, -- CentaurKhan
    [123194]=true, -- CentaurWarrior
}
local function frameVerifiedModel(model,file)
    local scale=centaurModels[file] and 1.8 or defaultCameraScale
    if model.afbCameraScale~=scale then
        model.afbCameraScale=scale
        model:SetCamDistanceScale(scale)
        if model.RefreshCamera then model:RefreshCamera() end
    end
    model:SetRotation(model.afbRotation or defaultModelRotation)
end
local function textFont(base) return ns.TextSize and ns.TextSize:Font(base) or base end
-- Keep the copper circle at the calibrated elite position for every rank.
local portraitHeaderX=314-(24+(-15*48/58-10-24)*1.20)
BINDING_HEADER_AZEROTHFIELDBOOK = "Azeroth Fieldbook"
BINDING_NAME_CLASSICBESTIARY_BOOK = "Toggle Azeroth Fieldbook"
BINDING_NAME_CLASSICBESTIARY_MOUSEOVER_BOOK = "Open Azeroth Fieldbook at mouseover"
BINDING_NAME_CLASSICBESTIARY_NEXT_ENTRY = "Next Bestiary entry"
BINDING_NAME_CLASSICBESTIARY_PREVIOUS_ENTRY = "Previous Bestiary entry"
BINDING_NAME_AZEROTHFIELDBOOK_NEXT_PAGE = "Next Page"
BINDING_NAME_AZEROTHFIELDBOOK_PREVIOUS_PAGE = "Previous Page"
local effectGroups = {
    { "Control", { "Stun", "Root/Immobilize", "Slow/Snare", "Daze", "Fear", "Horror", "Disorient", "Sleep/Incapacitate", "Polymorph/Transform", "Charm/Possession", "Banish", "Knockback/Pull", "Disarm", "Silence" } },
    { "Combat", { "Interrupt", "School Lockout", "Damage over Time", "Heal", "Heal over Time", "Shield/Absorb", "Damage Reduction", "Damage Vulnerability", "Enrage", "Immunity/Invulnerability" } },
    { "Dispel type", { "Magic", "Curse", "Disease", "Poison" } },
}
local function behaviourText(entry,name)
    return entry.behaviourSources and entry.behaviourSources[name] and ("|cff80d0ff"..name.." [A]|r") or name
end

local function readableNumber(value)
    return not (issecretvalue and issecretvalue(value)) and type(value)=="number"
        and value==value and value>-math.huge and value<math.huge
end
function ns.BestiaryPlayerLevel()
    local api=type(UnitEffectiveLevel)=="function" and UnitEffectiveLevel or UnitLevel
    if type(api)~="function" then return end
    local ok,level=pcall(api,"player")
    if ok and readableNumber(level) then return level end
end
local function colorText(text,color)
    if (issecretvalue and issecretvalue(color)) or type(color)~="table" then return text end
    local r,g,b=color.r,color.g,color.b
    for _,value in ipairs({r,g,b}) do
        if not readableNumber(value) or value<0 or value>1 then return text end
    end
    if r==nil or g==nil or b==nil then return text end
    return string.format("|cff%02x%02x%02x%s|r",math.floor(r*255+0.5),math.floor(g*255+0.5),math.floor(b*255+0.5),text)
end
local function difficultyLevelText(level)
    local text=tostring(level)
    local api=GetCreatureDifficultyColor or (DifficultyUtil and DifficultyUtil.GetCreatureDifficultyColor)
    if type(api)~="function" then return text end
    -- Delegate thresholds (including the player's trivial range) to Blizzard.
    local ok,color=pcall(api,level)
    return ok and colorText(text,color) or text
end
function ns.BestiaryLevelRangeText(basic)
    if not basic.levelMin then return "|TInterface\\TargetingFrame\\UI-TargetingFrame-Skull:18:18:0:2|t" end
    local text=difficultyLevelText(basic.levelMin)
    if basic.levelMax and basic.levelMax~=basic.levelMin then
        text=text.."-"..difficultyLevelText(basic.levelMax)
    end
    return text
end
local function zoneLevelText(entry,zone)
    local low,high=ns.BestiaryZoneLevelRange(entry,zone)
    if not low then return "?" end
    return ns.BestiaryLevelRangeText({levelMin=low,levelMax=high})
end
-- Blizzard_Minimap/Mainline/Minimap.lua: Minimap_Update's zone-name palette.
local territoryColors={friendly={r=0.1,g=1,b=0.1},hostile={r=1,g=0.1,b=0.1},
    arena={r=1,g=0.1,b=0.1},contested={r=1,g=0.7,b=0},sanctuary={r=0.41,g=0.8,b=0.94}}

-- Pack complete property groups before letting the font wrap an oversized
-- group. Each returned paragraph gets its own hanging-indent FontString.
function ns.GroupPropertyLines(groups,width,measure)
    local lines,current={},nil
    for _,group in ipairs(groups) do
        local combined=current and (current .. "  •  " .. group) or group
        if current and measure(combined)>width then
            lines[#lines+1]=current
            current=group
        else current=combined end
        if measure(current)>width then
            lines[#lines+1]=current
            current=nil
        end
    end
    if current then lines[#lines+1]=current end
    return lines
end

local rankIconAtlases = {
    Elite = "nameplates-icon-elite-gold",
    Rare = "nameplates-icon-elite-silver",
    ["Rare Elite"] = "nameplates-icon-elite-silver",
}

function ns.AddBestiaryRowIcons(row,journal)
    row.factionIcon=row:CreateTexture(nil,"OVERLAY")
    row.factionIcon:SetSize(16,16)
    row.rankIcon=row:CreateTexture(nil,"OVERLAY")
    row.rankIcon:SetSize(16,16)
    row.rankIcon:Hide()

    -- Pack from the right, leaving any existing reward or skull in its slot.
    function row:LayoutCreatureIcons(id,inset)
        local faction=journal:GetFactionAffiliation(id)
        local hasFaction=faction=="Alliance" or faction=="Horde"
        self.factionIcon:SetShown(hasFaction)
        if hasFaction then
            self.factionIcon:SetTexture("Interface\\PVPFrame\\PVP-Currency-"..faction)
            self.factionIcon:SetPoint("RIGHT",self,"RIGHT",-inset,0)
            inset=inset+19
        end
        local entry=journal.entries[id]
        local atlas=rankIconAtlases[entry and entry.rank]
        self.rankIcon:SetShown(atlas~=nil)
        if atlas then
            if self.rankAtlas~=atlas then
                self.rankIcon:SetAtlas(atlas)
                self.rankAtlas=atlas
            end
            self.rankIcon:SetPoint("RIGHT",self,"RIGHT",-inset,0)
            inset=inset+19
        end
        return inset
    end
end

local function createKillReward(parent,crownOffset)
    crownOffset=crownOffset or 2
    local reward=CreateFrame("Frame",nil,parent)
    reward:SetSize(14,14);reward:EnableMouse(false)
    reward.parts,reward.crownParts={},{}
    local function artwork(name,parts)
        local texture=reward:CreateTexture(nil,"ARTWORK")
        texture:SetAllPoints(reward)
        texture:SetTexture("Interface\\AddOns\\AzerothFieldbook\\Artwork\\" .. name)
        texture:SetVertexColor(1,0.82,0.14,1)
        local shadow=reward:CreateTexture(nil,"BACKGROUND")
        shadow:SetTexture("Interface\\AddOns\\AzerothFieldbook\\Artwork\\" .. name)
        shadow:SetPoint("TOPLEFT",texture,"TOPLEFT",1,-1)
        shadow:SetPoint("BOTTOMRIGHT",texture,"BOTTOMRIGHT",1,-1)
        shadow:SetVertexColor(0,0,0,0.7)
        texture.shadow=shadow
        parts[1]=texture
    end
    artwork("RewardStar.png",reward.parts)
    artwork("RewardCrown.png",reward.crownParts)
    reward.crownParts[1]:ClearAllPoints()
    reward.crownParts[1]:SetPoint("TOPLEFT",reward,"TOPLEFT",0,crownOffset)
    reward.crownParts[1]:SetPoint("BOTTOMRIGHT",reward,"BOTTOMRIGHT",0,crownOffset)
    function reward:SetReward(star)
        self:SetShown(star~=nil)
        for _,part in ipairs(self.parts) do
            part:SetShown(star~="crown")
            part.shadow:SetShown(star~="crown")
            if star=="gold" then part:SetVertexColor(1,0.82,0.14,1)
            else part:SetVertexColor(0.78,0.82,0.88,1) end
        end
        for _,part in ipairs(self.crownParts) do
            part:SetShown(star=="crown")
            part.shadow:SetShown(star=="crown")
        end
    end
    reward:SetReward(nil)
    return reward
end

local function addNameScroller(row,heading)
    local viewport=CreateFrame("ScrollFrame",nil,row)
    viewport:SetPoint("TOPLEFT",28,0);viewport:SetSize(140,28);viewport:EnableMouse(false)
    local body=CreateFrame("Frame",nil,viewport)
    body:SetSize(140,28);body:EnableMouse(false);viewport:SetScrollChild(body)
    local text=body:CreateFontString(nil,"OVERLAY",textFont("GameFontHighlight"))
    text:SetPoint("TOPLEFT",0,-6);text:SetJustifyH("LEFT");text:SetWordWrap(false)
    text:SetShadowColor(0.05,0.05,0.05)
    text:SetShadowOffset(1,-1)
    if heading then
        text:SetShadowColor(0,0,0,0.85);text:SetShadowOffset(1,-1)
        viewport:ClearAllPoints();viewport:SetAllPoints(row)
        text:ClearAllPoints();text:SetPoint("TOPLEFT",0,0)
        text:SetFontObject(textFont("GameFontNormalLarge"))
        local path,size,flags=row.text:GetFont()
        if path then text:SetFont(path,size,flags) end
    end
    row.nameViewport,row.scrollingName=viewport,text
    function row:StopNameScroll()
        self:SetScript("OnUpdate",nil)
        viewport:SetHorizontalScroll(0);viewport:Hide();self.text:Show()
    end
    row:SetScript("OnEnter",function(self)
        local width=self.text:GetUnboundedStringWidth()
        if type(width)~="number" then width=self.text:GetStringWidth() end
        local visible=self.text:GetWidth()
        if not self.id or type(width)~="number" or width<=visible then return end
        width=math.ceil(width)+1
        viewport:SetWidth(visible);body:SetWidth(width);text:SetWidth(width)
        if heading then body:SetHeight(self:GetHeight()) end
        text:SetText(self.text:GetText());text:SetTextColor(self.text:GetTextColor())
        -- Alpha gradients suppress native font shadows. Let the viewport clip
        -- the scrolling text so its shadow survives throughout the hover.
        self.text:Hide();viewport:Show();viewport:SetHorizontalScroll(0)
        local elapsed,distance=0,width-visible
        local travel=distance/24 -- Gentle movement in UI pixels per second.
        self:SetScript("OnUpdate",function(_,dt)
            if heading and self.text:GetWidth()~=visible then self:StopNameScroll();return end
            elapsed=(elapsed+dt)%(travel*2+2)
            local position
            if elapsed<0.8 then position=0
            elseif elapsed<0.8+travel then position=(elapsed-0.8)*24
            elseif elapsed<2+travel then position=distance
            else position=distance-(elapsed-2-travel)*24 end
            viewport:SetHorizontalScroll(position)
        end)
    end)
    row:SetScript("OnLeave",function(self) self:StopNameScroll() end)
    row:SetScript("OnHide",function(self) self:StopNameScroll() end)
    row:StopNameScroll()
end

local function canLinkSpells()
    local ok,combat=pcall(InCombatLockdown)
    return ok and not (issecretvalue and issecretvalue(combat)) and combat==false
end

local function setupSpellLookup(book,journal,message,save)
    local ui,editor,input=ns.FieldbookUI,book.abilityEditor,book.spellLink
    local picker=CreateFrame("Frame",nil,editor,"BackdropTemplate")
    picker:SetSize(480,207)
    picker:SetPoint("BOTTOMLEFT",input,"TOPLEFT",-4,5)
    picker:SetFrameStrata("DIALOG")
    picker:SetBackdrop({bgFile="Interface\\Tooltips\\UI-Tooltip-Background",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize=12,insets={left=2,right=2,top=2,bottom=2}})
    picker:SetBackdropColor(0.07,0.05,0.03,1)
    picker:EnableMouse(true)
    picker:Hide()
    book.spellPicker=picker
    picker.heading=ui.Label(picker,"",12,-10,405,"GameFontNormal")
    ui.Close(picker)
    local matches,page,search,filledName,resolvedReference
    local pageSize=6
    local function cancel()
        editor:SetScript("OnUpdate",nil)
        if search or matches then message("") end
        search,matches,resolvedReference=nil,nil,nil
        picker:Hide()
    end
    local function selectSpell(reference)
        local spellID,name,err=journal:ResolveSpell(reference)
        if not spellID then message(err or "Enter a spell name, ID, or link."); return end
        local link
        if C_Spell and type(C_Spell.GetSpellLink)=="function" then
            local ok,value=pcall(C_Spell.GetSpellLink,spellID)
            if ok and not (issecretvalue and issecretvalue(value)) and type(value)=="string"
                and tonumber(value:match("|Hspell:(%d+)[:|]"))==spellID then link=value end
        end
        input:SetText(link or tostring(spellID))
        if book.manualName:GetText()=="" or book.manualName:GetText()==filledName then
            book.manualName:SetText(name)
            filledName=name
        end
        resolvedReference=input:GetText()
        message(name.." (ID "..spellID.."). Click Confirm to save.")
        return true
    end
    local function showPage(nextPage)
        page=nextPage
        local first=(page-1)*pageSize+1
        local last=math.min(first+pageSize-1,#matches)
        picker.heading:SetText("Choose a spell  ("..first.."–"..last.." of "..#matches..")")
        for i,row in ipairs(picker.rows) do
            local match=matches[first+i-1]
            row.spellID=match and match.id
            if match then
                local rank
                if C_Spell and type(C_Spell.GetSpellSubtext)=="function" then
                    local ok,value=pcall(C_Spell.GetSpellSubtext,match.id)
                    if ok and not (issecretvalue and issecretvalue(value)) and type(value)=="string" and value~="" then rank=value end
                end
                row:SetText(match.name..(rank and (" • "..rank) or "").."  (ID "..match.id..")")
            end
            row:SetShown(match~=nil)
        end
        picker.prev:SetEnabled(first>1)
        picker.next:SetEnabled(last<#matches)
        picker:Show()
    end
    picker.rows={}
    for i=1,pageSize do
        local row=ui.Button(picker,"",10,-30-(i-1)*24,460,function(self)
            local id=self.spellID
            cancel()
            selectSpell(tostring(id))
        end)
        row:SetScript("OnEnter",function(self)
            if self.spellID and GameTooltip then
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
                if pcall(GameTooltip.SetSpellByID,GameTooltip,self.spellID) then GameTooltip:Show() end
            end
        end)
        row:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        picker.rows[i]=row
    end
    picker.prev=ui.Button(picker,"Previous matches",10,-176,136,function() showPage(page-1) end)
    picker.next=ui.Button(picker,"Next matches",334,-176,136,function() showPage(page+1) end)
    picker.closeButton:SetScript("OnClick",cancel)
    ui.DismissOnOutsideClick(picker,input)
    picker:HookScript("OnHide",function() matches=nil end)
    editor:HookScript("OnHide",cancel)
    editor:RegisterEvent("PLAYER_REGEN_DISABLED")
    editor:SetScript("OnEvent",function()
        if search or matches then cancel();message("Spell linking is available outside combat.") end
    end)
    local suggestedReference
    input:HookScript("OnTextChanged",function(self,userInput)
        local text=self:GetText()
        if userInput or text~=suggestedReference then suggestedReference=nil end
        -- The spell link written by selectSpell can report a text change after resolution.
        if text~=resolvedReference then cancel() end
    end)
    input:HookScript("OnEscapePressed",cancel)
    book.manualName:HookScript("OnTextChanged",function() filledName=nil end)

    function book.PrepareObservedSpell(spellID)
        cancel()
        -- The shortcut may replace its own suggestion, including a resolved
        -- link. Keep references and names the player edited themselves.
        local previous=input:GetText()
        local reference=not (issecretvalue and issecretvalue(spellID)) and type(spellID)=="number" and tostring(spellID) or nil
        if previous=="" or previous==suggestedReference then
            if filledName and book.manualName:GetText()==filledName then book.manualName:SetText("") end
            suggestedReference=reference
            input:SetText(reference or "")
        end
        if not reference then
            input:SetFocus()
            input:HighlightText()
            message("Type the displayed spell ID here. You can resolve it outside combat.")
        elseif input:GetText()~=reference then
            message("Draft kept. Clear the spell field and click again to use ID "..reference..".")
        else
            input:ClearFocus()
            if not canLinkSpells() then
                message("Spell ID filled in. Use Resolve outside combat.")
            elseif selectSpell(reference) then
                suggestedReference=resolvedReference
            end
        end
    end

    local function resolve(confirm)
        cancel()
        local reference=input:GetText()
        local err
        search,err=journal:SearchSpellNames(reference)
        if err then message(err); return end
        if not search then
            if confirm then save() else selectSpell(reference) end
            return
        end
        message("Searching spell names…")
        editor:SetScript("OnUpdate",function()
            local found,problem=search()
            if not found and not problem then return end
            cancel()
            if problem then message(problem)
            elseif #found==0 then message("No readable spell matches. Try a shorter name, an ID, or a spell link.")
            elseif #found==1 then
                if selectSpell(tostring(found[1].id)) and confirm then save() end
            else
                matches=found
                showPage(1)
            end
        end)
    end
    input:SetScript("OnEnterPressed",function(self)
        resolve(resolvedReference~=nil and self:GetText()==resolvedReference)
    end)
    book.resolveButton=ui.Button(editor,"Resolve",640,-656,92,function() resolve(false) end)
    book.confirmAbilityButton=ui.Button(editor,"Confirm",740,-656,82,function() resolve(true) end)
end

local function itemInfoField(info,index)
    local value=info[index]
    if info[1] and not (issecretvalue and issecretvalue(value)) then return value end
end
local function readLootItem(id)
    local getInfo=C_Item and C_Item.GetItemInfo or GetItemInfo
    local info=type(getInfo)=="function" and {pcall(getInfo,id)} or {}
    local name=itemInfoField(info,2)
    local quality=itemInfoField(info,4)
    return {
        text=itemInfoField(info,3) or name or ("Item "..id),
        sortName=type(name)=="string" and name~="" and name:lower() or nil,
        icon=itemInfoField(info,11) or "Interface\\Icons\\INV_Misc_QuestionMark",
        quality=type(quality)=="number" and quality>=0 and quality<=5 and quality or -1,
        -- The Quest item class can identify older drops for display only.
        questItem=itemInfoField(info,13)==12,
    }
end

local lootFields=ns.BestiaryLootFields
local lootSections={
    loot={order=1},
    questItems={order=2,title="Quest items"},
    skinningLoot={order=3,title="Skinning"},
    pickpocketLoot={order=4,title="Pickpocketing"},
}
local lootSources={
    loot={title="Loot",noun="corpse",empty="No item drops observed yet.",
        hint="This is the share of observed corpses that held this item. Corpses with only coins count too."},
    pickpocketLoot={title="Pickpocket Loot",noun="pick",empty="No pickpocket items observed yet.",
        hint="This is the share of successful picks that yielded this item. Empty picks count too."},
    skinningLoot={title="Skinning",noun="skin",empty="No skinning items observed yet.",
        hint="This is the share of skinned corpses that yielded this item. Each observed skin counts once."},
}
local function lootField(book)
    return book.pickpocketMode==true and "pickpocketLoot" or book.skinningMode==true and "skinningLoot" or "loot"
end
local lootSamples=ns.BestiaryLootSamples
local function lootSortValue(field,id,item,info,loot)
    if field=="rarity" then return info.quality>=0 and info.quality or nil end
    if field=="name" then return info.sortName end
    if field=="count" then return item.quantity end
    if field=="chance" then
        local samples=lootSamples(loot,id)
        return item.drops/math.max(1,samples)
    end
    return id
end

-- The portrait and drops share one fixed row. Tabs sit between that row and
-- the data area, which ends above the collapsed editor / Combat Log footer.
local portraitTop,portraitHeight=133,210
local tabTop=portraitTop+portraitHeight+8
local dataTop=tabTop+35
local abilityTop=dataTop+18

function ns.CreateBestiaryBook(journal,shell)
    shell=shell or ns.CreateFieldbookShell({getBrightness=function() return journal:GetBackgroundBrightness() end, getDarkMode=function() return journal:GetDarkMode() end})
    local ui=ns.FieldbookUI
    local label,button,cornerClose,edit=ui.Label,ui.Button,ui.Close,ui.Edit
    local book,selected,offset=nil,nil,0
    local creaturePageSize = 18
    local creatureRows, creatureRowsRevision, creatureCount = {}, nil, 0
    local function hideLootMenus()
        book.lootFilterMenu:Hide()
        book.lootSortMenu:Hide()
    end
    local creatureNotes = ns.CreateCreatureNotesWindow and ns.CreateCreatureNotesWindow(journal,shell)
    local creatureLocations = ns.CreateCreatureLocationsWindow and ns.CreateCreatureLocationsWindow(journal,
        function() return book.dataArea,book,dataTop-portraitTop end,
        function(expanded)
            if expanded then hideLootMenus() end
            book.model:EnableMouse(not expanded)
            book.detail:SetShown(not expanded and journal.entries[selected]~=nil)
        end)
    local sharingWindow = journal.sharing and ns.CreateSharingWindow and ns.CreateSharingWindow(journal,journal.sharing,function() return shell:GetFrame() end)
    local function basicInfo(id) return journal.GetBasicInfo and journal:GetBasicInfo(id) or journal.entries[id] end
    local noteOffset, refreshDamageNotes = 0, nil
    local category, initial, reviewOnly = nil, nil, false
    local indexOpen = false
    local locationFilters, rankFilters = {}, {}
    local browsedZone
    local function getFilteredZone()
        local zone=next(locationFilters)
        if zone and not next(locationFilters,zone) then return zone end
    end
    local lootSearch = {names={}, queue={}, head=1, query=""}
    local lootPanel = {items={},rowCount=0}
    local typeOrder = ns.BestiaryFilterTypes
    local magicSchools = {
        { name="Arcane", color="d884ff" }, { name="Fire", color="ff7043" },
        { name="Frost", color="69ccf0" }, { name="Holy", color="fff09a" },
        { name="Nature", color="72d65b" }, { name="Shadow", color="b79cff" },
    }
    local behaviourOrder = { "Melee", "Ranged", "Caster", "Flees at low health", "Calls allies", "Patrols", "Summons", "Heals", "Enrages", "Stealths", "Interrupts" }
    local ink = { 0.75, 0.8, 0.8 }
    local function canEdit(entry)
        return entry and entry.personalEncountered==true and not entry.confirmed or false
    end
    local function layoutSummary(status,combat)
        local y=0
        local function section(groups,rows,fontObject)
            book.summaryMeasure:SetFontObject(textFont(fontObject))
            local lines=ns.GroupPropertyLines(groups,524,function(text)
                book.summaryMeasure:SetText(text)
                return book.summaryMeasure:GetStringWidth()
            end)
            for i,text in ipairs(lines) do
                local row=rows[i]
                if not row then
                    row=label(book.summaryArea,"",0,0,524,fontObject)
                    row:SetWordWrap(true); row:SetIndentedWordWrap(true)
                    row:SetJustifyV("TOP")
                    rows[i]=row
                end
                row:ClearAllPoints(); row:SetPoint("TOPLEFT",6,-y)
                row:SetText(text); row:Show()
                y=y+row:GetStringHeight()+2
            end
            for i=#lines+1,#rows do rows[i]:SetText(""); rows[i]:Hide() end
        end
        section(status,book.summaryBasicRows,"GameFontHighlight")
        if #combat>0 then y=y+2 end
        section(combat,book.summaryCombatRows,"GameFontHighlightSmall")
        local height=math.max(16,y)
        book.summaryArea:SetHeight(height)
        -- All summary text stays visible. Grow the book and move the content
        -- below it together, preserving panel sizes and space for the footer.
        local extra=math.max(0,92+height+5-portraitTop)
        book.detail:ClearAllPoints(); book.detail:SetPoint("TOPLEFT",0,-extra)
        shell:SetSectionSize("bestiary",960,740+extra)
    end
    local filterFonts={}
    local function filterFont(base)
        if not filterFonts[base] then
            local name="AzerothFieldbookFilter"..base
            local font=CreateFont(name)
            font:CopyFontObject(_G[base])
            local path,size,flags=font:GetFont()
            if path and size then font:SetFont(path,math.max(1,size-1),flags) end
            filterFonts[base]=name
        end
        return filterFonts[base]
    end
    local function styleSelection(control,keepGoldText,borderOnly)
        if not borderOnly then
            control:SetHighlightTexture("")
            control:SetDisabledFontObject(textFont(filterFont("GameFontDisable")))
        end
        -- Crop the native bevel only; the red face is never tinted or brightened.
        local borders={}
        local function border(source,l,r,t,b,x1,y1,x2,y2)
            for layer=0,1 do
                local piece=control:CreateTexture(nil,"BORDER",nil,layer)
                piece:SetPoint("TOPLEFT",source,"TOPLEFT",x1,y1)
                piece:SetPoint("BOTTOMRIGHT",source,"BOTTOMRIGHT",x2,y2)
                piece:SetTexCoord(l,r,t,b)
                piece:SetVertexColor(1,1,0)
                piece:SetBlendMode(layer==0 and "BLEND" or "ADD")
                borders[#borders+1]={texture=piece,source=source}
            end
        end
        local function refreshBorder()
            for _,part in ipairs(borders) do
                part.texture:SetTexture(part.source:GetTexture())
                part.texture:SetShown(control.afbSelected and control:IsEnabled())
            end
        end
        -- UIPanelButtonTemplate uses a 128x32 texture with an 80x22 button,
        -- split into 12px end caps and a stretching middle. Its outer 4px
        -- contain the bevel; copying those pixels preserves the native shape.
        local function createBorder()
            local height=control:GetHeight()
            local edge=height*4/22
            for _,slice in ipairs({{"Left",0,12},{"Middle",12,68},{"Right",68,80}}) do
                local source=control[slice[1]]
                if source and type(source)~="function" then
                    border(source,slice[2]/128,slice[3]/128,0,4/32,0,0,0,height-edge)
                    border(source,slice[2]/128,slice[3]/128,18/32,22/32,0,-height+edge,0,0)
                    if slice[1]=="Left" then
                        border(source,0,4/128,4/32,18/32,0,-edge,-8,edge)
                    elseif slice[1]=="Right" then
                        border(source,76/128,80/128,4/32,18/32,8,-edge,0,edge)
                    end
                end
            end
        end
        control.SetSelected=function(self,selected)
            if not borderOnly then
                local font=filterFont((selected or keepGoldText) and "GameFontNormal" or "GameFontDisable")
                self:SetNormalFontObject(textFont(font))
                self:SetHighlightFontObject(textFont(font))
            end
            self.afbSelected=selected
            if selected and #borders==0 then createBorder() end
            refreshBorder()
        end
        for _,event in ipairs({"OnMouseDown","OnMouseUp","OnEnable","OnDisable","OnShow"}) do
            control:HookScript(event,refreshBorder)
        end
        control:SetSelected(false)
    end
    local function setPortrait(setter,value)
        -- A native portrait setter can return without replacing its texture.
        -- Clear first so a failed request cannot reveal the outgoing portrait.
        book.portrait:SetTexture(nil)
        book.portrait:Hide();book.portraitUnknown:Show()
        local ok=pcall(setter,book.portrait,value)
        local readable,texture=pcall(book.portrait.GetTexture,book.portrait)
        if ok and readable and not (issecretvalue and issecretvalue(texture)) and texture then
            book.portrait:Show();book.portraitUnknown:Hide()
            return true
        end
    end
    local function modelProbe(method,...)
        local probe=ns.BestiaryModelProbe
        if probe and probe.enabled and type(probe[method])=="function" then
            pcall(probe[method],probe,...)
        end
    end
    local function modelValue(model,method)
        if type(model[method])~="function" then return nil,false end
        local ok,value=pcall(model[method],model)
        if not ok or (issecretvalue and issecretvalue(value)) then return nil,false end
        return value,true
    end
    local function modelEligible(id)
        local entry=id and journal.entries[id]
        return not ns.InitializationBlocked and book.modelEntryID==id and book.modelPersonal
            and entry and entry.personalEncountered==true
    end
    local function modelGUID(unit)
        if type(UnitGUID)~="function" then return end
        local ok,guid=pcall(UnitGUID,unit)
        if ok and not (issecretvalue and issecretvalue(guid)) and type(guid)=="string" then return guid end
    end
    local function modelSource(method,value)
        return {id=book.modelEntryID,generation=book.modelGeneration,method=method,value=value,
            guid=method=="SetUnit" and modelGUID(value) or nil}
    end
    local function sourceCurrent(source)
        return source and source.generation==book.modelGeneration and modelEligible(source.id)
            and (source.method~="SetUnit" or (source.guid and journal:MatchesModelUnit(source.value,source.id)
                and modelGUID(source.value)==source.guid))
    end
    -- Forever 71139: aura 1291644 -> visual 180806 -> active kit 262931
    -- -> model attachment 615819 -> effect 51387 -> model file 967563.
    local function revealEffectModel(source)
        if not source or source.method~="SetModel" or not sourceCurrent(source)
            or modelValue(book.model,"GetModelFileID")~=source.value then return false end
        book.modelPending=false
        frameVerifiedModel(book.model,source.value)
        book.model:SetAlpha(1)
        return true
    end
    local function clearModel()
        if book.modelAnimations then book.modelAnimations:Reset() end
        -- ClearModel itself can synchronously notify an outgoing scene.
        local previous=book.modelCall
        book.modelCall={phase="clear"}
        local ok=pcall(book.model.ClearModel,book.model)
        book.modelCall=previous
        return ok
    end
    local function callModel(source,verify)
        if not sourceCurrent(source) then return false end
        local model=book.model
        local call={phase="clear",source=source}
        book.modelCall=call
        local cleared=true
        if verify then
            if book.modelAnimations then book.modelAnimations:Reset() end
            model:SetAlpha(0)
            local ok=pcall(model.ClearModel,model)
            local file,readable=modelValue(model,"GetModelFileID")
            cleared=ok and readable and (file==nil or file==0)
        end
        call.phase="setter"
        local ok,result=pcall(model[source.method],model,source.value)
        book.modelCall=nil
        local accepted=ok and not (issecretvalue and issecretvalue(result)) and result~=false
        local current=sourceCurrent(source)
        if verify and cleared and accepted and current and call.loaded then
            local display,displayOK=modelValue(model,"GetDisplayInfo")
            local file,fileOK=modelValue(model,"GetModelFileID")
            -- A delayed callback has no identity. Only the fresh setter's
            -- synchronous completion may reveal the scene, after it returns.
            -- Live SetUnit can legitimately expose display 0 (Forever 70245).
            if fileOK and type(file)=="number" and file>0 and file==call.file
                and displayOK and type(display)=="number" and display==call.display
                and (display>0 or (source.method=="SetUnit" and display==0)) then
                book.modelPending=false;book.modelWakeBudget=true
                frameVerifiedModel(model,file)
                if source.method=="SetUnit" then
                    if type(SetPortraitTexture)=="function" then setPortrait(SetPortraitTexture,source.value) end
                elseif type(SetPortraitTextureFromCreatureDisplayID)=="function" then
                    setPortrait(SetPortraitTextureFromCreatureDisplayID,display)
                end
                model:SetAlpha(1);book.modelCaption:SetText("")
            end
        end
        return accepted and current,call.loaded==true
    end
    local function verifyModel(source)
        if not modelEligible(book.modelEntryID) then return end
        if not sourceCurrent(source) then source=modelSource("SetCreature",book.modelEntryID) end
        book.modelWanted=source
        book.modelWakeBudget=false
        callModel(source,true)
    end
    local function requestModel()
        if not book.modelPending or not modelEligible(book.modelEntryID) then return end
        book.modelAttempts=book.modelAttempts+1
        book.modelRetryElapsed=0;book.modelWakeBudget=true
        local generation=book.modelGeneration
        local function request(source)
            book.modelWanted=source
            -- Prime/retry without clearing so an outstanding slow load survives.
            local accepted,synchronous=callModel(source,false)
            modelProbe("Request",book,source.method,source.value)
            if accepted and synchronous and sourceCurrent(source) then verifyModel(source) end
            return accepted
        end
        if book.modelEntryID==264149 then
            local source=modelSource("SetModel",967563)
            book.modelWanted=source
            if callModel(source,false) then revealEffectModel(source) end
            return
        end
        if book.modelAttempts%4~=0 and type(book.model.SetUnit)=="function" then
            local first=book.modelPreferredUnit or "target"
            for _,unit in ipairs({first,first=="target" and "mouseover" or "target"}) do
                if journal:MatchesModelUnit(unit,book.modelEntryID) and request(modelSource("SetUnit",unit)) then return end
                if generation~=book.modelGeneration then return end
            end
        end
        request(modelSource("SetCreature",book.modelEntryID))
    end

    local function safeModel(id)
        local entry=id and journal.entries[id]
        local personal=entry and entry.personalEncountered==true or false
        book.modelGeneration=(book.modelGeneration or 0)+1
        book.modelWanted=nil;book.modelWakeBudget=false
        book.modelEntryID,book.modelPersonal=id,personal
        modelProbe("Select",book,id,personal)
        book.modelPending=false
        book.portraitFrame:SetShown(entry~=nil)
        book.portrait:SetTexture(nil)
        book.portrait:Hide();book.portraitUnknown:Show()
        if personal and type(SetPortraitTexture)=="function" then
            local first=book.modelPreferredUnit or "target"
            for _,unit in ipairs({first,first=="target" and "mouseover" or "target"}) do
                if journal:MatchesModelUnit(unit,id) and setPortrait(SetPortraitTexture,unit) then
                    break
                end
            end
        end
        -- Keep the frame shown for asynchronous loading, but conceal any old
        -- rendered appearance until the replacement reports it has loaded.
        book.model:SetAlpha(0)
        book.model:Hide()
        clearModel()
        book.model.afbEntryID=id -- Diagnostic selection label; never callback ownership.
        book.model:SetRotation(defaultModelRotation);book.model.afbRotation=defaultModelRotation
        book.modelUnknown:SetShown(entry~=nil and not personal)
        if entry and not personal then
            book.modelCaption:SetText("")
            return
        end
        book.modelCaption:SetText("")
        if not entry then return end
        if id==264149 and not book.portrait:IsShown() and type(SetPortraitTextureFromCreatureDisplayID)=="function" then
            setPortrait(SetPortraitTextureFromCreatureDisplayID,149973)
        end
        -- Query appearance only for an already encountered NPC. Never scan IDs.
        book.model:Show()
        book.modelPending=true
        book.modelAttempts=0
        requestModel()
    end
    local encounterHints={}
    local function queueLootSearchName(itemID)
        lootSearch.names[itemID] = true
        lootSearch.queue[#lootSearch.queue+1] = itemID
    end
    local function cachedLootSearchName(_, itemID)
        local name = lootSearch.names[itemID]
        if name == nil then queueLootSearchName(itemID) end
        if type(name) == "string" then return name end
    end
    local function showsLoot(source)
        return lootPanel.combined or source==lootField(book)
    end
    local function onLootChanged(id,source,newItems)
        if id==selected then
            lootPanel.dirty=true
            if showsLoot(source) then
                local field=journal:GetLootSort()
                if newItems or (lootPanel.rowCount>1 and (field=="count" or field=="chance")) then
                    lootPanel.layoutDirty=true
                end
            end
        end
        if not newItems or lootSearch.query=="" or (source=="pickpocketLoot" and not journal:GetCombinedLoot()) then return end
        for _,itemID in ipairs(newItems) do
            local name=cachedLootSearchName(journal,itemID)
            if name and name:find(lootSearch.query,1,true) then lootSearch.dirty=true end
        end
    end
    local function loadLootSearchNames()
        local queue, head, query = lootSearch.queue, lootSearch.head, lootSearch.query
        if query == "" or head > #queue then return end
        -- A cold search can touch hundreds of distinct item IDs. Budget native
        -- lookups across frames, including when the client cache is already warm.
        local clock = type(debugprofilestop) == "function" and debugprofilestop
        local deadline = clock and clock() + 1
        local last = math.min(head+31, #queue)
        while head <= last do
            local itemID = queue[head]
            head = head+1
            -- True means queued. False waits for a successful item-info event.
            if lootSearch.names[itemID] == true then
                lootSearch.names[itemID] = false
                local name = journal:GetLootSearchName(itemID)
                if name then
                    lootSearch.names[itemID] = name
                    if name:find(query, 1, true) then lootSearch.dirty = true end
                end
            end
            if deadline and clock() >= deadline then break end
        end
        if head > #queue then
            lootSearch.queue, lootSearch.head = {}, 1
        else
            lootSearch.head = head
        end
    end
    local refresh
    local rumoursWindow = ns.CreateRumoursWindow and ns.CreateRumoursWindow(journal,function()
        if book then refresh() end
        if sharingWindow then sharingWindow:Refresh() end
    end,function()
        return shell:GetFrame(), creatureNotes and creatureNotes:GetFrame()
    end,function() return book and book.lootBorder end)
    local function message(text) book.message:SetText(text or "") end
    local function effectsText(effects)
        local names={}
        for name,enabled in pairs(effects or {}) do if enabled then names[#names+1]=name end end
        table.sort(names)
        return #names>0 and table.concat(names,", ") or nil
    end
    local function effectButtonText(effects)
        local count=0
        for _,enabled in pairs(effects or {}) do if enabled then count=count+1 end end
        return count>0 and ("Effects ("..count..")") or "Choose effects"
    end
    local function setSelection(id,initialTab)
        if journal:IsFactionAffiliated(id) then id=nil end
        if id~=selected then
            if StaticPopup_Hide then StaticPopup_Hide("AZEROTHFIELDBOOK_RESET_LOOT_ITEM") end
            hideLootMenus()
            book.lootScroll:SetVerticalScroll(0)
            book.damageScroll:SetVerticalScroll(0)
        end
        if book.titleHover then book.titleHover:StopNameScroll() end
        if book.deleteForm then book.deleteForm:Hide() end
        if book.beastLore then
            book.beastLore.area:SetVerticalScroll(0)
            book.beastLore.status:SetText("Free to send • 0 Knowledge")
        end
        if id~=selected and rumoursWindow then rumoursWindow:Hide() end
        selected=id
        book.entryTab=initialTab
        book.abilityScroll:SetVerticalScroll(0)
        safeModel(id)
        if creatureNotes then creatureNotes:SetCreature(id) end
        if creatureLocations then creatureLocations:SetCreature(id) end
        if rumoursWindow then rumoursWindow:SetCreature(id) end
        book.manualName:SetText(""); book.manualNote:SetText(""); book.spellLink:SetText("")
        book.manualEffects={}; if book.effectButton then book.effectButton:SetText("Choose effects") end
        book.ShowDamageView()
        message("")
    end
    local function choose(id,clearBlockingFilters,initialTab)
        setSelection(id,initialTab)
        refresh(true,clearBlockingFilters)
    end
    local function openAbilityEditor(id,reveal)
        local entry=journal.entries[id]
        if not entry or journal:IsFactionAffiliated(id) then return false end
        -- Leave an expanded map or Beast Lore before refreshing the entry.
        -- This visit overrides the tab without changing the saved choice.
        book.RefreshDataTab(nil,"abilities")
        local expand=canEdit(entry) and journal:IsAbilityEditorCollapsed()
        if expand then journal:SetAbilityEditorCollapsed(false) end
        if id~=selected then
            choose(id,true,"abilities")
        else
            -- Reselecting the same creature with choose() would erase its draft.
            book.entryTab="abilities"
            if reveal or expand then refresh(reveal,reveal) end
        end
        if entry.confirmed then message("Unlock this creature to edit its abilities.")
        elseif not entry.personalEncountered then message("Encounter this creature before recording abilities.") end
        return canEdit(entry)
    end
    local function currentCreatureRows()
        if creatureRowsRevision ~= journal.revision then refresh() end
        return creatureRows
    end
    local function cycleEntry(direction)
        local rows=currentCreatureRows()
        if #rows==0 then return false end
        local current
        for i,row in ipairs(rows) do if row.id==selected then current=i; break end end
        if not current then current=direction>0 and 0 or 1 end
        local nextIndex=((current-1+direction)%#rows)+1
        offset=math.floor((nextIndex-1)/creaturePageSize)*creaturePageSize
        choose(rows[nextIndex].id)
        return true
    end
    local function clampCreatureOffset(value)
        return math.max(0, math.min(value, #creatureRows - creaturePageSize))
    end
    local function renderCreatureRows(updateRange)
        local rows = creatureRows
        book.updatingCreatureScroll=true
        local scrollable = #rows > creaturePageSize
        if updateRange then
            book.creatureScrollBar:SetMinMaxValues(0,math.max(0,#rows-creaturePageSize))
            book.creatureScrollBar:SetShown(scrollable)
        end
        if book.creatureScrollBar:GetValue() ~= offset then book.creatureScrollBar:SetValue(offset) end
        book.updatingCreatureScroll=false
        local visibleRumours=false
        for i, row in ipairs(book.rows) do
            if updateRange then row:EnableMouseWheel(scrollable) end
            local data = rows[offset + i]
            local previous=i>1 and rows[offset+i-1]
            local groupBoundary=data and previous and data.name:sub(1,1):upper()~=previous.name:sub(1,1):upper()
            for _,line in ipairs(row.groupDivider) do line:SetShown(groupBoundary==true) end
            if row.id~=(data and data.id) or (data and row.text:GetText()~=data.name) then row:StopNameScroll() end
            row.id = data and data.id
            if data then
                local entry=journal.entries[data.id]
                -- Pending abilities remain reviewable after a manual or automatic lock.
                row.reviewMark:SetText(entry.confirmed and "" or "*")
                row.text:SetText(data.name)
                local _,reward=journal:GetKillReward(data.id)
                local unknown=entry.personalEncountered~=true
                local skull=journal:IsSkull(data.id)
                if unknown or skull then reward=nil end
                row.killReward:SetReward(reward)
                row.unknownMark:SetShown(unknown)
                row.skullMark:SetShown(skull)
                local hasMarker=unknown or skull or reward~=nil
                local inset=row:LayoutCreatureIcons(data.id,hasMarker and 24 or 5)
                local nameWidth=row:GetWidth()-28-inset
                if row.text:GetWidth()~=nameWidth then row:StopNameScroll() end
                row.text:SetWidth(nameWidth)
                -- Native alpha gradients suppress the font's drop shadow.
                -- The narrower text width already reserves space for markers.
                row.text:ClearAlphaGradient()
                local rowSelected = data.id == selected
                local hasRumours=journal.GetRumours and #journal:GetRumours(data.id)>0
                if hasRumours then visibleRumours=true;row.text:SetTextColor(114/255,214/255,91/255)
                else row.text:SetTextColor(rowSelected and 1.00 or ink[1], rowSelected and 0.82 or ink[2], rowSelected and 0.14 or ink[3]) end
                row.scrollingName:SetTextColor(row.text:GetTextColor())
                row:SetSelected(rowSelected)
                row:Show()
            else row:Hide() end
        end
        book.indexCount:SetText("* Unlocked"..(visibleRumours and "\n|cff72d65bGreen|r: rumours" or ""))
    end
    local function scrollCreatureRows(nextOffset)
        if book.updatingCreatureScroll or (book.deleteForm and book.deleteForm:IsShown()) then return end
        if creatureRowsRevision ~= journal.revision then
            offset = nextOffset
            refresh()
            return
        end
        nextOffset = clampCreatureOffset(nextOffset)
        if nextOffset == offset then return end
        offset = nextOffset
        renderCreatureRows()
    end
    local function refreshCreatureIndex(revealSelected,clearBlockingFilters,randomOnOpen)
        if lootSearch.entries ~= journal.entries then
            lootSearch.entries = journal.entries
            lootSearch.names, lootSearch.queue, lootSearch.head = {}, {}, 1
        end
        lootSearch.query, lootSearch.dirty = book.search:GetText():lower(), false
        local rows = journal:List(category,lootSearch.query,reviewOnly,nil,locationFilters,rankFilters,cachedLootSearchName)
        -- Pick from the same eligible entries we are about to display, before paging.
        if randomOnOpen and #rows>0 then
            setSelection(rows[math.random(#rows)].id)
            revealSelected=true
        end
        local availableLetters = {}
        for _,row in ipairs(rows) do availableLetters[row.name:sub(1,1):upper()] = true end
        if initial and not availableLetters[initial] then initial=nil; offset=0 end
        for _,letterButton in ipairs(book.letterButtons) do
            letterButton:SetShown(indexOpen)
            letterButton:SetEnabled(availableLetters[letterButton.letter] == true)
            letterButton:SetSelected(initial == letterButton.letter)
        end
        if revealSelected and selected then
            local selectedIndex
            for index,row in ipairs(rows) do
                if row.id==selected then selectedIndex=index;break end
            end
            if selectedIndex then
                -- Move only far enough to reveal the selected row; ordinary
                -- refreshes and manual scrolling retain their list position.
                if selectedIndex<=offset then offset=selectedIndex-1
                elseif selectedIndex>offset+creaturePageSize then offset=selectedIndex-creaturePageSize end
            elseif clearBlockingFilters and journal.entries[selected] then
                book.listFilterButton.ResetFilters()
                return false
            end
        end
        creatureRows, creatureRowsRevision = rows, journal.revision
        offset = clampCreatureOffset(offset)
        renderCreatureRows(true)
        book.entryCount:SetCounts(creatureCount,#rows)
        return true
    end
    local function refreshSearchResults(revealSelected)
        if creatureRowsRevision ~= journal.revision or (book.deleteForm and book.deleteForm:IsShown()) then
            refresh(revealSelected)
        else
            refreshCreatureIndex(revealSelected)
        end
    end
    local function layoutHeader()
        book.creatureNotesButton:SetShown(not journal:GetHideBestiaryNotesButton())
        -- Pack actions from the right so the name gets each unused slot back.
        local inset,action=24,nil
        for _,control in ipairs({book.beastLoreButton,book.rumoursButton,book.creatureNotesButton}) do
            if control:IsShown() then
                if control.headerInset~=inset then
                    control:ClearAllPoints()
                    control:SetPoint("TOPRIGHT",book,"TOPRIGHT",-inset,-60)
                    control.headerInset=inset
                end
                inset=inset+control:GetWidth()+6
                action=control
            end
        end
        local hasEntry=journal.entries[selected]~=nil
        if book.headerHasEntry==hasEntry and book.headerAction==action then return end
        book.headerHasEntry,book.headerAction=hasEntry,action
        book.killCount:ClearAllPoints()
        if action then book.killCount:SetPoint("RIGHT",action,"LEFT",-8,0)
        else book.killCount:SetPoint("RIGHT",book,"TOPRIGHT",-24,-72) end
        -- The intro can use the portrait and kill counter space too.
        local x=hasEntry and 406 or 342
        local limit=hasEntry and book.killStar or action
        book.title:ClearAllPoints()
        book.title:SetPoint("TOPLEFT",x+1/book:GetEffectiveScale(),-60)
        if limit then book.title:SetPoint("TOPRIGHT",limit,"LEFT",-8,12)
        else book.title:SetPoint("TOPRIGHT",book,"TOPRIGHT",-24,-60) end
        book.summaryArea:ClearAllPoints()
        book.summaryArea:SetPoint("TOPLEFT",x,-92)
    end
    local function hasDrops(loot)
        return loot and loot.items and next(loot.items)~=nil
    end
    local function refreshLootControls(e)
        local hasPockets,hasSkins=e and hasDrops(e.pickpocketLoot),e and hasDrops(e.skinningLoot)
        if lootPanel.entry~=e or not hasPockets then book.pickpocketMode=false end
        if lootPanel.entry~=e or not hasSkins then book.skinningMode=false end
        lootPanel.entry=e
        lootPanel.combined=lootField(book)=="loot" and journal:GetCombinedLoot()
        local showControls=not (rumoursWindow and rumoursWindow:IsShown())
        book.pickpocketButton:SetShown(hasPockets==true and showControls)
        book.pickpocketButton:SetSelected(book.pickpocketMode==true)
        book.skinningButton:SetShown(hasSkins==true and showControls)
        book.skinningButton:SetSelected(book.skinningMode==true)
        -- Leave the combined view reachable even on a creature known only
        -- from skins or pockets. Filtering never hides the source toggles.
        local hasLoot=e and (hasDrops(e.loot) or hasPockets or hasSkins)
        local canFilter=lootPanel.combined and hasLoot or e and hasDrops(e[lootField(book)])
        book.lootFilter:SetShown(showControls and canFilter==true)
        book.lootSortButton:SetShown(showControls and hasLoot==true)
        if not showControls or not hasLoot then hideLootMenus() end
        book.LayoutLootHeader()
    end
    local function fitScroll(scroll,child,height)
        child:SetHeight(math.max(scroll:GetHeight(),height))
        scroll:UpdateScrollChildRect()
        scroll:RefreshScrollBar()
    end
    local refreshLootPanel,refreshDamagePanel
    refresh = function(revealSelected,clearBlockingFilters,randomOnOpen)
        if not book then return end
        if selected and journal:IsFactionAffiliated(selected) then choose(nil); return end
        lootPanel.dirty,lootPanel.layoutDirty,lootPanel.items=false,false,{}
        if browsedZone and not locationFilters[browsedZone] then browsedZone=nil end
        local available, observedLocations = {}, {}
        if browsedZone then observedLocations[browsedZone]=true end
        for id in pairs(journal.entries) do
            local e=basicInfo(id)
            local displayCategory = journal:GetCategoryFilter(e.category)
            available[displayCategory] = true
            for location in pairs(e.locations or {}) do observedLocations[location] = true end
        end
        if category and not available[category] then category = nil end
        for name, typeButton in pairs(book.typeButtons) do
            local selectedType=(name == "All creatures" and category == nil) or category == name
            typeButton:Show()
            typeButton:SetEnabled(name == "All creatures" or available[name] == true)
            typeButton:SetSelected(selectedType)
        end
        local hideIndex=journal:GetHideBestiaryIndex()
        if hideIndex then indexOpen,initial=false,nil end
        book.indexButton:SetShown(not hideIndex)
        book.indexButton:SetSelected(indexOpen)
        for location in pairs(locationFilters) do
            if not observedLocations[location] then locationFilters[location] = nil end
        end
        local locationCount = 0
        for _ in pairs(locationFilters) do locationCount = locationCount + 1 end
        book.locationsButton:SetText(locationCount > 0 and ("Locations (" .. locationCount .. ")") or "Locations")
        local rankCount = 0
        for _ in pairs(rankFilters) do rankCount = rankCount + 1 end
        book.ranksButton:SetText(rankCount > 0 and ("Ranks (" .. rankCount .. ")") or "Ranks")
        book.locationsButton:UpdateWindowBorder()
        book.ranksButton:UpdateWindowBorder()
        book.review:SetSelected(reviewOnly)
        if book.RefreshFilters then book.RefreshFilters() end
        local entryCount, points = journal:GetTotals()
        creatureCount = entryCount
        if not refreshCreatureIndex(revealSelected,clearBlockingFilters,randomOnOpen) then return end
        book.pointsCount:SetText(points .. " knowledge")
        local e = selected and journal.entries[selected]
        local basic=e and basicInfo(selected)
        local lore=basic and basic.category=="Beast" and e.beastLore
        local hasLore=lore and ns.SharingReport and ns.SharingReport.ValidLore(lore) or false
        book.beastLoreButton:SetShown(hasLore)
        local hasRumours=e~=nil and rumoursWindow~=nil and journal.GetRumours~=nil and #journal:GetRumours(selected)>0
        book.rumoursButton:SetShown(hasRumours)
        if not hasRumours and rumoursWindow and rumoursWindow:IsShown() then rumoursWindow:Hide() end
        layoutHeader()
        refreshLootControls(e)
        if book.modelEntryID~=selected or book.modelPersonal~=(e and e.personalEncountered==true or false) then
            safeModel(selected)
        end
        book.beastLore.send:SetEnabled(hasLore and journal.sharing~=nil)
        if hasLore then
            book.beastLore.content:SetText(ns.SharingReport.LoreText(lore,true))
            book.beastLore.body:SetHeight(math.max(book.beastLore.area:GetHeight(),book.beastLore.content:GetStringHeight()+12))
            book.beastLore.area:UpdateScrollChildRect()
            book.beastLore.area:RefreshScrollBar()
            book.beastLore.provenance:SetText("Locked • Verified • " ..
                (e.beastLoreSource=="gameTooltip" and "Observed in game" or ("Shared by " .. (e.beastLoreSender or "Unknown player"))))
        end
        if creatureNotes then creatureNotes:Refresh() end
        if rumoursWindow then rumoursWindow:Refresh() end
        book.creatureNotesButton:SetEnabled(e ~= nil)
        book.creatureLocationsButton:SetEnabled(e ~= nil and creatureLocations ~= nil)
        book.shareButton:SetEnabled(sharingWindow~=nil and (e~=nil or journal.sharing:HasActiveOutgoing()))
        book.killCount:SetShown(e ~= nil)
        local _, star, kills = journal:GetKillReward(selected)
        local captures = e and e.soulCaptures or 0
        book.killCount:SetText("Kills: " .. kills .. (journal.knowsDrainSoul and captures > 0 and ("   Souls: " .. captures) or ""))
        book.killStar:SetReward(star)
        book.deleteButton:SetEnabled(e ~= nil)
        if book.deleteForm:IsShown() and book.deleteForm.entry ~= e then book.deleteForm:Hide() end
        local needsEncounter = e ~= nil and e.personalEncountered ~= true
        local editable=canEdit(e)
        for _,control in ipairs({book.effectButton,book.confirmAbilityButton,book.resolveButton,book.damageButton,
            book.manualName, book.manualNote, book.spellLink}) do
            control:SetEnabled(editable)
            control:SetAlpha(editable and 1 or 0.45)
            -- Disabled buttons do not reliably receive hover events. A child
            -- frame supplies the explanation without re-enabling the action.
            if not encounterHints[control] then
                local hint=CreateFrame("Frame",nil,control)
                hint:SetAllPoints(control);hint:EnableMouse(true)
                hint:SetFrameLevel(control:GetFrameLevel()+1)
                hint:SetScript("OnEnter",function(self)
                    if not GameTooltip then return end
                    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
                    GameTooltip:SetText(self.title)
                    GameTooltip:AddLine(self.description,1,1,1,true)
                    GameTooltip:Show()
                end)
                local function hideHint(self)
                    if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
                end
                hint:SetScript("OnLeave",hideHint);hint:SetScript("OnHide",hideHint)
                control.encounterHint=hint
                encounterHints[control]=hint
            end
            local hint=control.encounterHint
            hint.title=needsEncounter and "Personal encounter required" or "Creature locked"
            hint.description=needsEncounter
                and "You have not personally encountered this creature. Encounter it before recording damage, traits or abilities."
                or "Unlock this creature to edit its observations."
            hint:SetShown(e~=nil and not editable)
        end
        if not editable then
            book.manualName:ClearFocus(); book.manualNote:ClearFocus(); book.spellLink:ClearFocus()
            book.effectPicker:Hide()
            if book.damageForm:IsShown() then book.ShowDamageView() end
        end
        if ns.CreateDetectedAbilityHint and book.detectedAbility then book.detectedAbility:Refresh(selected) end
        book.detail:SetShown(e~=nil and not (creatureLocations and creatureLocations:IsExpanded()))
        -- Choose a default once per visit. Refreshes must not interrupt an
        -- edit or bounce a manually opened empty map back to abilities.
        if not e then book.entryTab=nil
        elseif not book.entryTab then book.entryTab=journal:GetBestiaryDataTab(e) end
        local tab=book.entryTab or "abilities"
        if hasLore and book.dataTab=="lore" then tab="lore" end
        book.RefreshDataTab(e,tab)
        book.empty:SetShown(e == nil)
        book.randomBestiaryEntryOnOpen:SetShown(not e and not browsedZone)
        local editorOpen=e~=nil and not e.confirmed and not journal:IsAbilityEditorCollapsed()
        local abilityHeight=book.abilityPanel.ListHeight(editorOpen)
        book.abilityEditorToggle:SetShown(e~=nil and not e.confirmed)
        book.abilityEditorToggle.caption:SetText(editorOpen and "Hide ability editor" or "Show ability editor")
        book.abilityEditor:SetShown(editorOpen)
        book.abilityEditorToggle:UpdatePlacement()
        if not e then
            book.randomBestiaryEntryOnOpen:SetChecked(journal:GetRandomBestiaryEntryOnOpen())
            book.empty:SetText(browsedZone and #creatureRows==0 and ("No matching creatures recorded in "..browsedZone..".")
                or "Every page begins with an encounter or an accepted report.\n\nSelect an entry from the index to review your notes.")
            safeModel(nil)
            book.tameableBadge:Hide()
            book.confirm:Hide()
            book.modelCaption:SetText("")
            book.titleHover:StopNameScroll();book.titleHover.id=nil
            book.title:SetTextColor(1,0.82,0.14)
            book.title:SetText("A field guide of your own")
            layoutSummary({"Target or mouse over an enemy to begin a new entry."},{})
            return
        end
        local portraitBorders={Elite="Gold",Rare="Rare-Silver",["Rare Elite"]="Rare-Silver",["World Boss"]="Gold-Winged"}
        local rank=basic.rank or e.rank
        local portraitBorder=portraitBorders[rank]
        book.portraitBorder:SetShown(portraitBorder~=nil)
        book.portraitFrame:ClearAllPoints()
        local scale=48/58
        local inset=rank=="World Boss" and 34 or 15
        -- Align the visible dragon coil with our standalone copper circle.
        -- Native target-frame bounds include padding and do not centre the
        -- artwork on this portrait; use a stable correction for every entry.
        local x,y=-inset*scale-10,11*scale+10
        -- Expand around the face centre so the claws reach the copper rim
        -- without shifting the coil away from the portrait.
        local dragonScale=1.20
        x,y=24+(x-24)*dragonScale,-24+(y+24)*dragonScale
        if portraitBorder then
            local atlas="UI-HUD-UnitFrame-Target-PortraitOn-Boss-"..portraitBorder
            book.portraitBorder:SetAtlas(atlas,true)
            local width,height=book.portraitBorder:GetWidth()*scale*dragonScale,book.portraitBorder:GetHeight()*scale*dragonScale
            book.portraitBorder:SetSize(width,height)
            book.portraitBorder:ClearAllPoints()
            -- Final visual nudge in screen pixels; leave the face anchor alone.
            local pixel=1/book.portraitFrame:GetEffectiveScale()
            book.portraitBorder:SetPoint("TOPLEFT",x+pixel,y-2*pixel)
            book.portraitBorder:SetTexCoord(1,0,0,1)
        end
        book.portraitFrame:SetPoint("TOPLEFT",portraitHeaderX-3/book:GetEffectiveScale(),-60+4/book:GetEffectiveScale())
        local title=basic.name or ("Encountered creature #" .. selected)
        if book.title:GetText()~=title then book.titleHover:StopNameScroll() end
        book.titleHover.id=selected
        book.title:SetText(title)
        local dispositionColours={
            Hostile=FACTION_BAR_COLORS and FACTION_BAR_COLORS[2] or FACTION_RED_COLOR or {r=1,g=0.1,b=0.1},
            Neutral=FACTION_BAR_COLORS and FACTION_BAR_COLORS[4] or FACTION_YELLOW_COLOR or {r=1,g=1,b=0},
            Friendly=FACTION_BAR_COLORS and FACTION_BAR_COLORS[5] or FACTION_GREEN_COLOR or {r=0,g=1,b=0},
        }
        local colourName=journal:GetDispositionNameColour()
        local nameColour=colourName and dispositionColours[basic.disposition]
        book.title:SetTextColor(nameColour and nameColour.r or 1,nameColour and nameColour.g or 0.82,nameColour and nameColour.b or 0.14)
        book.titleHover.scrollingName:SetTextColor(book.title:GetTextColor())
        local filteredZone=getFilteredZone()
        local levels
        if filteredZone then
            levels=filteredZone.." levels: "..zoneLevelText(e,filteredZone)
        else
            local prefix=next(basic.locations or {}) and "Overall Level Range: " or "Level Range: "
            levels=prefix..ns.BestiaryLevelRangeText(basic)
        end
        local status = { basic.category }
        if not colourName and basic.disposition=="Hostile" then
            status[#status+1]=colorText("Hostile",FACTION_BAR_COLORS and FACTION_BAR_COLORS[2] or FACTION_RED_COLOR)
        elseif not colourName and basic.disposition=="Neutral" then
            status[#status+1]=colorText("Neutral",FACTION_BAR_COLORS and FACTION_BAR_COLORS[4] or FACTION_YELLOW_COLOR)
        end
        local sources=journal.GetSharedSources and journal:GetSharedSources(selected) or {}
        local sourceNames={}
        for i,name in ipairs(sources) do sourceNames[i]=ns.PlayerNames and ns.PlayerNames:Format(name) or name end
        local attribution=#sources>0 and ("Shared by " .. table.concat(sourceNames,", ")) or "Shared • source not recorded"
        local showSource=basic.hasShared and not basic.personal
        book.sourceStatus:SetText(showSource and attribution or "")
        if showSource and #sources>1 and book.sourceStatus:GetStringWidth()>book.sourceStatus:GetWidth() then
            book.sourceStatus:SetText("Shared by " .. sourceNames[1] .. " +" .. (#sources-1) .. (#sources==2 and " other" or " others"))
        end
        book.sourceTooltip.text=attribution .. "\n" .. (e.confirmed and "This entry is locked."
            or basic.personal and "Includes shared basics." or "Not personally encountered.")
            .. (hasRumours and " See Rumours for each report." or "")
        book.sourceTooltip:SetShown(showSource==true)
        local suppressRank=journal:GetSuppressRankInfo() and
            (e.rank=="Elite" or e.rank=="Rare" or e.rank=="Rare Elite")
        if e.rank and not suppressRank then status[#status + 1] = e.rank end
        status[#status + 1] = levels
        local locations = {}
        for location in pairs(basic.locations or {}) do locations[#locations + 1] = location end
        table.sort(locations)
        book.locationNames={}
        for i,location in ipairs(locations) do
            book.locationNames[i]=location
            local territory=journal.GetLocationTerritory and journal:GetLocationTerritory(location)
            if territory then locations[i]=colorText(location,territoryColors[territory] or NORMAL_FONT_COLOR) end
            local suffix=""
            if #locations>1 and location~=filteredZone then
                suffix=" ("..zoneLevelText(e,location)..")"
            end
            locations[i]="|Hafbzone:"..i.."|h"..locations[i]..suffix.."|h"
        end
        if #locations > 0 then status[#status + 1] = "Locations: " .. table.concat(locations, ", ") end
        local function schoolSummary(field)
            local names = {}
            for _, school in ipairs(magicSchools) do
                if type(e[field]) == "table" and e[field][school.name] then
                    names[#names + 1] = "|cff" .. school.color .. school.name .. "|r"
                end
            end
            return names
        end
        local combat = {}
        local offenses = schoolSummary("offenses")
        local resistances = schoolSummary("resistances")
        local immunities = schoolSummary("immunities")
        for _,name in ipairs(ns.BestiaryImmunityEffects) do
            if e.immunities and e.immunities[name] then immunities[#immunities+1]=name end
        end
        if #offenses > 0 then combat[#combat + 1] = "Casts: " .. table.concat(offenses, ", ") end
        if #resistances > 0 then combat[#combat + 1] = "Resists: " .. table.concat(resistances, ", ") end
        if #immunities > 0 then combat[#combat + 1] = "Immune: " .. table.concat(immunities, ", ") end
        local expected,expectedNames=journal:GetExpectedImmunities(selected),{}
        for _,name in ipairs(ns.BestiaryImmunityEffects) do if expected[name] then expectedNames[#expectedNames+1]=name end end
        if #expectedNames>0 then combat[#combat+1]="Expected Immunities: "..table.concat(expectedNames,", ") end
        local behaviours = {}
        book.tameableBadge:SetShown(e.tameable==true and e.tameabilitySource=="gameTooltip")
        for _,name in ipairs(behaviourOrder) do
            if type(e.behaviours)=="table" and e.behaviours[name] then behaviours[#behaviours+1]=behaviourText(e,name) end
        end
        if #behaviours > 0 then combat[#combat + 1] = "Behaviour: " .. table.concat(behaviours, ", ") end
        layoutSummary(status,combat)
        book.confirm:SetText(e.confirmed and "Unlock this entry" or "Lock this entry")
        book.confirm:SetLockedState(e.confirmed,journal:IsEntryAutoLocked(selected))
        book.confirm:SetEnabled(true)
        book.confirm:Show()
        if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(book.confirm) and GameTooltip:IsShown() then
            book.confirm:GetScript("OnEnter")(book.confirm)
        end
        local names = {}
        for name in pairs(e.abilities) do names[#names + 1] = name end
        table.sort(names)
        book.abilityScroll:SetHeight(abilityHeight)
        if not editorOpen then
            book.manualName:ClearFocus(); book.manualNote:ClearFocus(); book.spellLink:ClearFocus()
            book.effectPicker:Hide()
        end
        -- A single wrapped spell description can exceed the entire viewport.
        -- Let the native scroll frame clip and scroll every line above the editor.
        local abilityY=4
        for i=1,math.max(#names,#book.abilities) do
            local row=book.abilities[i] or book.CreateAbilityRow(i)
            local name=names[i]
            if name then
                local ability = e.abilities[name]
                row:Show()
                row.name = name
                row.tooltipCheck:SetChecked(ability.showInTooltip ~= false)
                local linkMissing = type(ability.spellID) ~= "number" or ability.spellID <= 0
                local icon
                local iconAPI=C_Spell and C_Spell.GetSpellTexture or GetSpellTexture
                if not linkMissing and type(iconAPI)=="function" then
                    local ok,value=pcall(iconAPI,ability.spellID)
                    if ok and not (issecretvalue and issecretvalue(value))
                        and ((readableNumber(value) and value>0) or (type(value)=="string" and value~="")) then icon=value end
                end
                row.icon:SetTexture(icon)
                row.icon:SetShown(icon~=nil)
                row.text:ClearAllPoints()
                row.text:SetPoint("TOPLEFT",icon and 52 or 22,0)
                local textX=icon and 52 or 22
                local description
                local descriptionAPI=C_Spell and C_Spell.GetSpellDescription or GetSpellDescription
                if not linkMissing and type(descriptionAPI)=="function" then
                    local ok,value=pcall(descriptionAPI,ability.spellID)
                    if ok and not (issecretvalue and issecretvalue(value)) and type(value)=="string" then description=value end
                end
                row.description:SetText(description or "")
                local displayName=name
                local automatic = ability.playerLossOfControl or ability.origin == "Automatic buff observation" or ability.origin == "Automatic cast observation"
                row.text:SetText(displayName .. (automatic and "  |cff80d0ff[A]|r" or "") .. (linkMissing and "  [?]" or "") .. (ability.state == "confirmed" and "" or "  [" .. ability.state .. "]"))
                local effects=effectsText(ability.effects)
                local note=ability.note or (ability.origin ~= "Your note" and ability.origin or nil)
                if not ability.note and ability.origin=="Automatic buff observation" then note="|cff999999"..note.."|r" end
                row.note:SetText(effects and note and (effects.." — "..note) or effects or note or "")
                row.accept:SetEnabled(editable and ability.state ~= "confirmed")
                row.accept.cover:SetColorTexture(unpack((editable and ability.state ~= "confirmed") and {0.13,0.025,0.015,1} or {0.22,0.22,0.22,1}))
                row.resolve:SetShown(editable and (linkMissing or ability.state ~= "confirmed"))
                for _,control in ipairs({row.link,row.reject,row.accept}) do control:SetShown(editable) end
                local textRight=row:GetWidth()-9
                if editable then
                    -- Action buttons are anchored to the right edge of the row.
                    textRight=row:GetWidth()-row.accept:GetWidth()-row.reject:GetWidth()-row.link:GetWidth()-18
                    if row.resolve:IsShown() then textRight=textRight-row.resolve:GetWidth()-6 end
                end
                row.text:SetWidth(textRight-textX)
                row.text:SetHeight(0)
                local titleHeight=math.max(20,row.text:GetStringHeight())
                row.description:ClearAllPoints()
                row.description:SetPoint("TOPLEFT",textX,-titleHeight-4)
                row.description:SetWidth(textRight-textX)
                row.description:SetHeight(0)
                local descriptionHeight=description and description~="" and row.description:GetStringHeight() or 0
                row.note:ClearAllPoints()
                row.note:SetPoint("TOPLEFT",textX,-titleHeight-4-descriptionHeight-3)
                row.note:SetWidth(textRight-textX)
                row.note:SetHeight(0)
                local noteHeight=row.note:GetText()~="" and row.note:GetStringHeight() or 0
                local rowHeight=titleHeight+8+(descriptionHeight>0 and descriptionHeight+4 or 0)+(noteHeight>0 and noteHeight+7 or 0)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT",0,-abilityY)
                row:SetHeight(rowHeight-4)
                abilityY=abilityY+rowHeight
                for _,line in ipairs(row.divider) do line:SetShown(i>1) end
                row.tooltipArea:ClearAllPoints()
                row.tooltipArea:SetPoint("TOPLEFT",row,"TOPLEFT",20,0)
                if editable then
                    row.tooltipArea:SetPoint("BOTTOMRIGHT",row,"BOTTOMLEFT",textRight,0)
                else
                    row.tooltipArea:SetPoint("BOTTOMRIGHT",row,"BOTTOMRIGHT",0,0)
                end
                row.resolve:SetEnabled(editable)
                row.link:SetEnabled(editable)
                row.reject:SetEnabled(editable)
                row.tooltipCheck:Show()
                row.tooltipCheck:SetEnabled(true)
                for _, control in ipairs({row.resolve,row.link,row.reject}) do control:SetAlpha(editable and 1 or 0.45) end
                local removing=ability.state=="rejected"
                row.reject.cover:SetShown(removing)
                row.reject.dash:SetShown(removing)
                row.reject.tooltipText=removing and "Remove ability" or "Reject ability"
                if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(row.reject) then
                    if editable then
                        GameTooltip:SetText(row.reject.tooltipText);GameTooltip:Show()
                    else GameTooltip:Hide() end
                end
            else row:Hide() end
        end
        fitScroll(book.abilityScroll,book.abilityBody,abilityY)
        book.abilityCount:SetText(#names==0 and (editorOpen and "No abilities recorded. Add what you experienced below." or "No abilities recorded.")
            or (#names.." recorded abilities"..(abilityY>abilityHeight and " - scroll to review" or "")))
        if #names == 0 then book.abilityCount:SetTextColor(0.55,0.58,0.58)
        else book.abilityCount:SetTextColor(unpack(ink)) end
        refreshLootPanel()
    end
    local function placeLootHeader(section,y)
        local header=book.lootHeaders[section]
        if not header then
            header=CreateFrame("Frame",nil,book.lootChild)
            book.lootHeaders[section]=header
            header:SetWidth(book.lootChild:GetWidth())
            local caption=header:CreateFontString(nil,"OVERLAY",textFont("GameFontHighlightSmall"))
            header.caption=caption
            caption:SetPoint("CENTER")
            caption:SetText(lootSections[section].title)
            caption:SetTextColor(0.70,0.70,0.70)
            -- Anchor both rules to the text so the gap follows the font size.
            for _,side in ipairs({"LEFT","RIGHT"}) do
                local line=header:CreateTexture(nil,"ARTWORK")
                line:SetColorTexture(0.55,0.55,0.55,0.65)
                line:SetHeight(1)
                local left=side=="LEFT"
                line:SetPoint(side,header,side,left and 3 or -3,0)
                line:SetPoint(left and "RIGHT" or "LEFT",caption,side,left and -7 or 7,0)
            end
        end
        header:ClearAllPoints()
        header:SetPoint("TOPLEFT",0,-y)
        header:SetHeight(math.max(20,header.caption:GetStringHeight()+6))
        header:Show()
        return y+header:GetHeight()
    end
    local function refreshLootCounts(layout)
        for i=1,lootPanel.rowCount do
            local row=book.lootRows[i]
            local loot=lootPanel.entry[row.field]
            local source=lootSources[row.field]
            local item=loot.items[row.itemID]
            local total,rate=lootSamples(loot,row.itemID)
            local unit=source.noun..(total==1 and "" or "s")
            if rate and rate.quests then unit=lootPanel.combined and unit.." on quest" or "on quest" end
            row.stats:SetText(string.format("%d %s · %d/%d %s · %.1f%%",item.quantity,
                item.quantity==1 and "item" or "items",item.drops,total,unit,100*item.drops/math.max(1,total)))
            local height=math.max(32,row.nameHeight+row.stats:GetStringHeight()+2)
            if row.heightNeeded~=height then
                row.heightNeeded=height
                row:SetHeight(height)
                layout=true
            end
        end
        -- Quantity changes normally leave the list in place. Reflow only for
        -- a new set of drops or when the text actually wraps differently.
        if not layout then return end
        for _,header in pairs(book.lootHeaders) do header:Hide() end
        local y,lastSection=0,nil
        for i=1,lootPanel.rowCount do
            local row=book.lootRows[i]
            if row.section~=lastSection and lootSections[row.section].title then
                y=placeLootHeader(row.section,y)
            end
            lastSection=row.section
            row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-y)
            y=y+row.heightNeeded+2
        end
        fitScroll(book.lootScroll,book.lootChild,y)
    end
    refreshDamagePanel = function(e)
        local levels = {}
        for level in pairs(e.damage) do levels[#levels + 1] = level end
        table.sort(levels)
        local contentHeight = 0
        for i, level in ipairs(levels) do
            local hit = e.damage[level]
            local parts = {}
            if hit.normalLow then parts[#parts + 1] = "normal " .. hit.normalLow .. "-" .. hit.normalHigh .. " (" .. hit.normalCount .. ")" end
            if hit.critLow then parts[#parts + 1] = "crit " .. hit.critLow .. "-" .. hit.critHigh .. " (" .. hit.critCount .. ")" end
            if #parts == 0 and hit.low then parts[1] = hit.low .. "-" .. hit.high .. " (" .. (hit.reports or 1) .. " notes)" end
            local row=book.damageRows[i]
            if not row then
                row=CreateFrame("Button",nil,book.damageChild)
                row:SetSize(565,26)
                row.text=label(row,"",4,-5,551,"GameFontHighlight")
                row.text:SetWordWrap(true)
                row.highlight=row:CreateTexture(nil,"HIGHLIGHT"); row.highlight:SetAllPoints(); row.highlight:SetColorTexture(0.55,0.35,0.12,0.16)
                row:SetScript("OnClick",function(self)
                    if self.hasNotes then
                        book.notesLevel=self.level
                        noteOffset=0
                        book.ShowDamageView("notes")
                    end
                end)
                book.damageRows[i]=row
            end
            local playerLevels, seenPlayers = {}, {}
            for _, note in ipairs(journal:DamageNotes(selected,level)) do
                if not seenPlayers[note.playerLevel] then playerLevels[#playerLevels+1]=note.playerLevel; seenPlayers[note.playerLevel]=true end
            end
            table.sort(playerLevels)
            local players = #playerLevels>0 and (" · Player "..table.concat(playerLevels,", ")) or ""
            row.level=level
            row.hasNotes=#playerLevels>0
            row:EnableMouse(row.hasNotes)
            row.text:SetText("|cffffd124Creature "..level.."|r"..players..": "..table.concat(parts,"; ")..(row.hasNotes and "  >" or ""))
            local rowHeight=math.max(26,row.text:GetStringHeight()+12)
            row:ClearAllPoints(); row:SetPoint("TOPLEFT",0,-contentHeight)
            row:SetHeight(rowHeight); row:Show()
            contentHeight = contentHeight + rowHeight
        end
        for i=#levels+1,#book.damageRows do book.damageRows[i]:Hide() end
        local empty=book.noDamage
        empty:SetShown(#levels==0)
        if #levels==0 then
            local action="Check your combat log, then use |cffffd100Record damage taken|r to enter the smallest and largest hits you took."
            if not e.personalEncountered then
                action="Encounter this creature yourself before recording damage."
            elseif e.confirmed then
                action="Unlock this entry to record damage."
            end
            empty.guide:SetText("WoW restricts addon access to individual hits. Its damage meter gives Fieldbook totals.\n\n"..action)
            empty:SetHeight(empty.title:GetStringHeight()+14+empty.guide:GetStringHeight())
        end
        fitScroll(book.damageScroll,book.damageChild,contentHeight)
        if book.notesForm:IsShown() then refreshDamageNotes() end
    end
    refreshLootPanel = function()
        for _,row in ipairs(book.lootRows) do row:Hide() end
        local view=lootField(book)
        book.noLoot:SetText(lootSources[view].empty)
        local field,descending=journal:GetLootSort()
        -- An item can drop in several ways. Share its cached name and icon,
        -- but sort, display and reset each source's own row independently.
        local drops,hasItems={},false
        for order,key in ipairs(lootFields) do
            local loot=lootPanel.entry and lootPanel.entry[key]
            if showsLoot(key) and hasDrops(loot) then
                hasItems=true
                for id,item in pairs(loot.items) do
                    local info=lootPanel.items[id]
                    if not info then info=readLootItem(id);lootPanel.items[id]=info end
                    if not book.lootQualityHidden[info.quality] then
                        local rate=loot.rates and loot.rates[id]
                        -- Only the main list has sections. Keep the actual source
                        -- for counts, tooltips and resets even under Quest items.
                        local section="loot"
                        if view=="loot" then
                            section=(info.questItem or rate and rate.quests) and "questItems" or key
                        end
                        drops[#drops+1]={id=id,field=key,section=section,order=order,rate=rate,
                            value=lootSortValue(field,id,item,info,loot)}
                    end
                end
            end
        end
        if hasItems and #drops==0 then book.noLoot:SetText("No drops match the quality filter.") end
        table.sort(drops,function(a,b)
            -- Sections stay in reading order even for descending sorts.
            if a.section~=b.section then return lootSections[a.section].order<lootSections[b.section].order end
            local x,y=a.value,b.value
            if x==y then
                if a.id==b.id then return a.order<b.order end
                return a.id<b.id
            end
            -- Missing item metadata stays last until GET_ITEM_INFO_RECEIVED.
            if x==nil or y==nil then return x~=nil end
            if descending then return x>y end
            return x<y
        end)
        for i,drop in ipairs(drops) do
            local id=drop.id
            local info=lootPanel.items[id]
            local row=book.lootRows[i]
            if not row then
                row=CreateFrame("Button",nil,book.lootChild);row:SetSize(296,32)
                row.icon=row:CreateTexture(nil,"ARTWORK");row.icon:SetPoint("LEFT",3,0);row.icon:SetSize(26,26)
                row.name=label(row,"",35,-1,255,"GameFontHighlightSmall")
                row.name:SetWordWrap(true)
                row.stats=label(row,"",35,-16,255,"GameFontHighlightSmall")
                row.stats:SetWordWrap(true)
                row.stats:SetTextColor(0.8,0.72,0.52)
                function row:ShowLootTooltip()
                    GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetHyperlink("item:"..self.itemID)
                    local rate=self.rate
                    GameTooltip:AddLine(lootSources[self.field].hint,0.8,0.72,0.52,true)
                    if rate and rate.quests then
                        GameTooltip:AddLine("Only observations on the related quest count. A known item objective must still be unfinished.",0.8,0.72,0.52,true)
                        if rate.priorQuantity then
                            GameTooltip:AddLine(("Earlier records excluded from this rate (quantity %d, drops %d)."):format(rate.priorQuantity,rate.priorDrops),0.8,0.72,0.52,true)
                        end
                    elseif rate then
                        GameTooltip:AddLine("Only observations since this item was reset count.",0.8,0.72,0.52,true)
                    end
                    GameTooltip:AddLine("Ctrl+right-click to reset this item.",1,0.82,0.14,true)
                    GameTooltip:Show()
                end
                row:SetScript("OnEnter",row.ShowLootTooltip)
                row:RegisterForClicks("RightButtonUp")
                row:SetScript("OnClick",function(self,mouseButton)
                    if mouseButton~="RightButton" or not IsControlKeyDown() or not StaticPopup_Show or ns.InitializationBlocked then return end
                    local field=self.field
                    local entry=journal.entries[selected]
                    local loot=entry and entry[field]
                    if not showsLoot(field) or not loot or not loot.items[self.itemID] then return end
                    local scope=journal:IsAccountWideTrackingActive() and "account-wide" or "character"
                    local detail=("%s\n%s · %s\n\nThis row will disappear from your %s Bestiary until the next drop. Only eligible observations after this reset will count. Other drops and kills stay unchanged."):format(
                        self.name:GetText(),journal:GetCreatureName(selected),lootSources[field].title,scope)
                    StaticPopup_Show("AZEROTHFIELDBOOK_RESET_LOOT_ITEM",detail,nil,
                        {id=selected,field=field,itemID=self.itemID,item=loot.items[self.itemID],
                            view=lootField(book),combined=lootPanel.combined})
                end)
                row:SetScript("OnLeave",function() GameTooltip:Hide() end)
                row:SetScript("OnHide",function(self) if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
                book.lootRows[i]=row
            end
            row.field,row.section,row.rate=drop.field,drop.section,drop.rate
            row.itemID=id;row.name:SetText(info.text)
            row.icon:SetTexture(info.icon)
            row.nameHeight=math.max(15,row.name:GetStringHeight()+1)
            row.stats:ClearAllPoints();row.stats:SetPoint("TOPLEFT",35,-row.nameHeight-1)
            row:Show()
        end
        lootPanel.rowCount=#drops
        refreshLootCounts(true)
        book.noLoot:SetShown(#drops==0)
    end
    local function startBookUpdates()
        local elapsed, lootSearchElapsed, nameRevision = 0, 0, ns.PlayerNames and ns.PlayerNames.revision or 0
        local difficultyPlayerLevel=ns.BestiaryPlayerLevel()
        book:HookScript("OnHide",function() journal.onLootChanged=nil end)
        book:HookScript("OnShow",function()
            journal.onLootChanged=onLootChanged
            -- Showing UIParent again can reveal this page without reopening the section.
            lootPanel.dirty,lootPanel.layoutDirty,lootPanel.items=true,true,{}
            if lootSearch.query~="" then lootSearch.dirty=true end
        end)
        book:SetScript("OnUpdate",function(_,dt)
            loadLootSearchNames()
            elapsed=elapsed+dt
            if elapsed>=0.5 then
                elapsed=0
                local currentNames=ns.PlayerNames and ns.PlayerNames.revision or 0
                local currentLevel=ns.BestiaryPlayerLevel()
                if creatureRowsRevision~=journal.revision or nameRevision~=currentNames or difficultyPlayerLevel~=currentLevel then
                    difficultyPlayerLevel=currentLevel
                    nameRevision,lootSearchElapsed=currentNames,0
                    refresh()
                    return
                end
                if lootPanel.dirty and not (rumoursWindow and rumoursWindow:IsShown()) then
                    local layoutDirty=lootPanel.layoutDirty
                    lootPanel.dirty,lootPanel.layoutDirty=false,false
                    local entry=selected and journal.entries[selected]
                    refreshLootControls(entry)
                    if entry then
                        if layoutDirty then refreshLootPanel() else refreshLootCounts() end
                    end
                end
            end
            -- Combine item arrivals into batches so a result never causes a
            -- redraw for every individual item name that becomes available.
            if lootSearch.dirty then
                lootSearchElapsed=lootSearchElapsed+dt
                if lootSearchElapsed>=0.1 then
                    lootSearchElapsed=0
                    refreshSearchResults()
                end
            else lootSearchElapsed=0 end
        end)
    end
    local function sortButton(parent,x,y,size,tip,onClick)
        local control=button(parent,"",x,y,size,onClick)
        control:SetSize(size,size)
        for row=0,4 do
            local stroke=control:CreateTexture(nil,"OVERLAY")
            stroke:SetSize(9-row*2,1);stroke:SetPoint("CENTER",0,2-row)
            stroke:SetColorTexture(1,0.82,0.14,1)
        end
        control:SetScript("OnEnter",function(self)
            if GameTooltip then GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText(tip);GameTooltip:Show() end
        end)
        control:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        return control
    end
    local function buildSortMenu(parent,fields,getSort,applySort,strata)
        local menu=CreateFrame("Frame",nil,parent,"BackdropTemplate")
        if strata then menu:SetFrameStrata(strata) end
        local orderTop=37+#fields*27
        menu:SetSize(184,orderTop+91);menu:SetClampedToScreen(true);menu:EnableMouse(true)
        menu:SetFrameLevel(parent:GetFrameLevel()+(strata and 1 or 30))
        menu:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=12})
        menu:SetBackdropColor(0.08,0.055,0.025,1)
        menu:SetBackdropBorderColor(0.45,0.30,0.13,1)
        local choices={}
        function menu:Refresh()
            local field,descending=getSort(journal)
            for _,choice in ipairs(choices) do
                choice.control:SetSelected(choice.field==field or (choice.field==nil and choice.descending==descending))
            end
        end
        local function addChoice(title,y,field,descending)
            local control=button(menu,title,12,-y,160,function()
                local current,order=getSort(journal)
                if field then applySort(field,order) else applySort(current,descending) end
                menu:Refresh()
            end)
            if strata then control:SetFrameStrata(strata) end
            styleSelection(control)
            choices[#choices+1]={control=control,field=field,descending=descending}
        end
        label(menu,"Sorting by",12,-12,160,"GameFontNormal"):SetTextColor(1,0.82,0.14)
        for i,choice in ipairs(fields) do addChoice(choice[2],32+(i-1)*27,choice[1]) end
        label(menu,"Order",12,-orderTop,160,"GameFontNormal"):SetTextColor(1,0.82,0.14)
        addChoice("Ascending",orderTop+20,nil,false)
        addChoice("Descending",orderTop+47,nil,true)
        return menu,choices
    end
    local function buildIndex()
        -- Rebuild from retained sources/layout with tests/composite_bestiary_art.py.
        local collage=book:CreateTexture(nil,"BACKGROUND",nil,3)
        collage:SetTexture("Interface\\AddOns\\AzerothFieldbook\\Artwork\\BestiaryCollage.png")
        collage:SetPoint("TOPLEFT",book,"TOPLEFT",0,0)
        collage:SetSize(960,740)
        collage:SetTexCoord(0,960/1024,0,740/1024)
        collage:SetAlpha(1) -- Per-creature opacity and fades are baked into alpha.
        shell:AddBackgroundLayer(collage,1,1,1,true)
        book.collageIllustration=collage
        book.pageTitle=ui.SectionTitle(book,"Bestiary")
        book.spine=ns.FieldbookUI.PageDivider(book)
        book.typeButtons = {}
        local function addTypeButton(name, y)
            local typeButton = button(book, name == "All creatures" and "All" or name, 42, y, 88, function()
                if name=="All creatures" or category==name then category=nil else category=name end
                offset = 0; refresh(true)
            end)
            styleSelection(typeButton)
            book.typeButtons[name] = typeButton
        end
        addTypeButton("All creatures", -110)
        for i, name in ipairs(typeOrder) do addTypeButton(name, -110-i*28) end
        book.locationsButton = button(book, "Locations", 42, -479, 88, function()
            book.locationFrame:SetShown(not book.locationFrame:IsShown())
        end)
        styleSelection(book.locationsButton,true)
        book.ranksButton = button(book, "Ranks", 42, -511, 88, function() book.rankFrame:SetShown(not book.rankFrame:IsShown()) end)
        styleSelection(book.ranksButton,true)
        book.entryCount=ui.EntryCount(book)
        book.pointsCount=label(book,"",42,-701,250,"GameFontHighlightSmall")
        book.pointsCount:SetWordWrap(false)
        book.pointsCount:SetTextColor(0.55,0.58,0.58)
        book.search = ui.Search(book,70,-110,168,100)
        book.searchClear=book.search.clearButton
        book.search:HookScript("OnTextChanged", function() offset=0; refreshSearchResults(book.search:GetText()=="") end)
        -- Keep the popup independent of book focus/strata changes. Its entire
        -- hierarchy must draw above nested row rewards and scrollbar buttons.
        local sortDismiss=CreateFrame("Button","AzerothFieldbookSortMenu",UIParent)
        sortDismiss:SetAllPoints(UIParent);sortDismiss:SetFrameStrata("FULLSCREEN_DIALOG")
        sortDismiss:SetToplevel(true)
        sortDismiss:SetScript("OnShow",function(self) self:SetScale(shell:GetFrame():GetScale());self:Raise() end)
        sortDismiss:EnableMouse(true)
        sortDismiss:SetScript("OnClick",function(self) self:Hide() end)
        local sortMenu,sortChoices=buildSortMenu(sortDismiss,{
            {"name","Name"},{"kills","Kills"},{"maxLevel","Max Level"},{"minLevel","Min Level"},{"firstEncountered","First Encountered"},
        },journal.GetListSort,function(field,descending)
            journal:SetListSort(field,descending);offset=0;refresh()
        end,"FULLSCREEN_DIALOG")
        book.sortButton=sortButton(book,270,-110,22,"Sort",function()
            if book.listFilterMenu then book.listFilterMenu:Hide() end
            book.search:ClearFocus();sortMenu:Refresh();sortDismiss:SetShown(not sortDismiss:IsShown())
        end)
        sortMenu:SetPoint("TOPLEFT",book.sortButton,"BOTTOMLEFT",0,0)
        book.sortMenu,book.sortChoices=sortDismiss,sortChoices
        sortDismiss:Hide()
        if UISpecialFrames then UISpecialFrames[#UISpecialFrames+1]="AzerothFieldbookSortMenu" end
        book.review = button(book, "Pending", 42, -543, 88, function()
            reviewOnly = not reviewOnly
            offset = 0; refresh(true)
        end)
        styleSelection(book.review)
        -- Filters live in the dropdown; the list uses the full left pane.
        book.listFilterButton=ui.FilterButton(book,244,-110,function()
            book.search:ClearFocus();sortDismiss:Hide()
            book.listFilterMenu:SetShown(not book.listFilterMenu:IsShown())
            book.RefreshFilters()
        end)
        book.listFilterButton.ResetFilters=function(zone)
            category=nil;initial=nil;reviewOnly=false;offset=0
            for key in pairs(locationFilters) do locationFilters[key]=nil end
            for key in pairs(rankFilters) do rankFilters[key]=nil end
            browsedZone=zone
            if zone then locationFilters[zone]=true end
            if book.search:GetText()~="" then book.search:SetText("") end
            book.listFilterMenu:Hide();book.HideFilterSubmenus()
            if zone then
                local rows=journal:List(nil,nil,false,nil,locationFilters)
                choose(rows[1] and rows[1].id)
            else
                refresh(true)
            end
        end
        local listFilter=book.listFilterButton
        styleSelection(listFilter,nil,true)
        listFilter:SetScript("OnEnter",function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText("Filter creatures")
            local location=getFilteredZone()
            if location then GameTooltip:AddLine("Location: "..location,1,1,1) end
            GameTooltip:AddLine("Right-click to reset filters.",1,1,1)
            GameTooltip:Show()
        end)
        listFilter:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        local filterMenu=CreateFrame("Frame",nil,book,"BackdropTemplate");book.listFilterMenu=filterMenu
        filterMenu:SetSize(190,432)
        filterMenu:SetPoint("TOPLEFT",listFilter,"BOTTOMLEFT",0,0)
        filterMenu:SetFrameLevel(book:GetFrameLevel()+40);filterMenu:EnableMouse(true)
        filterMenu:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=12,insets={left=2,right=2,top=2,bottom=2}})
        filterMenu:SetBackdropColor(0.055,0.04,0.022,1)
        book.filterControls={}
        local function placeFilter(key,control,y)
            control:SetParent(filterMenu);control:SetFrameLevel(filterMenu:GetFrameLevel()+1);control:ClearAllPoints()
            control:SetPoint("TOPLEFT",10,y);control:SetWidth(170)
            control:HookScript("OnClick",function()
                if not book.filterSubmenus[key] then book.HideFilterSubmenus() end
            end)
            book.filterControls[key]={control=control}
        end
        placeFilter("All creatures",book.typeButtons["All creatures"],-10)
        for i,name in ipairs(typeOrder) do placeFilter(name,book.typeButtons[name],-10-i*27) end
        placeFilter("Locations",book.locationsButton,-338)
        placeFilter("Ranks",book.ranksButton,-365)
        placeFilter("Pending",book.review,-392)
        book.filterSubmenus={}
        function book.HideFilterSubmenus(except)
            for key,menu in pairs(book.filterSubmenus) do if key~=except then menu:Hide() end end
        end
        local function addSubmenu(key,selectedFilters,getNames)
            local control=book.filterControls[key].control
            ui.StyleMenuArrow(control)
            local menu=CreateFrame("Frame",nil,filterMenu,"BackdropTemplate")
            book.filterSubmenus[key]=menu
            menu:SetPoint("TOPLEFT",control,"TOPRIGHT",0,8);menu:SetSize(260,120)
            menu:SetFrameLevel(filterMenu:GetFrameLevel()+5);menu:EnableMouse(true);menu:SetClampedToScreen(true)
            menu:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=12,insets={left=2,right=2,top=2,bottom=2}})
            menu:SetBackdropColor(0.055,0.04,0.022,1)
            label(menu,"None checked shows all.",12,-10,236,"GameFontHighlightSmall")
            local scroll=CreateFrame("ScrollFrame",nil,menu,"UIPanelScrollFrameTemplate")
            scroll:SetPoint("TOPLEFT",10,-32);scroll:SetSize(218,26)
            local body=CreateFrame("Frame",nil,scroll);body:SetSize(218,26);scroll:SetScrollChild(body)
            menu.scroll,menu.rows=scroll,{}
            local empty=label(body,"No locations recorded.",4,-5,214,"GameFontHighlightSmall")
            ns.AutoHideScrollBar(scroll,function() return body:GetHeight() end)
            if scroll.ScrollBar then ns.StyleScrollBarTrack(scroll.ScrollBar,0.4) end
            function menu:Refresh()
                local names=getNames();local height=0
                for i,name in ipairs(names) do
                    local row=self.rows[i]
                    if not row then
                        row=CreateFrame("CheckButton",nil,body,"UICheckButtonTemplate");row:SetSize(24,24)
                        row.label=label(row,"",26,-5,188,"GameFontHighlightSmall");row.label:SetWordWrap(true)
                        row:SetScript("OnClick",function(self)
                            selectedFilters[self.value]=self:GetChecked()==true or nil
                            offset=0;refresh(true)
                        end)
                        self.rows[i]=row
                    end
                    row.value=name;row.label:SetText(name);row:SetChecked(selectedFilters[name]==true)
                    row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-height);row:Show()
                    height=height+math.max(26,row.label:GetStringHeight()+10)
                end
                for i=#names+1,#self.rows do self.rows[i]:Hide() end
                empty:SetShown(#names==0)
                height=math.max(26,height);local viewport=math.min(208,height)
                body:SetHeight(height);scroll:SetHeight(viewport);self:SetHeight(viewport+76)
                scroll:UpdateScrollChildRect()
                scroll:SetVerticalScroll(math.min(scroll:GetVerticalScroll(),height-viewport))
            end
            menu.clear=button(menu,"Clear all",12,0,236,function()
                for name in pairs(selectedFilters) do selectedFilters[name]=nil end
                offset=0;refresh(true)
            end)
            menu.clear:ClearAllPoints();menu.clear:SetPoint("BOTTOMLEFT",12,10)
            local function open()
                book.HideFilterSubmenus(key);menu:Refresh();menu:Show()
            end
            control:SetScript("OnEnter",open)
            control:SetScript("OnClick",open)
            menu:Hide()
        end
        addSubmenu("Locations",locationFilters,function()
            local names,seen={},{}
            if browsedZone then seen[browsedZone]=true;names[1]=browsedZone end
            for id in pairs(journal.entries) do
                for name in pairs(basicInfo(id).locations or {}) do
                    if not seen[name] then seen[name]=true;names[#names+1]=name end
                end
            end
            table.sort(names);return names
        end)
        addSubmenu("Ranks",rankFilters,function() return ns.BestiaryFilterRanks end)
        for key,pair in pairs(book.filterControls) do
            if not book.filterSubmenus[key] then pair.control:SetScript("OnEnter",function() book.HideFilterSubmenus() end) end
        end
        function book.RefreshFilters()
            for key,pair in pairs(book.filterControls) do
                local selectedFilter
                if key=="Locations" then selectedFilter=next(locationFilters)~=nil
                elseif key=="Ranks" then selectedFilter=next(rankFilters)~=nil
                elseif key=="Pending" then selectedFilter=reviewOnly
                else selectedFilter=(key=="All creatures" and category==nil) or category==key end
                pair.control:SetSelected(selectedFilter)
            end
            for _,menu in pairs(book.filterSubmenus) do if menu:IsShown() then menu:Refresh() end end
            listFilter:SetSelected(filterMenu:IsShown() or category~=nil or reviewOnly or next(locationFilters)~=nil or next(rankFilters)~=nil)
        end
        ui.DismissOnOutsideClick(filterMenu,listFilter,book.filterSubmenus)
        filterMenu:SetScript("OnShow",book.RefreshFilters)
        filterMenu:SetScript("OnHide",function() book.HideFilterSubmenus();book.RefreshFilters() end)
        filterMenu:Hide()
        book:HookScript("OnHide",function() filterMenu:Hide() end)
        book.rows = {}
        book.creatureScrollBar=CreateFrame("Slider",nil,book,"UIPanelScrollBarTemplate")
        book.creatureScrollBar:SetPoint("TOPLEFT",282,-156)
        book.creatureScrollBar:SetSize(14,454)
        ns.StyleScrollBarTrack(book.creatureScrollBar,0.3)
        book.creatureScrollBar:SetMinMaxValues(0,0)
        book.creatureScrollBar:SetValueStep(1)
        -- Arrow clicks use row offsets here, not the template's pixel distance.
        book.creatureScrollBar.scrollStep=creaturePageSize-1
        book.creatureScrollBar:SetObeyStepOnDrag(true)
        book.creatureScrollBar:SetScript("OnValueChanged",function(_,value)
            scrollCreatureRows(math.floor(value+0.5))
        end)
        local function scrollWheel(_,delta) scrollCreatureRows(offset-delta*3) end
        book.creatureScrollBar:EnableMouseWheel(true)
        book.creatureScrollBar:SetScript("OnMouseWheel",scrollWheel)
        book.creatureScrollBar:Hide()
        for i = 1, creaturePageSize do
            local row = CreateFrame("Button", nil, book, "BackdropTemplate")
            row:SetPoint("TOPLEFT", 42, -140 - (i-1)*27); row:SetSize(236, 26)
            ns.FieldbookUI.StyleMenuRow(row)
            row.groupDivider=ns.FieldbookUI.EntryDivider(row,1,236)
            row.reviewMark = label(row, "", 16, -6, 10)
            row.reviewMark:SetTextColor(1, 1, 1)
            row.reviewMark:SetWordWrap(false)
            row.text = label(row, "", 28, -6, 203)
            row.text:SetWordWrap(false)
            addNameScroller(row)
            row.killReward=createKillReward(row,1)
            ns.AddBestiaryRowIcons(row,journal)
            row.killReward:SetPoint("RIGHT",row,"RIGHT",-5,0)
            row.unknownMark=row:CreateFontString(nil,"OVERLAY",textFont("GameFontNormalLarge"))
            row.unknownMark:SetPoint("CENTER",row.killReward,"CENTER",0,0)
            row.unknownMark:SetText("?")
            row.unknownMark:SetTextColor(1,0.82,0.14)
            row.unknownMark:SetShadowColor(0,0,0,0.7)
            row.unknownMark:SetShadowOffset(1,-1)
            row.unknownMark:Hide()
            row.skullMark=row:CreateTexture(nil,"OVERLAY")
            row.skullMark:SetPoint("CENTER",row.killReward,"CENTER",0,0);row.skullMark:SetSize(16,16)
            row.skullMark:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
            row.skullMark:Hide()
            row:SetScript("OnClick", function(self) if self.id then choose(self.id) end end)
            row:EnableMouseWheel(true)
            row:SetScript("OnMouseWheel", scrollWheel)
            book.rows[i] = row
        end
        local deleteForm=ui.DeletePanel(book,shell,"Delete creature entry",true)
        deleteForm.title:SetFontObject(textFont("GameFontNormalLarge"))
        book.deleteForm=deleteForm
        book.deleteButton=button(book,"Delete",174,-672,118,function()
            local id=selected;local entry=id and journal.entries[id]
            if not entry then return end
            deleteForm.id,deleteForm.entry=id,entry
            local lead="Permanently delete |cffffff00"..(basicInfo(id).name or ("Encountered creature #"..id)).."|r?"
            deleteForm:Open("Its observations, abilities, notes, damage records and rumours will be removed. This cannot be undone. Earned credit and spending remain.\n\nDeselect this creature before targeting or hovering over it again to restore its entry.",function()
                if selected~=id or journal.entries[id]~=entry then return nil,"Selection changed; nothing deleted." end
                if journal:DeleteEntry(id) then
                    choose(nil);message("Creature entry deleted. Deselect it before targeting or hovering over it again.");return true
                end
                return nil,"Could not delete this entry."
            end,lead)
        end)
        book.shareButton = ui.ShareButton(book, function()
            if sharingWindow then sharingWindow:Open(selected) end
        end)
        if sharingWindow and sharingWindow.OpenComparison then
            book.compareButton=button(book,"Compare",174,-638,118,function() sharingWindow:OpenComparison() end)
            styleSelection(book.compareButton,nil,true)
            sharingWindow:SetComparisonVisibilityCallback(function(shown) book.compareButton:SetSelected(shown) end)
        end
        deleteForm:ClearAllPoints();deleteForm:SetPoint("TOPLEFT",3,-60);deleteForm:SetSize(294,648)
        deleteForm:SetBackdrop(nil)
        deleteForm.paper:Hide()
        deleteForm.title:ClearAllPoints();deleteForm.title:SetPoint("TOPLEFT",34,0);deleteForm.title:SetWidth(255)
        deleteForm.title:SetJustifyH("CENTER")
        deleteForm.scroll:ClearAllPoints();deleteForm.scroll:SetPoint("TOPLEFT",39,-52);deleteForm.scroll:SetSize(230,450)
        deleteForm.body:SetWidth(230);deleteForm.lead:SetWidth(230);deleteForm.description:SetWidth(230)
        deleteForm.confirmationHint:ClearAllPoints();deleteForm.confirmationHint:SetPoint("TOPLEFT",39,-546)
        deleteForm.confirmationHint:SetWidth(250)
        deleteForm.input:ClearAllPoints();deleteForm.input:SetPoint("TOPLEFT",44,-576);deleteForm.input:SetWidth(240)
        deleteForm.confirm:ClearAllPoints();deleteForm.confirm:SetPoint("TOPLEFT",39,-612);deleteForm.confirm:SetWidth(118)
        deleteForm.cancel:ClearAllPoints();deleteForm.cancel:SetPoint("TOPLEFT",171,-612);deleteForm.cancel:SetWidth(118)
        local hiddenForDelete
        local function hideDeleteControls()
            for _,key in ipairs({"pageTitle","search","searchClear","indexButton","listFilterButton",
                "sortButton","creatureScrollBar","indexCount","compareButton","shareButton","deleteButton"}) do
                local control=book[key]
                if control then
                    if hiddenForDelete[control]==nil then hiddenForDelete[control]=control:IsShown() end
                    control:Hide()
                end
            end
            for _,controls in ipairs({book.rows or {},book.letterButtons or {},book.typeButtons or {}}) do
                for _,control in pairs(controls) do
                    if hiddenForDelete[control]==nil then hiddenForDelete[control]=control:IsShown() end
                    control:Hide()
                end
            end
        end
        deleteForm:HookScript("OnShow",function()
            hiddenForDelete={};book.search:ClearFocus();filterMenu:Hide();sortDismiss:Hide()
            book.HideFilterSubmenus();hideDeleteControls()
        end)
        deleteForm:HookScript("OnHide",function()
            if not hiddenForDelete then return end
            for control,shown in pairs(hiddenForDelete) do control:SetShown(shown) end
            hiddenForDelete=nil;refresh()
        end)
        local refreshWithList=refresh
        refresh=function(...)
            refreshWithList(...)
            if hiddenForDelete and deleteForm:IsShown() then hideDeleteControls() end
        end
        book.indexCount = label(book, "* Unlocked", 42, -628, 250, "GameFontHighlightSmall")
        book.indexCount:SetHeight(44)
        book.indexCount:SetJustifyV("MIDDLE")
        book.indexCount:SetTextColor(0.55,0.58,0.58)
        book.indexButton = button(book, "Index", 3, -110, 57, function()
            indexOpen = not indexOpen
            initial=nil; offset=0; refresh()
        end)
        book.indexButton:SetHeight(22)
        book.indexButton:SetNormalFontObject(textFont("GameFontNormalSmall"))
        book.indexButton:SetHighlightFontObject(textFont("GameFontHighlightSmall"))
        styleSelection(book.indexButton)
        -- Index controls must remain above the page's illustration fade textures.
        local indexFrameLevel=math.max(book:GetFrameLevel()+1,shell:GetFrame().titleIcon:GetFrameLevel()-1)
        book.indexButton:SetFrameLevel(indexFrameLevel)
        book.letterButtons = {}
        for i=1,26 do
            local letter = string.char(64+i)
            local tab = button(book, letter, 3, -139-(i-1)*21, 29, function()
                local rows=currentCreatureRows()
                for index,row in ipairs(rows) do
                    if row.name:sub(1,1):upper()==letter then
                        initial=letter;offset=index-1;refresh();break
                    end
                end
            end)
            tab:SetHeight(19)
            -- Extend only the left edge; compensate for the half-pixel shift
            -- in its centre so the letter keeps its original screen position.
            local text=tab:GetFontString()
            if text then text:ClearAllPoints();text:SetPoint("CENTER",tab,"CENTER",0.5,0) end
            tab:SetFrameLevel(indexFrameLevel)
            tab:SetDisabledFontObject(textFont("GameFontDisable"))
            tab.letter=letter; styleSelection(tab)
            tab:Hide()
            book.letterButtons[i]=tab
        end
        return filterMenu,deleteForm,sortDismiss
    end
    local function buildPortrait()
        -- Keep the header visible when the map replaces the detail below it.
        local page=CreateFrame("Frame",nil,book)
        page:SetAllPoints(book)
        book.creaturePage=page
        book.portraitFrame=CreateFrame("Frame",nil,page)
        book.portraitFrame:SetPoint("TOPLEFT",portraitHeaderX-3/book:GetEffectiveScale(),-60+4/book:GetEffectiveScale());book.portraitFrame:SetSize(48,48)
        -- Every creature uses the same copper rim, beneath any dragon overlay.
        book.portraitRings={}
        for i,spec in ipairs({
            {57.75,0.12,0.075,0.035},
            {56.25,0.38,0.23,0.09},
            {54.75,0.76,0.51,0.22},
            {52.5,0.53,0.31,0.11},
            {50.25,0.20,0.115,0.045},
            {48,0.035,0.025,0.015},
        }) do
            local ring=book.portraitFrame:CreateTexture(nil,"BACKGROUND",nil,i-7)
            ring:SetSize(spec[1],spec[1]);ring:SetPoint("CENTER")
            ring:SetColorTexture(spec[2],spec[3],spec[4],1)
            local mask=book.portraitFrame:CreateMaskTexture()
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(ring);ring:AddMaskTexture(mask)
            book.portraitRings[i]=ring
        end
        book.portrait=book.portraitFrame:CreateTexture(nil,"ARTWORK")
        book.portrait:SetAllPoints()
        if type(book.portraitFrame.CreateMaskTexture)=="function" and type(book.portrait.AddMaskTexture)=="function" then
            book.portraitMask=book.portraitFrame:CreateMaskTexture()
            book.portraitMask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
            book.portraitMask:SetAllPoints(book.portrait);book.portrait:AddMaskTexture(book.portraitMask)
        end
        book.portraitUnknown=label(book.portraitFrame,"?",0,-12,48,"GameFontNormalLarge")
        book.portraitUnknown:SetJustifyH("CENTER")
        -- Native target-frame artwork is already separate from the bars and
        -- portrait circle. Mirror it directly; no custom mask is needed.
        book.portraitBorder=book.portraitFrame:CreateTexture(nil,"OVERLAY")
        book.portraitBorder:Hide()
        book.title=page:CreateFontString(nil,"OVERLAY",textFont("GameFontNormalLarge"))
        book.title:SetJustifyH("LEFT")
        book.title:SetTextColor(1,0.82,0.14)
        book.title:SetShadowColor(0,0,0,0.85);book.title:SetShadowOffset(1,-1)
        book.title:SetWordWrap(false)
        book.creatureNotesButton=button(page,"Notes",0,0,58,function()
            if creatureNotes then creatureNotes:Toggle(selected) end
        end)
        book.rumoursButton=button(page,"|cff72d65bRumours|r",0,0,76,function()
            if not book.rumoursButton:IsShown() then return end
            if creatureLocations then
                local expanded=creatureLocations:IsExpanded()
                creatureLocations:SetExpanded(false)
                if expanded and rumoursWindow:IsShown() then return end
            end
            rumoursWindow:Toggle(selected)
        end)
        book.rumoursButton:Hide()
        book.rumoursButton:SetScript("OnEnter",function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText("Rumours")
            GameTooltip:AddLine("Review unverified creature information shared by other players, then verify or reject it.",1,1,1,true)
            GameTooltip:Show()
        end)
        book.rumoursButton:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        book.killCount=label(page,"",720,-57,78,"GameFontHighlightSmall")
        book.killCount:SetJustifyH("RIGHT")
        book.killCount:SetWidth(0) -- Fit the text so the adjacent reward keeps a 3px gap.
        book.killStar=createKillReward(page)
        book.killStar:SetPoint("RIGHT",book.killCount,"LEFT",-3,0)
        local titlePath, titleSize, titleFlags = book.title:GetFont()
        if titlePath and titleSize then book.title:SetFont(titlePath, titleSize + 3, titleFlags) end
        book.titleHover=CreateFrame("Frame",nil,page)
        book.titleHover:SetPoint("TOPLEFT",book.title,"TOPLEFT",0,0)
        book.titleHover:SetPoint("TOPRIGHT",book.title,"TOPRIGHT",0,0)
        book.titleHover:SetHeight(24);book.titleHover.text=book.title
        addNameScroller(book.titleHover,true)
        book.titleHover:SetMouseClickEnabled(false)
        book.titleHover:SetMouseMotionEnabled(true)
        book.summaryArea=CreateFrame("Frame",nil,page)
        book.summaryArea:SetSize(530,45)
        book.summaryArea:SetHyperlinksEnabled(true)
        book.summaryArea:SetScript("OnHyperlinkEnter",function(self,link)
            local index=type(link)=="string" and tonumber(link:match("^afbzone:(%d+)$"))
            local zone=index and book.locationNames and book.locationNames[index]
            if not zone or not selected or not GameTooltip then return end
            GameTooltip:SetOwner(self,"ANCHOR_CURSOR")
            GameTooltip:SetText(zone)
            GameTooltip:AddLine("Observed from subzones:",0.6,0.6,0.6)
            local names=journal:GetSubzones(selected,zone)
            if #names==0 then GameTooltip:AddLine("No subzones recorded.",1,1,1,true) end
            for _,name in ipairs(names) do GameTooltip:AddLine(name,1,1,1,true) end
            local localLevels=zoneLevelText(journal.entries[selected],zone)
            GameTooltip:AddLine(localLevels=="?" and "No level recorded here yet." or
                ("Levels observed here: "..localLevels),1,1,1,true)
            GameTooltip:Show()
        end)
        book.summaryArea:SetScript("OnHyperlinkLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        book.summaryArea:SetScript("OnHide",function() if GameTooltip then GameTooltip:Hide() end end)
        book.summaryMeasure=book:CreateFontString(nil,"OVERLAY",textFont("GameFontHighlight"))
        book.summaryMeasure:SetWordWrap(false); book.summaryMeasure:Hide()
        book.summaryBasicRows,book.summaryCombatRows={},{}
        book.empty = label(book, "", 342, -210, 518)
        local randomEntry=CreateFrame("CheckButton",nil,book,"UICheckButtonTemplate")
        book.randomBestiaryEntryOnOpen=randomEntry
        randomEntry:SetSize(24,24)
        randomEntry:SetPoint("TOPLEFT",book.empty,"BOTTOMLEFT",-3,-16)
        randomEntry.label=label(randomEntry,"Skip this intro and open a random creature each session",28,-5,490)
        randomEntry:SetHitRectInsets(0,-randomEntry.label:GetStringWidth()-4,0,0)
        randomEntry:SetScript("OnClick",function(self)
            if ns.InitializationBlocked then return end
            journal:SetRandomBestiaryEntryOnOpen(self:GetChecked())
            shell.options:Refresh("randomBestiaryEntryOnOpen")
        end)
        book.detail = CreateFrame("Frame", nil, page)
        book.detail:SetPoint("TOPLEFT",0,0); book.detail:SetSize(960,740)
        local detail = book.detail
        book.dataArea=CreateFrame("Frame",nil,detail)
        book.dataArea:SetPoint("TOPLEFT",342,-dataTop)
        book.dataArea:SetSize(593,684-dataTop)
        book.modelBorder=CreateFrame("Frame",nil,detail,"BackdropTemplate")
        book.modelBorder:SetPoint("TOPLEFT",344,-portraitTop); book.modelBorder:SetSize(227,portraitHeight)
        ui.StylePreviewBorder(book.modelBorder,true)
        -- Hiding detail stops native model updates needed by the header portrait.
        -- A sibling layer follows its layout and fades independently of load state.
        book.modelLayer=CreateFrame("Frame",nil,page)
        book.modelLayer:SetAllPoints(detail)
        book.model = CreateFrame("PlayerModel", nil, book.modelLayer)
        book.modelAnimations = ns.CreateBestiaryAnimations and ns.CreateBestiaryAnimations(book.model)
        book.model:SetPoint("TOPLEFT",346,-portraitTop-2); book.model:SetSize(223, portraitHeight-4)
        book.model:SetPortraitZoom(0)
        book.model:SetCamDistanceScale(defaultCameraScale)
        book.model.afbCameraScale=defaultCameraScale
        book.model:EnableMouse(true)
        book.modelUnknown=book.modelBorder:CreateFontString(nil,"OVERLAY",textFont("GameFontNormalLarge"))
        book.modelUnknown:SetPoint("CENTER",book.modelBorder,"CENTER",0,6)
        book.modelUnknown:SetFont(STANDARD_TEXT_FONT,72,"OUTLINE")
        book.modelUnknown:SetText("?")
        book.modelUnknown:SetTextColor(1,0.82,0.14)
        book.modelUnknown:Hide()
        book.sourceTooltip=CreateFrame("Frame",nil,book.modelBorder)
        book.sourceTooltip:SetFrameLevel(book.model:GetFrameLevel()+2)
        book.sourceTooltip:SetPoint("BOTTOMLEFT",book.modelBorder,"BOTTOMLEFT",7,5)
        book.sourceTooltip:SetSize(211,12)
        book.sourceStatus=label(book.sourceTooltip,"",0,0,211,"GameFontHighlightSmall")
        book.sourceStatus:SetTextColor(0.55,0.58,0.58)
        book.sourceStatus:SetHeight(12); book.sourceStatus:SetWordWrap(false)
        book.sourceTooltip:EnableMouse(true)
        book.sourceTooltip:SetScript("OnEnter",function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
            GameTooltip:SetText("Shared information")
            GameTooltip:AddLine(self.text,0.55,0.58,0.58,true)
            GameTooltip:Show()
        end)
        book.sourceTooltip:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        book.tameableBadge=CreateFrame("Button",nil,book.modelBorder,"BackdropTemplate")
        book.tameableBadge:SetSize(24,24);book.tameableBadge:SetPoint("TOPRIGHT",-6,-6)
        book.tameableBadge:SetFrameLevel(book.model:GetFrameLevel()+2)
        book.tameableBadge:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8"})
        book.tameableBadge:SetBackdropColor(0.08,0.06,0.02,1)
        local tameIcon=book.tameableBadge:CreateTexture(nil,"ARTWORK")
        tameIcon:SetPoint("TOPLEFT",3,-3);tameIcon:SetPoint("BOTTOMRIGHT",-3,3)
        tameIcon:SetTexture("Interface\\Icons\\Ability_Hunter_BeastTaming")
        tameIcon:SetTexCoord(0.08,0.92,0.08,0.92)
        book.tameableBadge:SetScript("OnEnter",function(self)
            if GameTooltip then GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText("Tameable");GameTooltip:Show() end
        end)
        book.tameableBadge:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        book.tameableBadge:Hide()
        local rotation, rotating, lastCursorX = defaultModelRotation, false, nil
        local function cursorX()
            local x=GetCursorPosition and GetCursorPosition()
            local scale=UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
            return x and x/scale
        end
        book.model:SetScript("OnMouseDown", function(self)
            if self~=book.model or book.modelPending then return end
            rotation=self.afbRotation or defaultModelRotation
            rotating=true; lastCursorX=cursorX()
        end)
        book.model:SetScript("OnMouseUp", function() rotating=false; lastCursorX=nil end)
        book.model:SetScript("OnUpdate", function(self,elapsed)
            if self~=book.model then return end
            if book.modelPending and not revealEffectModel(book.modelWanted) then
                book.modelRetryElapsed=book.modelRetryElapsed+(elapsed or 0)
                local interval=book.modelAttempts<4 and 0.5 or 5
                if book.modelRetryElapsed>=interval then requestModel() end
            end
            if not detail:IsShown() then return end
            if rotating then
                local x=cursorX()
                if x and lastCursorX then
                    rotation=rotation+(x-lastCursorX)*0.015
                    self.afbRotation=rotation;self:SetRotation(rotation)
                end
                lastCursorX=x
            end
            if book.modelAnimations then
                book.modelAnimations:Update(elapsed,journal.entries[book.modelEntryID],
                    not book.modelPending and modelEligible(book.modelEntryID) and self:IsVisible(),rotating)
            end
        end)
        local function stopModelInteraction()
            rotating=false; lastCursorX=nil
            if book.modelAnimations then book.modelAnimations:Reset() end
        end
        book.model:SetScript("OnHide",stopModelInteraction)
        detail:SetScript("OnHide",stopModelInteraction)
        book.modelCaption = label(book.modelBorder, "", 8, -portraitHeight/2+8, 211, "GameFontHighlightSmall")
        book.modelCaption:SetJustifyH("CENTER")
        book.model:SetScript("OnModelLoaded", function(self,...)
            modelProbe("Reference",book,self,...)
            if self~=book.model then return end
            local call=book.modelCall
            if call then
                if call.phase=="setter" and sourceCurrent(call.source) then
                    call.loaded=true
                    call.display=modelValue(self,"GetDisplayInfo")
                    call.file=modelValue(self,"GetModelFileID")
                end
                return
            end
            -- Never accept an unidentified asynchronous completion, even after
            -- a newer scene has already been shown on this same native frame.
            if book.modelAnimations then book.modelAnimations:Reset() end
            self:SetAlpha(0)
            if not modelEligible(book.modelEntryID) then clearModel();return end
            book.modelPending=true
            if book.modelWanted and book.modelWanted.method=="SetModel" then
                revealEffectModel(book.modelWanted)
                return
            end
            -- One immediate revalidation per request. If it also completes
            -- asynchronously, normal throttled retries handle recovery.
            if book.modelWakeBudget then verifyModel(book.modelWanted) end
        end)
        book.confirm = CreateFrame("Button", nil, detail)
        book.confirm:SetSize(24, 24)
        book.confirm:SetPoint("TOPLEFT",book.modelBorder,"TOPLEFT",6,-6)
        book.confirm:SetFrameLevel(detail:GetFrameLevel() + 5)
        -- One raster texture keeps the shackle, body and keyhole together.
        local lockIcon = book.confirm:CreateTexture(nil, "ARTWORK")
        lockIcon:SetTexture("Interface\\AddOns\\AzerothFieldbook\\Artwork\\BestiaryLock.png")
        lockIcon:SetTexCoord(8/32, 23/32, 7/32, 25/32)
        lockIcon:SetSize(15, 18)
        lockIcon:SetPoint("TOP", 0, -4)
        if lockIcon.SetSnapToPixelGrid then lockIcon:SetSnapToPixelGrid(false) end
        if lockIcon.SetTexelSnappingBias then lockIcon:SetTexelSnappingBias(0) end
        book.confirm.lockIcon = lockIcon
        local lastLockLeft, lastLockTop, lastLockScale
        local function alignLockPixels()
            local left, top, scale = book.confirm:GetLeft(), book.confirm:GetTop(), book.confirm:GetEffectiveScale()
            if type(left) ~= "number" or type(top) ~= "number" or type(scale) ~= "number" or scale <= 0 then return end
            if left == lastLockLeft and top == lastLockTop and scale == lastLockScale then return end
            lastLockLeft, lastLockTop, lastLockScale = left, top, scale
            local width = math.max(1, math.floor(15 * scale + 0.5))
            local height = math.max(1, math.floor(18 * scale + 0.5))
            local x = math.floor((left + book.confirm:GetWidth() / 2) * scale - width / 2 + 0.5)
            local y = math.floor((top - 4) * scale + 0.5)
            lockIcon:ClearAllPoints()
            lockIcon:SetSize(width / scale, height / scale)
            lockIcon:SetPoint("TOPLEFT", book.confirm, "TOPLEFT", x / scale - left, y / scale - top)
        end
        book.confirm:HookScript("OnShow", alignLockPixels)
        book.confirm:HookScript("OnUpdate", alignLockPixels)
        alignLockPixels()
        function book.confirm:SetLockedState(locked, automatic)
            self.locked = locked and true or false
            local r, g, b = self.locked and 0.95 or 0.22, self.locked and 0.12 or 0.22, self.locked and 0.06 or 0.22
            if self.locked and automatic then r,g,b=128/255,208/255,1 end -- [A] cyan: #80d0ff.
            self.lockIcon:SetVertexColor(r, g, b, 1)
        end
        book.confirm:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            GameTooltip:SetText(self.locked and "Unlock this entry" or "Lock this entry")
            local entry=selected and journal.entries[selected]
            if journal:IsEntryAutoLocked(selected) then
                GameTooltip:AddLine("|cff80d0ff[Auto-locked]|r")
            end
            if entry and not entry.confirmed and journal:GetAutoLockEnabled() then
                local remaining=journal:GetAutoLockKills()-(entry.unchangedKills or 0)
                if remaining>0 then
                    GameTooltip:AddLine(remaining..(remaining==1 and " kill" or " kills").." until auto-lock.",0.7,0.7,0.7,true)
                    local line=_G[GameTooltip:GetName().."TextLeft"..GameTooltip:NumLines()]
                    if line and GameTooltipText then
                        local font,size,flags=GameTooltipText:GetFont()
                        if font and size then line:SetFont(font,math.max(1,size-1),flags) end
                    end
                end
            end
            if entry then
                GameTooltip:AddLine("Last reset: "..(entry.autoLockResetReason or "none recorded")..".",0.7,0.7,0.7,true)
            end
            GameTooltip:Show()
        end)
        book.confirm:SetScript("OnLeave", function() GameTooltip:Hide() end)
        book.confirm:SetScript("OnClick", function()
            if selected then
                local entry=journal.entries[selected]
                journal:SetEntryConfirmed(selected,not entry.confirmed)
                refresh()
            end
        end)
        book.confirm:SetLockedState(false)
        book.confirm:Hide()
    end
    local function buildLoot(detail)
        if StaticPopupDialogs then
            StaticPopupDialogs.AZEROTHFIELDBOOK_RESET_LOOT_ITEM={
                text="Reset this item's drop statistics?\n\n%s",
                button1="Reset item",button2=CANCEL,
                OnAccept=function(_,data)
                    if not data or not book.lootScroll:IsVisible() or selected~=data.id
                        or data.view~=lootField(book) or data.combined~=lootPanel.combined or not showsLoot(data.field) then return end
                    if journal:ResetLootItem(data.id,data.field,data.itemID,data.item) then
                        refreshLootControls(journal.entries[selected])
                        refreshLootPanel()
                        if lootSearch.query~="" then lootSearch.dirty=false;refreshSearchResults() end
                    end
                end,
                timeout=0,whileDead=true,hideOnEscape=true,preferredIndex=3,
            }
        end
        book.lootBorder=CreateFrame("Frame",nil,detail,"BackdropTemplate")
        book.lootBorder:SetPoint("TOPLEFT",579,-portraitTop); book.lootBorder:SetSize(346,portraitHeight)
        book.lootBorder:SetBackdrop({bgFile="Interface\\Tooltips\\UI-Tooltip-Background",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=12,insets={left=2,right=2,top=2,bottom=2}})
        book.lootBorder:SetBackdropColor(0.045,0.032,0.018,0.88)
        book.lootBorder:SetBackdropBorderColor(0.36,0.23,0.10,0.48)
        local lootHeading = label(book.lootBorder, "Loot", 13, -9, 268)
        book.lootHeading=lootHeading
        lootHeading:SetWordWrap(false)
        local function updateLootList()
            book.lootScroll:SetVerticalScroll(0)
            refreshLootControls(journal.entries[selected])
            refreshLootPanel()
        end
        local function selectSource(field)
            if StaticPopup_Hide then StaticPopup_Hide("AZEROTHFIELDBOOK_RESET_LOOT_ITEM") end
            book.pickpocketMode=field=="pickpocketLoot"
            book.skinningMode=field=="skinningLoot"
            updateLootList()
        end
        local function sourceButton(field,spellID,fallback,title,tip)
            local control=CreateFrame("Button",nil,book.lootBorder)
            control:SetSize(24,24)
            local api=C_Spell and C_Spell.GetSpellTexture or GetSpellTexture
            local texture
            if type(api)=="function" then
                local ok,value=pcall(api,spellID)
                if ok and not (issecretvalue and issecretvalue(value)) and
                    ((readableNumber(value) and value>0) or (type(value)=="string" and value~="")) then texture=value end
            end
            -- Crop the baked border and let the dark icon corners blend
            -- directly into the loot panel without a square button face.
            local icon=ui.GlowIcon(control,texture or fallback,0.07)
            icon:SetBlendMode("ADD")
            control:SetScript("OnClick",function()
                hideLootMenus()
                if GameTooltip then GameTooltip:Hide() end
                selectSource(lootField(book)==field and "loot" or field)
            end)
            control:SetScript("OnEnter",function(self)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self,"ANCHOR_TOP")
                GameTooltip:SetText(title)
                local back=journal:GetCombinedLoot() and "Click to show all loot sources." or "Click to return to corpse loot."
                GameTooltip:AddLine(self.afbSelected and back or tip,1,1,1,true)
                GameTooltip:Show()
            end)
            local function leave(self)
                if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
            end
            control:SetScript("OnLeave",leave)
            control:SetScript("OnHide",leave)
            control:Hide()
            return control
        end
        book.skinningButton=sourceButton("skinningLoot",8613,"Interface\\Icons\\INV_Misc_Pelt_Wolf_01","Skinning",
            "Click to show only items obtained by skinning this creature.")
        book.pickpocketButton=sourceButton("pickpocketLoot",921,"Interface\\Icons\\INV_Misc_Bag_11","Pickpocket",
            "Click to show only items pickpocketed from this creature.")
        local sort=sortButton(book.lootBorder,0,0,24,"Sort loot\nCount uses total items. Drop chance uses the observed percentage.",function()
            book.lootFilterMenu:Hide()
            local menu=book.lootSortMenu
            menu:Refresh()
            menu:SetShown(not menu:IsShown())
        end)
        book.lootSortButton=sort
        styleSelection(sort,nil,true)
        book.lootSortMenu,book.lootSortChoices=buildSortMenu(sort,{
            {"rarity","Rarity"},{"chance","Drop chance"},{"name","Name"},{"count","Count"},{"itemID","Item ID"},
        },journal.GetLootSort,function(field,descending)
            journal:SetLootSort(field,descending)
            updateLootList()
        end)
        local sortMenu=book.lootSortMenu
        local combined=CreateFrame("CheckButton",nil,sortMenu,"UICheckButtonTemplate")
        book.combinedLootCheck=combined
        combined:SetSize(24,24)
        combined:SetPoint("TOPLEFT",10,-sortMenu:GetHeight()+9)
        combined:SetHitRectInsets(0,-136,0,0)
        combined.label=label(combined,"Show all loot sources",26,-5,136,"GameFontHighlightSmall")
        sortMenu:SetHeight(sortMenu:GetHeight()+27)
        combined:SetChecked(journal:GetCombinedLoot())
        combined:SetScript("OnClick",function(self)
            journal:SetCombinedLoot(self:GetChecked())
            selectSource("loot")
            if lootSearch.query~="" then refreshSearchResults() end
        end)
        combined:SetScript("OnEnter",function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
            GameTooltip:SetText("Show all loot sources")
            GameTooltip:AddLine("Include Skinning and Pickpocket items in Loot. Each source keeps its own drop chance and reset.",1,1,1,true)
            GameTooltip:Show()
        end)
        combined:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        sortMenu:SetPoint("TOPRIGHT",sort,"BOTTOMRIGHT",0,-2)
        ui.DismissOnOutsideClick(sortMenu,sort)
        sortMenu:SetScript("OnShow",function() sort:SetSelected(true);combined:SetChecked(journal:GetCombinedLoot()) end)
        sortMenu:SetScript("OnHide",function() sort:SetSelected(false) end)
        sortMenu:Hide()
        sort:HookScript("OnHide",function() sortMenu:Hide() end)
        book.lootQualityHidden={}
        book.lootFilter=ui.FilterButton(book.lootBorder,0,0,function()
            sortMenu:Hide()
            book.lootFilterMenu:SetShown(not book.lootFilterMenu:IsShown())
        end)
        local filter=book.lootFilter
        filter:ClearAllPoints();filter:SetPoint("RIGHT",sort,"LEFT",-4,0);filter:SetSize(24,24)
        filter:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText("Filter loot quality\nRight-click to reset filters.");GameTooltip:Show()
        end)
        filter:SetScript("OnLeave",function() GameTooltip:Hide() end)
        styleSelection(filter,nil,true)
        local qualityMenu=CreateFrame("Frame",nil,filter,"BackdropTemplate");book.lootFilterMenu=qualityMenu
        qualityMenu:SetPoint("TOPRIGHT",filter,"BOTTOMRIGHT",0,-2);qualityMenu:SetSize(190,218)
        qualityMenu:SetFrameLevel(filter:GetFrameLevel()+30);qualityMenu:EnableMouse(true)
        qualityMenu:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=12,insets={left=2,right=2,top=2,bottom=2}})
        qualityMenu:SetBackdropColor(0.055,0.04,0.022,1)
        local checks={}
        local names={"Poor","Common","Uncommon","Rare","Epic","Legendary"}
        local qualityColors={{0.62,0.62,0.62},{1,1,1},{0.12,1,0},{0,0.44,0.87},{0.64,0.21,0.93},{1,0.5,0}}
        local function updateFilter()
            filter:SetSelected(next(book.lootQualityHidden)~=nil or qualityMenu:IsShown())
            updateLootList()
        end
        filter.ResetFilters=function()
            book.lootQualityHidden={};for _,check in ipairs(checks) do check:SetChecked(true) end
            qualityMenu:Hide();updateFilter()
        end
        for quality=-1,5 do
            local value=quality
            local check=CreateFrame("CheckButton",nil,qualityMenu,"UICheckButtonTemplate")
            check:SetPoint("TOPLEFT",8,-8-(quality+1)*24);check:SetSize(24,24);check:SetChecked(true)
            check.label=label(check,quality==-1 and "Unknown" or names[quality+1],26,-5,140,"GameFontHighlightSmall")
            local color=qualityColors[quality+1] or {0.75,0.8,0.8}
            check.label:SetTextColor(unpack(color))
            check:SetScript("OnClick",function(self)
                book.lootQualityHidden[value]=not self:GetChecked() or nil;updateFilter()
            end)
            checks[#checks+1]=check
        end
        button(qualityMenu,"Show all",12,-182,166,function()
            book.lootQualityHidden={};for _,check in ipairs(checks) do check:SetChecked(true) end;updateFilter()
        end)
        ui.DismissOnOutsideClick(qualityMenu,filter)
        qualityMenu:SetScript("OnShow",function() filter:SetSelected(true) end)
        qualityMenu:SetScript("OnHide",function() filter:SetSelected(next(book.lootQualityHidden)~=nil) end)
        qualityMenu:Hide()
        filter:HookScript("OnHide",function() qualityMenu:Hide() end)
        book:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        book:SetScript("OnEvent",function(_,_,itemID,success)
            if issecretvalue and (issecretvalue(itemID) or issecretvalue(success)) then return end
            if not success or type(itemID) ~= "number" then return end
            if lootSearch.names[itemID] == false then queueLootSearchName(itemID) end
            if not book:IsVisible() then return end
            -- All three views share metadata, even if the item arrived while
            -- a different loot source was selected.
            lootPanel.items[itemID]=nil
            local e = selected and journal.entries[selected]
            for _,key in ipairs(lootFields) do
                local loot=e and e[key]
                if showsLoot(key) and loot and loot.items and loot.items[itemID] then
                    lootPanel.dirty,lootPanel.layoutDirty=true,true
                    break
                end
            end
        end)

        lootHeading:SetTextColor(1.00, 0.82, 0.14)
        local lootScroll=CreateFrame("ScrollFrame",nil,detail,"UIPanelScrollFrameTemplate")
        lootScroll:SetPoint("TOPLEFT",592,-portraitTop-30); lootScroll:SetSize(296,portraitHeight-40)
        book.lootChild=CreateFrame("Frame",nil,lootScroll)
        book.lootChild:SetSize(296,portraitHeight-40); lootScroll:SetScrollChild(book.lootChild)
        ns.AutoHideScrollBar(lootScroll,function() return book.lootChild:GetHeight() end)
        book.lootScroll=lootScroll
        book.lootScrollBar=lootScroll.ScrollBar
        if type(book.lootScrollBar)=="function" then book.lootScrollBar=nil end
        if not book.lootScrollBar and type(lootScroll.GetScrollBar)=="function" then book.lootScrollBar=lootScroll:GetScrollBar() end
        if book.lootScrollBar and type(book.lootScrollBar)~="function" then
            local bar=book.lootScrollBar
            local up,down=bar.ScrollUpButton,bar.ScrollDownButton
            -- Keep all native controls inside the existing panel backdrop.
            -- A separate opaque track creates a seam against its translucent fill.
            local width,inset=16,6
            bar:SetWidth(width)
            for _,arrow in ipairs({up,down}) do
                if arrow and type(arrow)~="function" then
                    arrow:SetSize(width,width)
                    for _,getter in ipairs({"GetNormalTexture","GetPushedTexture","GetDisabledTexture","GetHighlightTexture"}) do
                        local texture=arrow[getter] and arrow[getter](arrow)
                        if texture and type(texture)~="function" then
                            texture:ClearAllPoints();texture:SetAllPoints(arrow)
                        end
                    end
                end
            end
            bar:ClearAllPoints()
            bar:SetPoint("TOPRIGHT",book.lootBorder,"TOPRIGHT",-inset,-inset-width)
            bar:SetPoint("BOTTOMRIGHT",book.lootBorder,"BOTTOMRIGHT",-inset,inset+width)
            if up and type(up)~="function" then
                up:ClearAllPoints();up:SetPoint("BOTTOM",bar,"TOP",0,0)
            end
            if down and type(down)~="function" then
                down:ClearAllPoints();down:SetPoint("TOP",bar,"BOTTOM",0,0)
            end
            local thumb=bar.GetThumbTexture and bar:GetThumbTexture()
            if thumb and type(thumb)~="function" then thumb:SetSize(width,width) end
        end
        local function layoutLootHeader()
            local scrolling=book.lootScrollBar and book.lootScrollBar:IsShown()
            local inset=scrolling and 26 or 6
            sort:ClearAllPoints()
            sort:SetPoint("TOPRIGHT",book.lootBorder,"TOPRIGHT",-inset,-4)
            local left=sort
            local width=book.lootBorder:GetWidth()-inset-20
            if sort:IsShown() then width=width-sort:GetWidth() end
            if filter:IsShown() then left=filter;width=width-filter:GetWidth()-4 end
            for _,control in ipairs({book.pickpocketButton,book.skinningButton}) do
                if control:IsShown() then
                    control:ClearAllPoints()
                    control:SetPoint("RIGHT",left,"LEFT",-4,0)
                    left=control
                    width=width-control:GetWidth()-4
                end
            end
            lootHeading:SetWidth(width)
            if lootPanel.combined then
                lootHeading:SetText("Loot · All sources")
            else
                local field=lootField(book)
                local loot=lootPanel.entry and lootPanel.entry[field]
                local samples=loot and loot.samples or 0
                local source=lootSources[field]
                local noun=source.noun..(samples==1 and "" or "s")
                lootHeading:SetText(source.title.." · "..samples.." observed "..noun)
                local needed=lootHeading.GetUnboundedStringWidth and lootHeading:GetUnboundedStringWidth() or lootHeading:GetStringWidth()
                if needed and needed>width then
                    local title=field=="pickpocketLoot" and "Pickpocket" or source.title
                    lootHeading:SetText(title.." · "..samples.." "..noun)
                end
            end
        end
        book.LayoutLootHeader=layoutLootHeader
        local refreshLootScrollBar=lootScroll.RefreshScrollBar
        function lootScroll:RefreshScrollBar()
            refreshLootScrollBar(self)
            layoutLootHeader()
        end
        if book.lootScrollBar then
            book.lootScrollBar:HookScript("OnShow",layoutLootHeader)
            book.lootScrollBar:HookScript("OnHide",layoutLootHeader)
        end
        layoutLootHeader()
        book.lootRows={}
        book.lootHeaders={}
        book.noLoot=label(book.lootChild,"No item drops observed yet.",3,-3,281,"GameFontHighlightSmall")
        book.noLoot:SetTextColor(0.55,0.58,0.58)
    end
    local function build(content)
        book=content
        book.StyleSelection=styleSelection
        book.dataTab="abilities"
        local filterMenu,deleteForm,sortDismiss=buildIndex()
        buildPortrait()
        local detail=book.detail
        buildLoot(detail)
        local abilityPanel=CreateFrame("Frame",nil,detail)
        abilityPanel:SetAllPoints(detail)
        function abilityPanel.ListHeight(editorOpen)
            return (editorOpen and 528 or 688)-abilityTop
        end
        book.abilityPanel=abilityPanel
        book.abilityCount=label(abilityPanel,"",342,-dataTop,593,"GameFontHighlightSmall")
        book.abilityCount:SetJustifyH("RIGHT")
        book.abilityScroll=CreateFrame("ScrollFrame",nil,abilityPanel,"UIPanelScrollFrameTemplate")
        book.abilityScroll:SetPoint("TOPLEFT",342,-abilityTop)
        book.abilityScroll:SetSize(569,abilityPanel.ListHeight(true))
        book.abilityBody=CreateFrame("Frame",nil,book.abilityScroll)
        book.abilityBody:SetSize(569,book.abilityScroll:GetHeight())
        book.abilityScroll:SetScrollChild(book.abilityBody)
        ns.AutoHideScrollBar(book.abilityScroll,function() return book.abilityBody:GetHeight() end)
        book.abilityScrollBar=book.abilityScroll.ScrollBar
        if book.abilityScrollBar and type(book.abilityScrollBar)~="function" then
            ns.StyleScrollBarTrack(book.abilityScrollBar)
        end
        book.abilities={}
        local function editAbility(id, name, ability)
            if not openAbilityEditor(id) then return end
            if not canLinkSpells() then
                message("Spell linking is available outside combat.")
                return
            end
            book.manualName:SetText(name or "")
            book.manualNote:SetText(ability.note or "")
            book.manualEffects={}
            for effect,enabled in pairs(ability.effects or {}) do if enabled then book.manualEffects[effect]=true end end
            book.effectButton:SetText(effectButtonText(book.manualEffects))
            local reference = ability.spellID and tostring(ability.spellID) or ""
            if ability.spellID and C_Spell and type(C_Spell.GetSpellLink)=="function" then
                local success,link=pcall(C_Spell.GetSpellLink,ability.spellID)
                if success and not (issecretvalue and issecretvalue(link)) and type(link)=="string" then reference=link end
            end
            book.spellLink:SetText(reference)
            message(ability.spellID and "Ability loaded below. Edit its details, then confirm."
                or "Ability loaded below. Add an optional spell ID, link, or name, then confirm.")
            return true
        end
        function book.CreateAbilityRow(i)
            local row=CreateFrame("Frame",nil,book.abilityBody)
            row:SetSize(book.abilityBody:GetWidth(),58)
            row.divider=ns.FieldbookUI.EntryDivider(row,6,569)
            row.tooltipCheck=CreateFrame("CheckButton",nil,row,"UICheckButtonTemplate")
            row.tooltipCheck:SetPoint("TOPLEFT",-2,5); row.tooltipCheck:SetSize(20,20)
            row.tooltipCheck:SetScript("OnClick",function(self)
                if selected and row.name then journal:SetAbilityTooltip(selected,row.name,self:GetChecked() == true); refresh() end
            end)
            row.tooltipCheck:SetMotionScriptsWhileDisabled(true)
            row.tooltipCheck:SetScript("OnEnter",function(self)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
                GameTooltip:SetText("Display on tooltip")
                GameTooltip:Show()
            end)
            row.tooltipCheck:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
            row.icon=row:CreateTexture(nil,"ARTWORK")
            row.icon:SetPoint("TOPLEFT",22,3);row.icon:SetSize(24,24)
            row.icon:Hide()
            row.text = label(row,"",22,0,224)
            row.text:SetWordWrap(true)
            row.text:SetJustifyV("TOP")
            local abilityFont,abilitySize,abilityFlags=row.text:GetFont()
            if abilityFont and abilitySize then row.text:SetFont(abilityFont,abilitySize+3,abilityFlags) end
            row.description=label(row,"",52,-24,510,"GameFontHighlightSmall")
            row.description:SetHeight(24)
            row.description:SetTextColor(1,0.82,0.14)
            row.description:SetWordWrap(true)
            row.description:SetJustifyV("TOP")
            row.note = label(row,"",52,-46,510,"GameFontHighlightSmall")
            row.note:SetHeight(12)
            row.resolve = button(row,"Resolve",254,0,72,function()
                local ok,msg=journal:ResolveAbility(selected,row.name)
                message(msg)
                if ok then refresh() end
            end)
            row.link = button(row,"Edit",322,0,54,function()
                editAbility(selected,row.name,journal.entries[selected].abilities[row.name])
            end)
            row.accept = CreateFrame("Button",nil,row,"UIPanelCloseButton")
            row.accept:SetFrameStrata("MEDIUM");row.accept:SetFrameLevel(row:GetFrameLevel()+1)
            row.accept:SetSize(24,24)
            row.accept:SetPoint("TOPRIGHT",row,"TOPRIGHT",0,-1)
            ns.StyleConfirmButton(row.accept)
            row.accept:SetMotionScriptsWhileDisabled(true)
            row.accept:SetScript("OnEnter",function(self)
                local ability=selected and journal.entries[selected] and journal.entries[selected].abilities[row.name]
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
                GameTooltip:SetText(ability and ability.state=="confirmed" and "Ability confirmed" or "Confirm ability")
                GameTooltip:Show()
            end)
            row.accept:SetScript("OnLeave",function() GameTooltip:Hide() end)
            row.accept:SetScript("OnClick",function()
                journal:SetAbility(selected,row.name,"confirmed"); refresh()
            end)
            row.reject = CreateFrame("Button",nil,row,"UIPanelCloseButton")
            row.reject:SetFrameStrata("MEDIUM");row.reject:SetFrameLevel(row:GetFrameLevel()+1)
            row.reject:SetSize(24,24)
            local rejectCover=row.reject:CreateTexture(nil,"OVERLAY")
            rejectCover:SetPoint("TOPLEFT",6,-6);rejectCover:SetPoint("BOTTOMRIGHT",-6,6)
            rejectCover:SetColorTexture(0.13,0.025,0.015,1)
            row.reject.cover=rejectCover
            local dash=row.reject:CreateTexture(nil,"OVERLAY",nil,1)
            dash:SetSize(10,3);dash:SetPoint("CENTER",0,0)
            dash:SetColorTexture(1,0.82,0.14,1)
            row.reject.dash=dash
            row.reject:SetScript("OnEnter",function(self)
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
                GameTooltip:SetText(self.tooltipText)
                GameTooltip:Show()
            end)
            row.reject:SetScript("OnLeave",function() GameTooltip:Hide() end)
            row.reject:SetScript("OnClick",function()
                local a=journal.entries[selected].abilities[row.name]
                if a.state=="rejected" then
                    if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(row.reject) then GameTooltip:Hide() end
                    journal:RemoveAbility(selected,row.name)
                    message("Ability removed from this entry.")
                else journal:SetAbility(selected,row.name,"rejected") end
                refresh()
            end)
            row.reject:SetPoint("TOPRIGHT",row.accept,"TOPLEFT",-6,0)
            row.link:ClearAllPoints(); row.link:SetPoint("TOPRIGHT",row.reject,"TOPLEFT",-6,1)
            row.resolve:ClearAllPoints(); row.resolve:SetPoint("TOPRIGHT",row.link,"TOPLEFT",-6,0)
            row.tooltipArea=CreateFrame("Frame",nil,row)
            row.tooltipArea:EnableMouse(true)
            row.tooltipArea:SetScript("OnEnter",function(self)
                local ability=selected and journal.entries[selected] and journal.entries[selected].abilities[row.name]
                if not ability then return end
                if GameTooltip and type(GameTooltip.SetOwner)=="function" and type(GameTooltip.SetSpellByID)=="function" then
                    pcall(GameTooltip.SetOwner,GameTooltip,self,"ANCHOR_CURSOR")
                    local ok
                    if ns.SetObservedSpellTooltip then ok=ns.SetObservedSpellTooltip(GameTooltip,ability.spellID,row.name,self,"ANCHOR_CURSOR")
                    elseif type(ability.spellID)=="number" then ok=pcall(GameTooltip.SetSpellByID,GameTooltip,ability.spellID) end
                    if ok then
                        if ability.playerLossOfControl and type(GameTooltip.AddLine)=="function" then
                            GameTooltip:AddLine("[A] Automatically attributed from a Loss of Control effect observed on the player. The matching player aura identified this creature as its source.",0.5,0.82,1,true)
                        end
                        if ability.origin == "Automatic buff observation" and type(GameTooltip.AddLine)=="function" then
                            GameTooltip:AddLine("[A] Automatically recorded from a readable buff outside combat. Observed on this creature; caster may be unknown.",0.5,0.82,1,true)
                        elseif ability.origin == "Automatic cast observation" and type(GameTooltip.AddLine)=="function" then
                            GameTooltip:AddLine("[A] Automatically recorded from this creature's readable cast spell ID. A cast may be interrupted before completion.",0.5,0.82,1,true)
                        end
                        if ability.spellID and journal:GetSpellIDTooltips() and type(GameTooltip.AddLine)=="function" then
                            GameTooltip:AddLine("Spell ID: " .. ability.spellID,1,0.82,0)
                        end
                        if type(GameTooltip.Show)=="function" then GameTooltip:Show() end
                    end
                end
            end)
            row.tooltipArea:SetScript("OnLeave",function()
                if GameTooltip and type(GameTooltip.Hide)=="function" then GameTooltip:Hide() end
            end)
            book.abilities[i]=row
            return row
        end
        local abilityEditor=CreateFrame("Frame",nil,abilityPanel)
        abilityEditor:SetAllPoints(abilityPanel)
        book.abilityEditor=abilityEditor
        local editorToggle=ui.CollapseButton(abilityPanel,593,142)
        book.abilityEditorToggle=editorToggle
        editorToggle:SetScript("OnClick",function()
            journal:SetAbilityEditorCollapsed(not journal:IsAbilityEditorCollapsed())
            refresh()
        end)
        label(abilityEditor,"Ability name you experienced",342,-549,251,"GameFontHighlightSmall")
        label(abilityEditor,"Effects |cff999999(optional)|r",608,-549,268,"GameFontHighlightSmall")
        book.manualName=edit(abilityEditor,348,-567,244,100)
        book.manualEffects={}
        book.effectButton=button(abilityEditor,"Choose effects",614,-567,321,function() book.effectPicker:SetShown(not book.effectPicker:IsShown()); book.refreshEffectPicker() end)
        label(abilityEditor,"Field note |cff999999(optional)|r",342,-590,559,"GameFontHighlightSmall")
        book.manualNote=edit(abilityEditor,348,-609,587,300)
        label(abilityEditor,"Optional spell ID, link, or partial name |cff999999(out of combat)|r",342,-637,559,"GameFontHighlightSmall")
        book.spellLink=edit(abilityEditor,348,-656,284,255)
        if ns.CreateDetectedAbilityHint then
            book.detectedAbility=ns.CreateDetectedAbilityHint(abilityEditor,journal)
            book.detectedAbility:SetPoint("TOPLEFT",342,-684)
        end
        setupSpellLookup(book,journal,message,function()
            local ok,msg=journal:AddManual(selected,book.manualName:GetText(),book.manualNote:GetText(),book.spellLink:GetText(),book.manualEffects)
            message(msg)
            if ok then book.manualName:SetText(""); book.manualNote:SetText(""); book.spellLink:SetText(""); book.manualEffects={}; book.effectButton:SetText("Choose effects"); refresh() end
        end)
        local area=book.dataArea
        local function dataPanel(name)
            local panel=CreateFrame("Frame",name,area)
            panel:SetPoint("TOPLEFT",0,0)
            panel:SetSize(area:GetWidth(),area:GetHeight())
            panel:Hide()
            return panel
        end
        book.beastLoreButton=button(book.creaturePage,"Known Beast Lore",0,0,142,function()
            book.RefreshDataTab(journal.entries[selected],book.dataTab=="lore" and book.entryTab or "lore")
        end)
        styleSelection(book.beastLoreButton,nil,true)
        book.beastLoreButton:Hide()
        local beastLore=dataPanel("AzerothFieldbookKnownBeastLore")
        beastLore:SetScript("OnHide",function(self) self.recipient:ClearFocus() end)
        label(beastLore,"Known Beast Lore",0,0,300,"GameFontNormalLarge"):SetTextColor(1,0.82,0.14)
        beastLore.provenance=label(beastLore,"",0,-24,593,"GameFontHighlightSmall")
        local loreBorder=CreateFrame("Frame",nil,beastLore,"BackdropTemplate")
        loreBorder:SetPoint("TOPLEFT",0,-45);loreBorder:SetSize(593,166)
        loreBorder:SetBackdrop({bgFile="Interface\\Tooltips\\UI-Tooltip-Background",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=12,insets={left=2,right=2,top=2,bottom=2}})
        loreBorder:SetBackdropColor(0.045,0.032,0.018,0.88)
        loreBorder:SetBackdropBorderColor(0.36,0.23,0.10,0.48)
        beastLore.area=CreateFrame("ScrollFrame",nil,beastLore,"UIPanelScrollFrameTemplate")
        beastLore.area:SetPoint("TOPLEFT",12,-55);beastLore.area:SetSize(553,146)
        beastLore.body=CreateFrame("Frame",nil,beastLore.area);beastLore.body:SetSize(553,146)
        beastLore.area:SetScrollChild(beastLore.body)
        ns.AutoHideScrollBar(beastLore.area,function() return beastLore.body:GetHeight() end)
        beastLore.content=label(beastLore.body,"",2,-2,543,"GameFontHighlightSmall")
        beastLore.content:SetSpacing(3)
        label(beastLore,"Recipient's full name (including surname)",0,-219,593,"GameFontHighlightSmall")
        beastLore.recipient=edit(beastLore,6,-238,330,100)
        beastLore.status=label(beastLore,"Free to send • 0 Knowledge",0,-272,593,"GameFontHighlightSmall")
        beastLore.send=button(beastLore,"Send Beast Lore",357,-238,190,function()
            local captured,err=ns.SharingReport.CaptureLore(journal,selected)
            local tx
            if captured and journal.sharing then tx,err=journal.sharing:Start(captured,beastLore.recipient:GetText(),{}) end
            beastLore.status:SetText(tx and "Offer sent. Waiting for acceptance • 0 Knowledge" or err or "Sharing is unavailable.")
            beastLore.recipient:ClearFocus()
            if tx and sharingWindow then sharingWindow:Open(selected) end
        end)
        beastLore.recipient:SetScript("OnEnterPressed",function(self) self:ClearFocus();beastLore.send:Click() end)
        book.beastLore=beastLore
        -- Tab selection is independent of editing permissions. A locked or
        -- shared entry still has the same six readable pages.
        book.dataTabs=ui.TabRow(detail,342,-tabTop,{
            {"locations","Locations",91},{"abilities","Recorded Abilities",148},
            {"offenses","Offenses",86},{"defenses","Defenses",87},
            {"behaviour","Behaviour",97},{"damage","Damage",79},
        },function(key) book.SelectDataTab(key) end)
        book.dataTabs[book.dataTab]:SetSelected(true)
        book.creatureLocationsButton=book.dataTabs.locations
        book.offenseButton=book.dataTabs.offenses
        book.defenseButton=book.dataTabs.defenses
        book.behaviourButton=book.dataTabs.behaviour
        book.message=label(detail,"",342,-716,593,"GameFontHighlightSmall")
        book.message:SetHeight(18); book.message:SetJustifyV("TOP")
        if ns.BestiaryCombatLog then
            local drawer, toggle=ns.BestiaryCombatLog:CreateDrawer(book,shell:GetFrame(),journal,function(id)
                if id~=selected then choose(id,true) end
            end,function(observed)
                local id, name = observed.creatureID, observed.spellName
                local entry=journal.entries[id]
                if not entry then return end
                if book.manualName:GetText()~="" or book.manualNote:GetText()~="" or book.spellLink:GetText()~="" or next(book.manualEffects) then
                    openAbilityEditor(selected)
                    message("Finish or clear the current ability edit before loading another observation.")
                    return
                end
                local ability = {spellID=observed.spellID}
                for key, known in pairs(entry.abilities) do
                    if observed.spellID and known.spellID==observed.spellID then name,ability=key,known;break end
                end
                local named = name and entry.abilities[name]
                if named and not named.spellID then
                    ability = {spellID=observed.spellID, note=named.note, effects=named.effects}
                elseif named and not observed.spellID then
                    if not openAbilityEditor(id) then return end
                    message("This name already has a linked ability. Choose the spell variant in the editor.")
                    return
                end
                if editAbility(id,name,ability) and (not observed.kind or observed.kind=="buff") then
                    message("Check that this creature used the ability before confirming. A buff can come from another creature.")
                end
            end)
            book.combatLog, book.combatLogButton=drawer, toggle
            -- The footer belongs to the section, including the expanded map.
            toggle:SetFrameLevel(abilityEditor:GetFrameLevel()+2)
        end
        local lastAnchor
        local function layoutAbilityFooter()
            local editing=abilityEditor:IsVisible()
            local anchor=editing and book.confirmAbilityButton or editorToggle
            if anchor==lastAnchor then return end
            lastAnchor=anchor
            editorToggle:SetPoint("TOPLEFT",342,-abilityTop-abilityPanel.ListHeight(editing))
            local toggle=book.combatLogButton
            if toggle then
                toggle:ClearAllPoints()
                toggle:SetPoint("LEFT",anchor,"RIGHT",8,0)
                editorToggle:SetWidth(editing and 593 or (593-toggle:GetWidth()-8))
            end
        end
        editorToggle.UpdatePlacement=layoutAbilityFooter
        for _,control in ipairs({abilityEditor,abilityPanel}) do
            control:HookScript("OnShow",layoutAbilityFooter)
            control:HookScript("OnHide",layoutAbilityFooter)
        end
        layoutAbilityFooter()
        local effectPicker=CreateFrame("Frame",nil,UIParent,"BackdropTemplate")
        effectPicker:SetSize(560,673); effectPicker:SetPoint("CENTER",book,"CENTER"); effectPicker:SetFrameStrata("FULLSCREEN_DIALOG")
        effectPicker:SetBackdrop({edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",edgeSize=24})
        effectPicker:EnableMouse(true)
        effectPicker:SetMovable(true)
        effectPicker:SetClampedToScreen(true)
        effectPicker:RegisterForDrag("LeftButton")
        effectPicker:SetScript("OnDragStart",function(self) self:StartMoving() end)
        effectPicker:SetScript("OnDragStop",function(self) self:StopMovingOrSizing() end)
        effectPicker:SetScript("OnHide",function(self) self:StopMovingOrSizing() end)
        local effectPaper=effectPicker:CreateTexture(nil,"BACKGROUND",nil,1)
        effectPaper:SetPoint("TOPLEFT",effectPicker,"TOPLEFT",6,-6); effectPaper:SetPoint("BOTTOMRIGHT",effectPicker,"BOTTOMRIGHT",-6,6)
        effectPaper:SetTexture("Interface\\AddOns\\AzerothFieldbook\\Artwork\\ParchmentBook.png")
        effectPaper:SetTexCoord(0,1,0,1)
        shell:AddBackgroundLayer(effectPaper, 0.504,0.504,0.48888)
        label(effectPicker,"Effects",25,-25,350,"GameFontNormalLarge"):SetTextColor(1,0.82,0.14)
        label(effectPicker,"Choose every effect you personally observed for this ability.",25,-54,470,"GameFontHighlightSmall")
        cornerClose(effectPicker)
        local leftX,rightX=25,290
        label(effectPicker,"Control",leftX,-83,220,"GameFontHighlightSmall")
        label(effectPicker,"Combat",rightX,-83,220,"GameFontHighlightSmall")
        effectPicker.effectButtons={}
        local function addEffect(name,x,y)
            local control=button(effectPicker,"",x,y,235,function()
                book.manualEffects[name]=not book.manualEffects[name]
                book.refreshEffectPicker()
            end)
            control.effectName=name; effectPicker.effectButtons[#effectPicker.effectButtons+1]=control
        end
        for i,name in ipairs(effectGroups[1][2]) do addEffect(name,leftX,-105-(i-1)*23) end
        for i,name in ipairs(effectGroups[2][2]) do addEffect(name,rightX,-105-(i-1)*23) end
        -- Both right-column subsection headings have 17px above them.
        label(effectPicker,"Dispel type",rightX,-353,220,"GameFontHighlightSmall")
        for i,name in ipairs(effectGroups[3][2]) do addEffect(name,rightX,-375-(i-1)*23) end
        label(effectPicker,"School resistance",leftX,-485,235,"GameFontHighlightSmall")
        label(effectPicker,"School immunity",rightX,-485,235,"GameFontHighlightSmall")
        for i, school in ipairs(magicSchools) do
            addEffect(school.name .. " Resistance",leftX,-507-(i-1)*23)
            addEffect(school.name .. " Immunity",rightX,-507-(i-1)*23)
        end
        book.refreshEffectPicker=function()
            for _,control in ipairs(effectPicker.effectButtons) do
                local selected=book.manualEffects[control.effectName]==true
                control:SetText(control.effectName)
                control:SetAlpha(selected and 1 or 0.45)
            end
            book.effectButton:SetText(effectButtonText(book.manualEffects))
        end
        effectPicker:Hide(); book.effectPicker=effectPicker

        local function observationPanel(name,title,description)
            local panel=dataPanel(name)
            panel.title=label(panel,title,0,0,300,"GameFontNormalLarge")
            panel.title:SetTextColor(1,0.82,0.14)
            panel.readOnly=label(panel,"",284,-3,309,"GameFontHighlightSmall")
            panel.readOnly:SetJustifyH("RIGHT")
            panel.readOnly:SetTextColor(0.8,0.72,0.52)
            label(panel,description,0,-25,593,"GameFontHighlightSmall")
            return panel
        end
        local offensePicker=observationPanel("AzerothFieldbookBestiaryOffenses","Observed offenses",
            "Select each magic school you have seen this creature cast.")
        offensePicker.schoolButtons={}
        local refreshOffensePicker
        for i,school in ipairs(magicSchools) do
            local schoolName,schoolColor=school.name,school.color
            local column=(i-1)%2
            local row=math.floor((i-1)/2)
            local control
            control=button(offensePicker,"",8+column*294,-72-row*68,283,function()
                journal:SetOffense(selected,schoolName,not control.afbSelected)
                refresh()
            end)
            control:SetHeight(40)
            styleSelection(control,nil,true)
            control.mark=control:CreateTexture(nil,"OVERLAY")
            control.mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            control.mark:SetSize(24,24);control.mark:SetPoint("LEFT",10,0)
            control.schoolName=schoolName; control.schoolColor=schoolColor
            offensePicker.schoolButtons[#offensePicker.schoolButtons+1]=control
        end
        refreshOffensePicker=function()
            local entry=selected and journal.entries[selected]
            local inferred=journal:GetInferredOffenses(selected)
            for _,control in ipairs(offensePicker.schoolButtons) do
                local automatic=inferred and inferred[control.schoolName]
                local enabled=automatic or (entry and type(entry.offenses)=="table" and entry.offenses[control.schoolName] == true)
                control:SetText("|cff"..control.schoolColor..control.schoolName.."|r"..(automatic and " |cff80d0ff(inferred)|r" or ""))
                control:SetSelected(enabled==true)
                control.mark:SetShown(enabled==true)
                control:SetAlpha(enabled and 1 or 0.55);control:SetEnabled(canEdit(entry))
            end
        end
        offensePicker:RegisterEvent("SPELL_TEXT_UPDATE")
        offensePicker:SetScript("OnEvent",function(self)
            if self:IsVisible() and journal:GetInferSpellOffenses() then refreshOffensePicker() end
        end)
        book.offensePicker=offensePicker;book.refreshOffensePicker=refreshOffensePicker

        local checkTextures={"GetNormalTexture","GetCheckedTexture","GetDisabledTexture","GetDisabledCheckedTexture"}
        local function showTraitCheck(control,checked,editable)
            control:SetChecked(checked)
            control:SetEnabled(editable)
            control:SetAlpha(editable and 1 or 0.45)
            for _,getter in ipairs(checkTextures) do
                local texture=control[getter] and control[getter](control)
                if texture then texture:SetDesaturated(not editable) end
            end
        end
        local defensePicker=observationPanel("AzerothFieldbookBestiaryDefenses","Observed defenses",
            "Unmarked defenses are unknown.")
        for _,spec in ipairs({{"School",0,80,"LEFT"},{"Resistant",82,80,"CENTER"},{"Immune",164,72,"CENTER"},{"Effect immunities",257,330,"LEFT"}}) do
            local heading=label(defensePicker,spec[1],spec[2],-53,spec[3],"GameFontHighlightSmall")
            heading:SetJustifyH(spec[4]);heading:SetTextColor(1,0.82,0.14)
            local font,size,flags=heading:GetFont()
            if font and size then heading:SetFont(font,size+2,flags) end
        end
        defensePicker.rows={}
        local refreshDefensePicker
        for i,school in ipairs(magicSchools) do
            local schoolName,schoolColor=school.name,school.color
            local y=-76-(i-1)*36
            local schoolLabel=label(defensePicker,"|cff"..schoolColor..schoolName.."|r",0,y-5,82)
            local resistant=CreateFrame("CheckButton",nil,defensePicker,"UICheckButtonTemplate")
            resistant:SetPoint("TOPLEFT",110,y); resistant:SetSize(24,24)
            local immune=CreateFrame("CheckButton",nil,defensePicker,"UICheckButtonTemplate")
            immune:SetPoint("TOPLEFT",188,y); immune:SetSize(24,24)
            resistant:SetScript("OnClick",function(self) journal:SetResistance(selected,schoolName,self:GetChecked()==true); refresh() end)
            immune:SetScript("OnClick",function(self) journal:SetImmunity(selected,schoolName,self:GetChecked()==true); refresh() end)
            defensePicker.rows[#defensePicker.rows+1]={ schoolName=schoolName, label=schoolLabel, resistant=resistant, immune=immune }
        end
        -- Keep all twenty effects in view alongside the school observations.
        defensePicker.effectRows={}
        for i,name in ipairs(ns.BestiaryImmunityEffects) do
            local effect=name
            local x=257+((i-1)%2)*169
            local y=-73-math.floor((i-1)/2)*22
            local control=CreateFrame("CheckButton",nil,defensePicker,"UICheckButtonTemplate")
            control:SetPoint("TOPLEFT",x,y);control:SetSize(22,22)
            local text=label(defensePicker,effect,x+24,y-4,143,"GameFontHighlightSmall")
            control:SetScript("OnClick",function(self)
                journal:SetImmunity(selected,effect,self:GetChecked()==true);refresh()
            end)
            control:SetMotionScriptsWhileDisabled(true)
            control:SetScript("OnEnter",function(self)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText(effect.." immunity")
                local expected=journal:GetExpectedImmunities(selected)
                GameTooltip:AddLine(expected[effect] and "Expected from creature type; not verified for this creature in Forever. Uncheck to override."
                    or "Your recorded immunity. Unmarked means unknown, not susceptible.",1,1,1,true)
                GameTooltip:Show()
            end)
            control:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
            defensePicker.effectRows[#defensePicker.effectRows+1]={name=effect,control=control,text=text}
        end
        refreshDefensePicker=function()
            local entry=selected and journal.entries[selected]
            local editable=canEdit(entry)
            for _,row in ipairs(defensePicker.rows) do
                showTraitCheck(row.resistant,entry and type(entry.resistances)=="table" and entry.resistances[row.schoolName] == true,editable)
                showTraitCheck(row.immune,entry and type(entry.immunities)=="table" and entry.immunities[row.schoolName] == true,editable)
            end
            local expected=journal:GetExpectedImmunities(selected)
            for _,row in ipairs(defensePicker.effectRows) do
                row.text:SetText(row.name..(expected[row.name] and " [Type]" or ""))
                showTraitCheck(row.control,expected[row.name] or (entry and entry.immunities and entry.immunities[row.name]==true),editable)
            end
        end
        book.defensePicker=defensePicker;book.refreshDefensePicker=refreshDefensePicker

        local behaviourPicker=observationPanel("AzerothFieldbookBestiaryBehaviour","Observed behaviour",
            "Mark the behaviours you have seen. Blue [A] marks an automatic observation.")
        local behaviourEvidence = {
            monsterEmote = {
                ["Flees at low health"]="this creature's flee emote",
                ["Calls allies"]="this creature's call for help emote",
                Enrages="this creature's enrage emote",
            },
            observedSpell = { Enrages="an observed Enrage cast or buff (spell ID 8599)" },
        }
        local behaviourGroups={
            { "Combat style", { "Melee", "Ranged", "Caster" } },
            { "Traits", { "Flees at low health", "Calls allies", "Patrols", "Summons", "Heals", "Enrages", "Stealths", "Interrupts" } },
        }
        behaviourPicker.controls={}
        local refreshBehaviourPicker
        local groupY={-62,-145}
        for groupIndex,group in ipairs(behaviourGroups) do
            local heading=label(behaviourPicker,group[1],4,groupY[groupIndex],180,"GameFontHighlightSmall")
            local headingFont,headingSize,headingFlags=heading:GetFont()
            if headingFont and headingSize then heading:SetFont(headingFont,headingSize+2,headingFlags) end
            heading:SetTextColor(1,0.82,0.14)
            for i,name in ipairs(group[2]) do
                local columns=groupIndex==1 and 3 or 2
                local x=4+((i-1)%columns)*(columns==3 and 196 or 294)
                local y=groupY[groupIndex]-24-math.floor((i-1)/columns)*32
                local control=CreateFrame("CheckButton",nil,behaviourPicker,"UICheckButtonTemplate")
                control:SetPoint("TOPLEFT",x,y); control:SetSize(24,24)
                control.behaviourName=name
                control.text=label(behaviourPicker,name,x+28,y-5,columns==3 and 164 or 262,"GameFontHighlightSmall")
                local checkboxFont,checkboxSize,checkboxFlags=control.text:GetFont()
                if checkboxFont and checkboxSize then control.text:SetFont(checkboxFont,checkboxSize+1,checkboxFlags) end
                control:SetScript("OnClick",function(self)
                    journal:SetBehaviour(selected,self.behaviourName,self:GetChecked()==true)
                    refresh()
                end)
                control:SetMotionScriptsWhileDisabled(true)
                control:SetScript("OnEnter",function(self)
                    if GameTooltip then
                        local entry=selected and journal.entries[selected]
                        local automatic=entry and entry.behaviourSources and entry.behaviourSources[self.behaviourName]
                        local sources=behaviourEvidence[automatic]
                        local evidence=sources and sources[self.behaviourName] or "a creature observation"
                        GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText(self.behaviourName)
                        GameTooltip:AddLine(automatic and ("[A] Automatically recorded from "..evidence..".")
                            or "A personal behaviour record.",automatic and 0.5 or 1,automatic and 0.82 or 1,1,true)
                        if self:IsEnabled() then
                            GameTooltip:AddLine("Uncheck to remove the mark for now. Fresh automatic evidence will restore it. Previously observed behaviours keep their [A] provenance when rechecked.",0.7,0.7,0.7,true)
                        end
                        GameTooltip:Show()
                    end
                end)
                control:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
                control:SetScript("OnHide",function() if GameTooltip then GameTooltip:Hide() end end)
                behaviourPicker.controls[#behaviourPicker.controls+1]=control
            end
        end
        refreshBehaviourPicker=function()
            local entry=selected and journal.entries[selected]
            local editable=canEdit(entry)
            for _,control in ipairs(behaviourPicker.controls) do
                showTraitCheck(control,entry and type(entry.behaviours)=="table" and entry.behaviours[control.behaviourName] == true,editable)
                control.text:SetText(entry and behaviourText(entry,control.behaviourName) or control.behaviourName)
            end
        end
        book.behaviourPicker=behaviourPicker;book.refreshBehaviourPicker=refreshBehaviourPicker

        local damagePanel=dataPanel()
        book.damagePanel=damagePanel
        book.damageHeading=label(damagePanel,"Damage taken",0,-3,364,"GameFontNormalLarge")
        book.damageHeading:SetTextColor(1,0.82,0.14)
        book.damageButton=button(damagePanel,"Record damage taken",388,0,205,function()
            book.ShowDamageView(not book.damageForm:IsShown() and "record" or nil)
        end)
        styleSelection(book.damageButton,nil,true)
        book.damageButton:Hide()
        book.damageScroll=CreateFrame("ScrollFrame",nil,damagePanel,"UIPanelScrollFrameTemplate")
        book.damageScroll:SetPoint("TOPLEFT",0,-38);book.damageScroll:SetSize(565,area:GetHeight()-40)
        book.damageChild=CreateFrame("Frame",nil,book.damageScroll)
        book.damageChild:SetSize(565,book.damageScroll:GetHeight())
        book.damageScroll:SetScrollChild(book.damageChild)
        ns.AutoHideScrollBar(book.damageScroll,function() return book.damageChild:GetHeight() end)
        book.damageRows={}
        local empty=CreateFrame("Frame",nil,book.damageChild)
        book.noDamage=empty
        empty:SetPoint("CENTER",book.damageChild,"CENTER",(damagePanel:GetWidth()-book.damageChild:GetWidth())/2,0)
        empty:SetWidth(456)
        empty.title=label(empty,"No damage recorded yet.",0,0,456,"GameFontNormalLarge")
        empty.title:SetJustifyH("CENTER");empty.title:SetTextColor(1,0.82,0.14)
        empty.guide=label(empty,"",0,0,456,"GameFontHighlight")
        empty.guide:ClearAllPoints();empty.guide:SetPoint("TOP",empty.title,"BOTTOM",0,-14)
        empty.guide:SetTextColor(1,1,1);empty.guide:SetWordWrap(true)
        local function damageView(name,description)
            local panel=CreateFrame("Frame",name,damagePanel)
            panel:SetPoint("TOPLEFT",0,-36);panel:SetSize(593,area:GetHeight()-36)
            label(panel,description,0,0,593,"GameFontHighlightSmall")
            panel:Hide()
            return panel
        end
        local form=damageView(nil,"Same-level observations are recommended. Other levels are welcome.\nHits depend on your armor and buffs. Record your level at the time.")
        label(form,"Player level",4,-64,126); label(form,"Creature level",151,-64,136)
        label(form,"Smallest hit",308,-64,132); label(form,"Largest hit",456,-64,132)
        local playerLevel=edit(form,10,-88,124,4)
        form.playerLevel=playerLevel
        local selectedLevel
        local level=CreateFrame("Frame",nil,form,"UIDropDownMenuTemplate")
        level:SetPoint("TOPLEFT",136,-85)
        if UIDropDownMenu_SetWidth then UIDropDownMenu_SetWidth(level,110) end
        if UIDropDownMenu_Initialize then
            UIDropDownMenu_Initialize(level,function(_,menuLevel)
                local entry=selected and journal.entries[selected]
                if not entry or not entry.levelMin then return end
                for value=entry.levelMin,entry.levelMax do
                    local info=UIDropDownMenu_CreateInfo()
                    info.text=tostring(value); info.checked=value==selectedLevel
                    info.func=function() selectedLevel=value; UIDropDownMenu_SetText(level,tostring(value)) end
                    UIDropDownMenu_AddButton(info,menuLevel)
                end
            end)
        end
        local low=edit(form,314,-88,124,9)
        local high=edit(form,462,-88,124,9)
        button(form,"Confirm observation",4,-136,284,function()
            if not form:IsShown() or not canEdit(journal.entries[selected]) then return end
            local ok,msg=journal:AddDamage(selected,selectedLevel,low:GetText(),high:GetText(),playerLevel:GetText())
            if ok then book.ShowDamageView() end
            message(msg); refresh()
        end)
        button(form,"Cancel",304,-136,284,function() book.ShowDamageView() end)
        book.damageForm=form
        local function startDamageRecord()
            local ok,currentLevel=pcall(UnitLevel,"player")
            if not ok or (issecretvalue and issecretvalue(currentLevel)) or type(currentLevel)~="number" or currentLevel<=0 then currentLevel=nil end
            playerLevel:SetText(currentLevel and tostring(currentLevel) or "")
            local entry=selected and journal.entries[selected]
            selectedLevel=entry and entry.levelMin or nil
            if UIDropDownMenu_SetText then UIDropDownMenu_SetText(level,selectedLevel and tostring(selectedLevel) or "No observed level") end
        end
        local notesForm=damageView("AzerothFieldbookBestiaryDamageNotes",
            "Each row is one observation. Removing it recalculates the displayed range.")
        notesForm.rows={}
        for i=1,6 do
            local row=CreateFrame("Frame",nil,notesForm)
            row:SetPoint("TOPLEFT",0,-29-(i-1)*32);row:SetSize(593,30)
            row.text=label(row,"",4,-6,474)
            row.remove=button(row,"Remove",487,-1,106,function()
                if notesForm:IsShown() and canEdit(row.entry) and row.owner==selected and row.entry==journal.entries[selected]
                    and row.level==book.notesLevel and row.noteIndex
                    and journal:DamageNotes(row.owner,row.level)[row.noteIndex]==row.observation then
                    journal:RemoveDamageNote(row.owner,row.level,row.noteIndex)
                    refresh()
                end
            end)
            notesForm.rows[i]=row
        end
        notesForm.previous=button(notesForm,"Previous",0,-230,105,function() noteOffset=math.max(0,noteOffset-6);refreshDamageNotes() end)
        notesForm.next=button(notesForm,"Next",113,-230,105,function() noteOffset=noteOffset+6;refreshDamageNotes() end)
        notesForm.back=button(notesForm,"Back to damage",405,-230,188,function() book.ShowDamageView() end)
        refreshDamageNotes=function()
            local notes=selected and book.notesLevel and journal:DamageNotes(selected,book.notesLevel) or {}
            noteOffset=math.max(0,math.min(noteOffset,math.max(0,#notes-6)))
            book.damageHeading:SetText("Damage observations · Level "..tostring(book.notesLevel or "?"))
            for i,row in ipairs(notesForm.rows) do
                local index=noteOffset+i; local note=notes[index]
                row.noteIndex=note and index or nil
                row.owner=selected;row.entry=journal.entries[selected];row.level=book.notesLevel;row.observation=note
                if note then
                    local entry=selected and journal.entries[selected]
                    row.remove:SetEnabled(canEdit(entry))
                    row.remove:SetAlpha(canEdit(entry) and 1 or 0.45)
                    row.text:SetText("Player "..note.playerLevel.." · "..(note.legacy and "Older range: " or "Range: ")..note.low.."-"..note.high)
                    row:Show()
                else row:Hide() end
            end
            notesForm.previous:SetEnabled(noteOffset>0)
            notesForm.next:SetEnabled(noteOffset+6<#notes)
            if #notes==0 then book.ShowDamageView() end
        end
        notesForm:HookScript("OnHide",function(self)
            for _,row in ipairs(self.rows) do row.owner=nil;row.entry=nil;row.observation=nil;row.noteIndex=nil end
        end)
        book.notesForm=notesForm
        function book.ShowDamageView(view)
            if view and book.dataTab~="damage" then return end
            if view=="record" and not canEdit(journal.entries[selected]) then return end
            if form:IsShown() then
                playerLevel:ClearFocus();low:ClearFocus();high:ClearFocus()
                low:SetText("");high:SetText("")
                form:Hide()
            end
            if notesForm:IsShown() then notesForm:Hide() end
            book.damageScroll:SetShown(view==nil)
            book.damageButton:SetSelected(view=="record")
            book.damageHeading:SetText(view=="record" and "Your damage observations" or "Damage taken")
            if view=="record" then
                startDamageRecord()
                form:Show()
            elseif view=="notes" then
                notesForm:Show()
                refreshDamageNotes()
            end
        end

        local panels={abilities=abilityPanel,offenses=offensePicker,defenses=defensePicker,
            behaviour=behaviourPicker,damage=damagePanel,lore=beastLore}
        local refreshTraits={offenses=refreshOffensePicker,defenses=refreshDefensePicker,behaviour=refreshBehaviourPicker}
        function book.RefreshDataTab(entry,key,locationMap)
            if key=="locations" and not creatureLocations then key="abilities" end
            local changed=key~=book.dataTab
            if changed then
                if book.dataTab=="damage" then book.ShowDamageView() end
                if book.dataTab=="abilities" then
                    book.manualName:ClearFocus();book.manualNote:ClearFocus();book.spellLink:ClearFocus()
                    effectPicker:Hide()
                end
                if GameTooltip then GameTooltip:Hide() end
                message("")
                book.dataTab=key
                for name,tab in pairs(book.dataTabs) do tab:SetSelected(name==key) end
                book.beastLoreButton:SetSelected(key=="lore")
                book.damageButton:SetShown(key=="damage")
                for name,panel in pairs(panels) do panel:SetShown(name==key) end
                if key~="locations" and creatureLocations then creatureLocations:Hide() end
                layoutAbilityFooter()
            end
            if not entry then return end
            if refreshTraits[key] then
                panels[key].readOnly:SetText(canEdit(entry) and "" or
                    (entry.confirmed and "Unlock this entry to edit." or "Personal encounter required to edit."))
                refreshTraits[key]()
            elseif key=="damage" then refreshDamagePanel(entry)
            elseif key=="locations" then
                if changed or locationMap then creatureLocations:Open(selected,locationMap)
                else creatureLocations:Refresh() end
            end
        end
        function book.SelectDataTab(key,locationMap)
            if key=="locations" and not creatureLocations then return end
            -- Clicking the already highlighted fallback makes it the saved choice.
            if not journal:SetBestiaryDataTab(key) then return end
            book.entryTab=key
            if key==book.dataTab and not locationMap then return end
            book.RefreshDataTab(journal.entries[selected],key,locationMap)
        end

        local rankFrame=book.filterSubmenus.Ranks
        local locationFrame=book.filterSubmenus.Locations
        book.rankFrame,book.locationFrame=rankFrame,locationFrame

        ns.CreateBestiaryPages(journal,shell,book)
        -- Independent windows and filter menus may also close from outside the page.
        local function watchWindow(control,window,alreadyStyled,activeFilters)
            if not alreadyStyled then styleSelection(control,nil,true) end
            local function update()
                control:SetSelected(window:IsShown() or (activeFilters~=nil and next(activeFilters)~=nil))
            end
            control.UpdateWindowBorder=update
            window:HookScript("OnShow",update)
            window:HookScript("OnHide",update)
            update()
        end
        watchWindow(book.effectButton,effectPicker)
        watchWindow(book.locationsButton,locationFrame,true,locationFilters)
        watchWindow(book.ranksButton,rankFrame,true,rankFilters)
        for _,pair in ipairs({
            {book.rumoursButton,rumoursWindow},{book.creatureNotesButton,creatureNotes},
            {book.shareButton,sharingWindow},
        }) do
            local control,controller=pair[1],pair[2]
            styleSelection(control,nil,true)
            if controller then
                controller:SetVisibilityCallback(function(shown)
                    control:SetSelected(shown)
                    if controller==rumoursWindow then
                        book.lootHeading:SetShown(not shown)
                        book.lootScroll:SetShown(not shown)
                        refreshLootControls(journal.entries[selected])
                    end
                end)
            end
        end
        book:SetScript("OnHide",function()
            filterMenu:Hide();rankFrame:Hide();locationFrame:Hide();deleteForm:Hide();sortDismiss:Hide()
            book.search:ClearFocus();book.manualName:ClearFocus();book.manualNote:ClearFocus();book.spellLink:ClearFocus()
            effectPicker:Hide();hideLootMenus()
            if rumoursWindow then rumoursWindow:Hide() end
            if creatureLocations then creatureLocations:SetExpanded(false) end
            if book.dataTab=="damage" then book.ShowDamageView() end
            if book.dataTab=="lore" then book.RefreshDataTab(journal.entries[selected],book.entryTab) end
            -- Ancestor hiding may suppress a child's own visibility event.
            for _,control in ipairs({book.effectButton,book.locationsButton,book.ranksButton}) do
                control.UpdateWindowBorder()
            end
        end)
        startBookUpdates()
        local bookScale=shell:GetBaseScale()
        -- Independent roots can move in front of or behind the book. Preserve
        -- the scale formerly inherited by its child dialogs and their anchors.
        for _, window in ipairs({effectPicker}) do window:SetScale(bookScale) end
        if ns.UIScale then
            for _, window in ipairs({effectPicker}) do
                window.afbPreferBookEdge=true
                ns.UIScale:Register(window)
            end
        end
        for _, window in ipairs({effectPicker}) do
            window.afbAnchorRule="right"
        end
        if ns.WindowPositions then
            ns.WindowPositions:Register(effectPicker,"AbilityEffects")
        end
        if ns.SpellIDWindow and ns.SpellIDWindow.AnchorToBook then ns.SpellIDWindow:AnchorToBook(shell:GetFrame()) end
        book:Hide()
    end
    shell.options=ns.CreateFieldbookOptions(journal,shell,{
        followNotesTarget=function() if creatureNotes then creatureNotes:FollowTarget() end end,
        refreshBestiaryDisplay=function()
            if not book then return end
            book.randomBestiaryEntryOnOpen:SetChecked(journal:GetRandomBestiaryEntryOnOpen())
            layoutHeader()
        end,
        onReset=function()
            if book then
                for location in pairs(locationFilters) do locationFilters[location]=nil end
                refresh()
                message("The Azeroth Fieldbook Bestiary was reset.")
            end
        end,
        onRestored=function()
            if book then
                category,initial,reviewOnly,offset=nil,nil,false,0
                for key in pairs(locationFilters) do locationFilters[key]=nil end
                for key in pairs(rankFilters) do rankFilters[key]=nil end
                book.search:SetText("")
                book.RefreshDataTab(nil,"abilities")
                book.effectPicker:Hide()
                if not selected or not journal.entries[selected] then
                    local rows=journal:List()
                    selected=rows[1] and rows[1].id
                end
                choose(selected)
            end
            if sharingWindow then sharingWindow:Refresh() end
        end,
    })
    shell:RegisterSection("bestiary",{
        getFilteredZone=getFilteredZone,
        title="Bestiary",icon="Interface\\Icons\\Ability_Tracking",frameName="AzerothFieldbookBestiarySection",build=build,
        onOpen=function(context)
            -- Opening shared Options from another journal can build this section early.
            local firstOpen=not book.hasOpened
            book.hasOpened=true
            book.entryTab=nil
            if context and context.zone then book.listFilterButton.ResetFilters(context.zone);return end
            if context and context.creatureID then
                if context.abilityEditor then
                    if openAbilityEditor(context.creatureID,true) then book.PrepareObservedSpell(context.observedSpellID) end
                    return
                end
                choose(context.creatureID,true)
                if context.locationMap and creatureLocations and journal.entries[context.creatureID] then
                    book.SelectDataTab("locations",context.locationMap)
                end
                return
            end
            if browsedZone and not selected then refresh();return end
            -- Only replace the intro. Keep explicit navigation, selections and known targets.
            local randomOnOpen=false
            if selected and journal.entries[selected] then
                safeModel(selected)
            else
                local target=journal:ExistingUnitEntry("target")
                if target then choose(target,true);return end
                randomOnOpen=firstOpen and journal:GetRandomBestiaryEntryOnOpen()
            end
            refresh(nil,nil,randomOnOpen)
        end,
        onLeave=function()
            if creatureNotes then creatureNotes:Hide() end
            if rumoursWindow then rumoursWindow:Hide() end
            if sharingWindow then sharingWindow:Hide() end
            if book and book.backupWindow then book.backupWindow:Hide() end
            if StaticPopup_Hide then StaticPopup_Hide("AZEROTHFIELDBOOK_BESTIARY_RESET_CONFIRM") end
            if StaticPopup_Hide then StaticPopup_Hide("AZEROTHFIELDBOOK_RESET_LOOT_ITEM") end
        end,
    })
    local controller = {}
    function controller:GetShell() return shell end
    function controller:RefreshLootTooltip()
        if not book or not book.lootRows or not GameTooltip.IsOwned then return end
        for _,row in ipairs(book.lootRows) do
            if GameTooltip:IsOwned(row) and row:IsVisible() then
                row:ShowLootTooltip()
                return true
            end
        end
    end
    function controller:CycleEntry(direction)
        local root=shell:GetFrame()
        if not book or not root or not root:IsShown() or not book:IsShown() or shell.active~="bestiary" then return false end
        if direction~=1 and direction~=-1 then return false end
        if GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus() then return false end
        return cycleEntry(direction)
    end
    function controller:Toggle() return shell:ToggleSection("bestiary") end
    function controller:OpenAtUnit(unit)
        if not shell:IsSectionEnabled("bestiary") then return false end
        shell:EnsureSection("bestiary")
        local id=journal:Observe(unit,true)
        if not id then return false end
        book.modelPreferredUnit=unit=="mouseover" and "mouseover" or "target"
        return shell:ShowSection("bestiary",{creatureID=id})
    end
    function controller:Refresh()
        if book then refresh() elseif creatureNotes then creatureNotes:Refresh() end
        if sharingWindow then sharingWindow:Refresh() end
    end
    function controller:FollowNotesTarget()
        if creatureNotes then creatureNotes:FollowTarget() end
    end
    function controller:OpenNotes()
        if not shell:IsSectionEnabled("bestiary") then return false end
        shell:EnsureSection("bestiary")
        if not selected or not journal.entries[selected] then
            local target=journal:Observe("target")
            if target then choose(target) else shell:ShowSection("bestiary"); refresh() end
        end
        if creatureNotes then creatureNotes:Open(journal:GetNotesTarget() or selected) end
    end
    return controller
end
