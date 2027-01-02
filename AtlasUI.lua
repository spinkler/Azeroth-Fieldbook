local _, ns = ...
local function textFont(base) return ns.TextSize and ns.TextSize:Font(base) or base end
local U={};ns.AtlasUI=U
local ui=ns.FieldbookUI
U.Button=ui.Button;U.Edit=ui.Edit;U.Search=ui.Search
U.ShareButton=ui.ShareButton
U.MenuButton=ui.MenuButton
U.DetailGold={0.46,0.36,0.13}
function U.DetailDivider(parent,y,width)
    return ui.EntryDivider(parent,y,width)
end
function U.AddEntryTitle(row,x,width,height,fontIncrease,tooltip)
    -- Keep the row's mouse handling and divider update independent of the title.
    local view=CreateFrame("ScrollFrame",nil,row)
    view:SetPoint("TOPLEFT",x,0);view:SetSize(width,height);view:EnableMouse(false)
    local body=CreateFrame("Frame",nil,view)
    body:SetSize(view:GetWidth(),view:GetHeight());body:EnableMouse(false);view:SetScrollChild(body)
    local name=U.Label(body,"",0,-6,view:GetWidth(),"GameFontHighlightSmall")
    local path,size,flags=name:GetFont()
    if path and type(size)=="number" then name:SetFont(path,size+fontIncrease,flags) end
    name:SetTextColor(1,0.82,0);name:SetWordWrap(false)
    row.name,row.nameViewport=name,view

    local hovered=false
    local function stop()
        hovered=false
        view:SetScript("OnUpdate",nil);view:SetHorizontalScroll(0)
        body:SetWidth(view:GetWidth());name:SetWidth(view:GetWidth())
        if GameTooltip and GameTooltip:IsOwned(row) then GameTooltip:Hide() end
    end
    local function enter()
        if not row.id then return end
        hovered=true
        tooltip(row)
        local width=name:GetUnboundedStringWidth() or name:GetStringWidth()
        if width<=view:GetWidth() then return end
        width=math.ceil(width)+1
        body:SetWidth(width);name:SetWidth(width);view:UpdateScrollChildRect()
        -- Match the Bestiary's pause at each end and gentle return trip.
        local elapsed,distance=0,width-view:GetWidth()
        local travel=distance/24
        view:SetScript("OnUpdate",function(self,dt)
            elapsed=(elapsed+dt)%(2*travel+2)
            local position
            if elapsed<0.8 then position=0
            elseif elapsed<0.8+travel then position=(elapsed-0.8)*24
            elseif elapsed<2+travel then position=distance
            else position=distance-(elapsed-2-travel)*24 end
            self:SetHorizontalScroll(position)
        end)
    end
    row:SetScript("OnEnter",enter);row:SetScript("OnLeave",stop);row:SetScript("OnHide",stop)
    function row:SetEntryTitle(id,title)
        if self.id==id and self.name:GetText()==title then return end
        -- A recycled row can change under a stationary pointer while scrolling.
        local restart=hovered and id~=nil
        if hovered then stop() end
        self.id=id;name:SetText(title)
        if restart then enter() end
    end
end
function U.DetailPaint(text,colour)
    return "|cff"..colour..ns.Atlas.Safe(text).."|r"
end
function U.ZoneMenu(parent,x,y,width,getMaps,onSelect,onCurrentZone)
    local button
    button=U.MenuButton(parent,"Choose zone",x,y,width,function()
        if not MenuUtil or type(MenuUtil.CreateContextMenu)~="function" then return end
        MenuUtil.CreateContextMenu(button,function(_,root)
            root:SetScrollMode(420)
            if onCurrentZone then root:CreateButton("Current Zone",onCurrentZone);root:CreateDivider() end
            local groups=ns.Atlas.MapMenuGroups(getMaps())
            for _,group in ipairs(groups) do
                local submenu=root:CreateButton(ns.Atlas.Safe(group.name))
                submenu:SetScrollMode(420)
                if group.base then
                    local base=group.base
                    submenu:CreateButton("View "..ns.Atlas.Safe(base.zone),function() onSelect(base.mapID,base.zone) end)
                    submenu:CreateDivider()
                end
                for _,row in ipairs(group.rows) do
                    if not group.base or row.mapID~=group.base.mapID then
                        submenu:CreateButton(ns.Atlas.Safe(row.zone),function() onSelect(row.mapID,row.zone) end)
                    end
                end
            end
            if #groups==0 then root:CreateTitle("No maps available") end
        end)
    end)
    return button
end
function U.Label(parent,text,x,y,width,font)
    local label=ui.Label(parent,text,x,y,width,font)
    if font and font:find("GameFontNormal",1,true) then label:SetTextColor(1,0.82,0.14)
    elseif font and font:find("Disable",1,true) then label:SetTextColor(0.55,0.57,0.57) end
    return label
end
function U.RevealClippedText(parent,label)
    local hover=CreateFrame("Frame",nil,parent)
    hover:SetAllPoints(label)
    hover:SetScript("OnEnter",function(self)
        if not GameTooltip then return end
        local width=label:GetUnboundedStringWidth() or label:GetStringWidth()
        if width<=label:GetWidth() then return end
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        GameTooltip:SetText(label:GetText(),1,1,1,1,true)
        GameTooltip:Show()
    end)
    hover:SetScript("OnLeave",function(self)
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    hover:SetMouseClickEnabled(false)
    return hover
end
local function creatureLink(item)
    return item.name and ("|cffffd100|Hafblevel:"..item.id.."|h"..item.name.."|h|r") or "Unknown creature"
end
local function hideCreatureHint(panel)
    if GameTooltip and GameTooltip:IsOwned(panel) then GameTooltip:Hide() end
end
local function levelLinks(frame,panel,openCreature)
    local function resolve(link)
        local id=type(link)=="string" and tonumber(link:match("^afblevel:(%d+)$"))
        local item=panel.data and panel.data.byID[id]
        if item and item.name then return item end
    end
    if panel.viewport then frame:EnableMouse(true) end
    frame:SetHyperlinksEnabled(true)
    frame:SetScript("OnHyperlinkEnter",function(_,link)
        local item=resolve(link)
        if not item or not GameTooltip then return end
        GameTooltip:SetOwner(panel,"ANCHOR_CURSOR")
        GameTooltip:SetText(item.name)
        GameTooltip:AddLine("Click to open Bestiary Locations for "..panel.data.zone,0.5,0.82,1,true)
        GameTooltip:Show()
    end)
    frame:SetScript("OnHyperlinkLeave",function() hideCreatureHint(panel) end)
    frame:SetScript("OnHyperlinkClick",function(self,link,_,button)
        if button~="LeftButton" then return end
        local chart,item=panel.data,resolve(link)
        if not item then return end
        hideCreatureHint(panel)
        if not panel.viewport then panel:Hide() end
        openCreature(chart,item)
    end)
end
local function levelList(panel,openCreature)
    local list=CreateFrame("Frame",nil,panel)
    local width=panel.plot:GetWidth()
    list:SetPoint("TOPLEFT",panel.high,"BOTTOMLEFT",0,-10);list:SetWidth(width)
    list.heading=U.Label(list,"",0,0,width,panel.viewport and "GameFontNormalSmall" or "GameFontNormal")
    if panel.viewport then
        -- The side panel scrolls as one page, including links and weather.
        list.names=U.Label(list,"",0,0,width,"GameFontHighlightSmall")
        list.names:ClearAllPoints();list.names:SetPoint("TOPLEFT",list.heading,"BOTTOMLEFT",0,-6)
        list.names:SetWordWrap(true);list.names:SetNonSpaceWrap(true);list.names:SetSpacing(4)
        levelLinks(list,panel,openCreature)
        list:Hide()
        return list
    end
    local scroll,body=U.Scroll(list,0,0,256,144)
    scroll:ClearAllPoints();scroll:SetPoint("TOPLEFT",list.heading,"BOTTOMLEFT",0,-6)
    list.scroll,list.body=scroll,body
    list.names=U.Label(body,"",0,0,256,"GameFontHighlight")
    list.names:SetWordWrap(true);list.names:SetSpacing(4)
    levelLinks(body,panel,openCreature)
    local function wheel(_,delta)
        hideCreatureHint(panel)
        local limit=body:GetHeight()-scroll:GetHeight()
        scroll:SetVerticalScroll(math.max(0,math.min(limit,scroll:GetVerticalScroll()-delta*36)))
    end
    scroll:SetScript("OnMouseWheel",wheel)
    body:EnableMouseWheel(true);body:SetScript("OnMouseWheel",wheel)
    list:Hide()
    return list
end
local function closeInlineList(panel)
    panel:SetScript("OnUpdate",nil)
    hideCreatureHint(panel)
    if not panel.selected then return end
    panel.selected.fill:SetColorTexture(128/255,208/255,1,1)
    panel.selected=nil;panel.list:Hide();panel:SetHeight(panel.baseHeight)
    panel.viewport:SetVerticalScroll(0)
    panel.resize()
end
local function checkInlineList(panel,dt)
    if panel.viewport:GetParent():IsMouseOver() then panel.away=0;return end
    panel.away=panel.away+dt
    if panel.away>=0.18 then closeInlineList(panel) end
end
-- Keep the last bar selected so the cursor can travel down to its links.
local function showLevelList(panel,bar,offset)
    local chart,list=panel.data,panel.list
    hideCreatureHint(panel)
    if panel.selected then panel.selected.fill:SetColorTexture(128/255,208/255,1,1) end
    panel.selected=bar
    bar.fill:SetColorTexture(1,0.82,0.14,1)
    local grouped=bar.first~=bar.last
    local lines={}
    local function byName(a,b)
        local left,right=chart.byID[a].name or "",chart.byID[b].name or ""
        if left==right then return a<b end
        return left<right
    end
    for level=bar.first,bar.last do
        local ids=chart.members[level]
        if ids then
            table.sort(ids,byName)
            local prefix=grouped and ("|cff80d0ff"..level.."|r   ") or ""
            for _,id in ipairs(ids) do lines[#lines+1]=prefix..creatureLink(chart.byID[id]) end
        end
    end
    local range=grouped and ("Levels "..bar.first.."–"..bar.last) or ("Level "..bar.first)
    list.heading:SetText(range.."   •   "..#lines..(#lines==1 and " entry" or " entries"))
    list.names:SetText(table.concat(lines,"\n"))
    local height=list.names:GetStringHeight()+4
    if panel.viewport then
        list:SetHeight(list.heading:GetStringHeight()+6+height);list:Show()
        panel:SetHeight(panel.baseHeight+10+list:GetHeight())
        panel.resize()
        panel.away=0;panel:SetScript("OnUpdate",checkInlineList)
        return
    end
    list.body:SetHeight(height);list.scroll:SetHeight(math.min(144,height))
    list:SetHeight(list.heading:GetStringHeight()+6+list.scroll:GetHeight())
    panel:SetHeight(panel.baseHeight+10+list:GetHeight())
    list:Show()
    list.scroll:UpdateScrollChildRect();list.scroll:RefreshScrollBar()
    list.scroll:SetVerticalScroll(math.min(offset or 0,height-list.scroll:GetHeight()))
end
local function levelBar(panel)
    local bar=CreateFrame("Frame",nil,panel.plot)
    bar.fill=bar:CreateTexture(nil,"ARTWORK");bar.fill:SetAllPoints(bar)
    -- Ignore brief crossings of adjacent bars on the way to the list.
    local elapsed
    local function cancel(self) self:SetScript("OnUpdate",nil) end
    local function dwell(self,dt)
        elapsed=elapsed+dt
        if elapsed<0.1 then return end
        cancel(self)
        showLevelList(panel,self)
    end
    bar:SetScript("OnEnter",function(self)
        -- In the right panel the pointer also crosses the graph to reach
        -- weather and the linked names. Wait before moving either down.
        if not panel.viewport and not panel.selected then showLevelList(panel,self)
        elseif panel.selected~=self then elapsed=0;self:SetScript("OnUpdate",dwell) end
    end)
    bar:SetScript("OnLeave",cancel);bar:SetScript("OnHide",cancel)
    return bar
end
local function setupLevelTooltip(panel,owner)
    panel:SetFrameStrata("TOOLTIP");panel:SetClampedToScreen(true);panel:EnableMouse(true)
    panel:SetPoint("TOPRIGHT",owner,"BOTTOMRIGHT",0,0)
    -- Child bars and the scroll frame can take mouse focus from the chart.
    local elapsed
    local function dismiss(self,dt)
        elapsed=elapsed+dt
        if elapsed<0.18 then return end
        if owner:IsMouseOver() or self:IsMouseOver() then elapsed=0;return end
        self:Hide()
    end
    local function leave()
        elapsed=0
        panel:SetScript("OnUpdate",dismiss)
    end
    owner:SetScript("OnLeave",leave)
    owner:SetMouseClickEnabled(false)
    panel:SetScript("OnEnter",function(self) self:SetScript("OnUpdate",nil) end)
    panel:SetScript("OnLeave",leave)
    panel:SetScript("OnHide",function(self)
        self:SetScript("OnUpdate",nil);self.data=nil;self.selected=nil
        hideCreatureHint(self)
        self.list:Hide()
    end)
    panel:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize=12,insets={left=2,right=2,top=2,bottom=2}})
    panel:SetBackdropColor(0.04,0.035,0.025,0.98);panel:SetBackdropBorderColor(0.55,0.42,0.21,1)
    panel:SetWidth(308)
end
-- The large map opens a floating chart. The small map keeps a narrower
-- chart in the right column, with the same level data and Bestiary links.
local function levelChart(owner,openCreature,viewport)
    local panel=CreateFrame("Frame",nil,owner,"BackdropTemplate")
    panel.viewport=viewport
    local width=viewport and owner:GetWidth() or 280
    if viewport then
        panel:SetPoint("TOPLEFT",0,0);panel:SetWidth(width)
        panel:SetScript("OnHide",closeInlineList)
    else
        setupLevelTooltip(panel,owner)
    end
    levelLinks(panel,panel,openCreature)
    panel.title=U.Label(panel,"",viewport and 0 or 14,viewport and 0 or -12,width,viewport and "GameFontNormalSmall" or "GameFontNormal")
    panel.title:SetWordWrap(true)
    panel.plot=CreateFrame("Frame",nil,panel)
    local plot=panel.plot
    plot.axis=viewport and 26 or 32
    plot.span=width-plot.axis-(viewport and 9 or 0)
    plot.barHeight=viewport and 44 or 60
    plot:SetPoint("TOPLEFT",panel.title,"BOTTOMLEFT",0,viewport and -6 or -9)
    plot:SetSize(width,plot.barHeight+20)
    plot.bars={};plot.ticks={}
    plot.peak=U.Label(plot,"",0,4,plot.axis-4,"GameFontHighlightSmall")
    plot.peak:SetJustifyH("RIGHT")
    U.Label(plot,"0",0,6-plot.barHeight,plot.axis-4,"GameFontHighlightSmall"):SetJustifyH("RIGHT")
    for _,y in ipairs({0,plot.barHeight/2,plot.barHeight}) do
        local rule=plot:CreateTexture(nil,"BACKGROUND")
        rule:SetPoint("TOPLEFT",plot.axis,-y);rule:SetSize(plot.span,1)
        rule:SetColorTexture(1,0.9,0.7,y==plot.barHeight and 0.45 or 0.15)
    end
    local font=viewport and "GameFontHighlightSmall" or "GameFontHighlight"
    panel.low=U.Label(panel,"",0,0,width,font)
    panel.high=U.Label(panel,"",0,0,width,font)
    panel.low:SetWordWrap(true);panel.high:SetWordWrap(true)
    panel.low:SetNonSpaceWrap(true);panel.high:SetNonSpaceWrap(true)
    panel.low:ClearAllPoints();panel.low:SetPoint("TOPLEFT",plot,"BOTTOMLEFT",0,viewport and -3 or -6)
    panel.high:ClearAllPoints();panel.high:SetPoint("TOPLEFT",panel.low,"BOTTOMLEFT",0,-4)
    panel.list=levelList(panel,openCreature)
    return panel
end
local function levelName(label,item)
    local extra=item.count>1 and (" (+"..(item.count-1).." more)") or ""
    return "|cff80d0ff"..label.."   "..item.level.."|r   "..creatureLink(item)..extra
end
local function drawLevels(panel,chart)
    local selected=panel.selected
    local keep=selected and chart and panel.data.mapID==chart.mapID
    local from,to=keep and selected.first,keep and selected.last
    local offset=keep and panel.list.scroll and panel.list.scroll:GetVerticalScroll()
    if panel.viewport then
        panel:SetScript("OnUpdate",nil)
        if not chart or not panel.data or panel.data.mapID~=chart.mapID then panel.viewport:SetVerticalScroll(0) end
    end
    hideCreatureHint(panel)
    panel.list:Hide();panel.selected=nil
    panel.data=chart
    local plot=panel.plot
    plot:SetShown(chart~=nil);panel.low:SetShown(chart~=nil);panel.high:SetShown(chart~=nil)
    if not chart then
        panel.title:SetText("No creature levels observed here yet.")
        panel:SetHeight((panel.viewport and 0 or 24)+panel.title:GetStringHeight())
        return
    end
    local first,last=chart.lowest.level,chart.highest.level
    local span=last-first+1
    -- Leave room for a visible bar and its two-pixel gutter at either width.
    local step=math.ceil(span/math.min(60,math.floor(plot.span/4)))
    local bins,peak={},0
    for level,count in pairs(chart.counts) do
        local i=math.floor((level-first)/step)+1
        bins[i]=(bins[i] or 0)+count
        peak=math.max(peak,bins[i])
    end
    panel.title:SetText(step==1 and "Bestiary entries by level" or ("Recorded levels  •  "..step.." levels per bar"))
    plot.peak:SetText(peak)
    local n=math.ceil(span/step)
    local pitch=plot.span/n
    local stride=math.ceil((last>=100 and 38 or panel.viewport and 16 or 24)/pitch)
    local restore
    for i=1,math.max(n,#plot.bars) do
        local bar,tick=plot.bars[i],plot.ticks[i]
        if not bar then
            bar=levelBar(panel)
            tick=U.Label(plot,"",0,0,40,"GameFontHighlightSmall");tick:SetJustifyH("CENTER")
            plot.bars[i],plot.ticks[i]=bar,tick
        end
        local x=plot.axis+(i-0.5)*pitch
        bar:Hide();tick:Hide()
        if bins[i] then
            bar.first=first+(i-1)*step;bar.last=math.min(last,bar.first+step-1)
            if bar.first==from and bar.last==to then restore=bar end
            bar.fill:SetColorTexture(128/255,208/255,1,1)
            bar:ClearAllPoints();bar:SetPoint("BOTTOM",plot,"TOPLEFT",x,-plot.barHeight)
            local height=math.max(2,plot.barHeight*bins[i]/peak)
            bar:SetSize(math.min(24,pitch-2),height)
            bar:SetHitRectInsets(-1,-1,math.min(0,height-10),0);bar:Show()
        end
        if i==n or ((i-1)%stride==0 and n-i>=stride) then
            tick:SetText(i==n and last or first+(i-1)*step)
            local centre=panel.viewport and math.min(x,plot:GetWidth()-tick:GetStringWidth()/2) or x
            tick:ClearAllPoints();tick:SetPoint("TOP",plot,"TOPLEFT",centre,-plot.barHeight-3);tick:Show()
        end
    end
    panel.low:SetText(levelName("Lowest",chart.lowest))
    panel.high:SetText(levelName("Highest",chart.highest))
    panel.baseHeight=plot:GetHeight()+(panel.viewport and 13 or 43)+panel.title:GetStringHeight()+
        panel.low:GetStringHeight()+panel.high:GetStringHeight()
    panel:SetHeight(panel.baseHeight)
    if restore then showLevelList(panel,restore,offset) end
end
function U.InlineLevels(scroll,body,openCreature,resize)
    local panel=levelChart(body,openCreature,scroll)
    panel.resize=resize
    scroll:SetScript("OnMouseWheel",function(self,delta)
        hideCreatureHint(panel)
        local limit=body:GetHeight()-self:GetHeight()
        self:SetVerticalScroll(math.max(0,math.min(limit,self:GetVerticalScroll()-delta*36)))
    end)
    function panel:ShowLevels(chart)
        drawLevels(self,chart)
        resize()
    end
    return panel
end
function U.LevelHover(parent,text,map,openCreature)
    local hover=CreateFrame("Frame",nil,parent)
    hover:SetAllPoints(text)
    function hover:ShowLevels(chart)
        self.chart=self.chart or levelChart(self,openCreature)
        drawLevels(self.chart,chart);self.chart:Show()
    end
    hover:SetScript("OnEnter",function(self)
        if not self:IsShown() then return end
        if self.chart then self.chart:SetScript("OnUpdate",nil) end
        local _,_,chart=map.observedLevelRange(map.displayedMapID,true)
        self:ShowLevels(chart)
    end)
    hover:SetScript("OnHide",function(self) if self.chart then self.chart:Hide() end end)
    hover:SetMouseClickEnabled(false);hover:SetMouseMotionEnabled(true)
    return hover
end
function U.SavedIcon(saved)
    local texture=saved and "Interface\\Buttons\\UI-CheckBox-Check" or "Interface\\Buttons\\UI-CheckBox-Up"
    return "|T"..texture..":14:14:0:0|t "
end
function U.TypeCheck(texture,kind)
    local inferred=kind=="inferred"
    texture:SetDesaturated(inferred)
    texture:SetVertexColor(inferred and 0.6 or 1,inferred and 0.6 or 1,inferred and 0.6 or 1)
    texture:SetShown(kind=="inferred" or kind=="player")
end
function U.SavedButton(parent,text,x,y,width,action)
    local button=U.Button(parent,text,x,y,width,action)
    local box=button:CreateTexture(nil,"ARTWORK")
    box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up");box:SetSize(14,14);box:SetPoint("LEFT",14,0)
    local check=button:CreateTexture(nil,"OVERLAY")
    check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check");check:SetAllPoints(box);check:Hide()
    local label=button:GetFontString()
    label:ClearAllPoints();label:SetPoint("LEFT",32,0);label:SetPoint("RIGHT",-8,0);label:SetJustifyH("LEFT")
    button.savedBox=box;button.savedCheck=check
    function button:SetSaved(saved,enabled)
        check:SetShown(saved==true)
        box:SetAlpha(enabled==false and 0.45 or 1);check:SetAlpha(enabled==false and 0.45 or 1)
    end
    return button
end
function U.StyleSelection(control)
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
            self.afbSelected=selected
            if selected and #borders==0 then createBorder() end
            refreshBorder()
        end
        for _,event in ipairs({"OnMouseDown","OnMouseUp","OnEnable","OnDisable","OnShow"}) do
            control:HookScript(event,refreshBorder)
        end
        control:SetSelected(false)
    end
function U.Tip(control,text,title)
    control:SetScript("OnEnter",function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self,"ANCHOR_LEFT")
            GameTooltip:SetText(title or "Map layer")
            GameTooltip:AddLine(text,1,1,1,true)
            GameTooltip:Show()
        end
    end)
    control:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
end
-- Atlas and Treasure editors share the same approved artwork. Keep the
-- selection on the control until Save, independent of the record's type.
function U.MapIconButton(parent,x,y,width,hint)
    local A=ns.Atlas
    local generation=0
    local function iconLabel(key,automatic)
        local texture,label=A.MapIcon(key or automatic)
        if texture then return "|T"..texture..":16:16|t "..(key and label or "Automatic") end
    end
    local button=U.MenuButton(parent,"",x,y,width,function(self)
        if not MenuUtil or not MenuUtil.CreateContextMenu then return end
        local opened=generation
        MenuUtil.CreateContextMenu(self,function(_,root)
            local function choice(menu,key)
                local label=iconLabel(key,self.automatic)
                if not label then return end
                menu:CreateRadio(label,function() return self.key==key end,function()
                    if opened==generation then self:SetChoice(key,self.automatic) end
                end)
            end
            choice(root,nil)
            root:CreateDivider()
            for _,category in ipairs(A.categories) do choice(root,category.id) end
            for _,key in ipairs({"entrance","windstone","chest","box"}) do choice(root,key) end
            for _,group in ipairs(ns.Ledger and ns.Ledger.mapIconGroups or {}) do
                local submenu=root:CreateButton(group[1])
                for _,icon in ipairs(group[2]) do choice(submenu,icon[1]) end
            end
        end)
    end)
    function button:SetChoice(key,automatic)
        generation=generation+1
        self.key=A.MapIcon(key) and key or nil
        self.automatic=automatic
        self:SetText("Map icon  "..iconLabel(self.key,automatic))
    end
    U.Tip(button,hint,"Discovery icon")
    return button
end
function U.Check(parent,text,x,y,width,action)
    local b=CreateFrame("CheckButton",nil,parent,"UICheckButtonTemplate")
    b:SetPoint("TOPLEFT",x,y);b:SetSize(24,24)
    b.label=ui.Label(b,text,26,-5,width or 120,"GameFontHighlightSmall")
    b:SetScript("OnClick",function(self) action(self:GetChecked()==true) end)
    return b
end
function U.SmallSlider(parent,text,x,y,labelWidth,low,high,step,format,action)
    local caption=U.Label(parent,text,x,y-1,labelWidth,"GameFontHighlightSmall")
    caption:SetWordWrap(false)
    local slider=CreateFrame("Slider",nil,parent,"OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT",x+labelWidth+4,y);slider:SetSize(60,16)
    for _,key in ipairs({"Low","High","Text"}) do
        local region=slider[key]
        if type(region)=="table" or type(region)=="userdata" then region:Hide() end
    end
    slider.track=slider:CreateTexture(nil,"BACKGROUND")
    slider.track:SetPoint("TOPLEFT",2,-4);slider.track:SetPoint("BOTTOMRIGHT",-2,4)
    slider.track:SetColorTexture(0.045,0.032,0.018,1)
    slider:SetMinMaxValues(low,high);slider:SetValueStep(step);slider:SetObeyStepOnDrag(true)
    slider.valueLabel=U.Label(parent,"",x+labelWidth+69,y-1,32,"GameFontHighlightSmall")
    function slider:Display(value)
        self.syncing=true;self:SetValue(value);self.syncing=false
        self.valueLabel:SetText(format(value))
    end
    slider:SetScript("OnValueChanged",function(self,value)
        if self.syncing or not ns.Atlas.Number(value,low,high) then return end
        value=low+math.floor((value-low)/step+0.5)*step
        self.valueLabel:SetText(format(value));action(value)
    end)
    return slider,caption
end
function U.Scroll(parent,x,y,width,height)
    local s=CreateFrame("ScrollFrame",nil,parent,"UIPanelScrollFrameTemplate")
    s:SetPoint("TOPLEFT",x,y);s:SetSize(width,height)
    local body=CreateFrame("Frame",nil,s);body:SetSize(width,height);s:SetScrollChild(body)
    if s.ScrollBar then ns.StyleScrollBarTrack(s.ScrollBar,0.4) end
    ns.AutoHideScrollBar(s,function() return body:GetHeight() end)
    return s,body
end
function U.TextArea(parent,x,y,width,height,limit)
    local s=CreateFrame("ScrollFrame",nil,parent,"UIPanelScrollFrameTemplate")
    s:SetPoint("TOPLEFT",x,y);s:SetSize(width,height)
    local border=CreateFrame("Frame",nil,s,"BackdropTemplate")
    border:SetPoint("TOPLEFT",-4,4);border:SetPoint("BOTTOMRIGHT",22,-4)
    border:SetFrameLevel(s:GetFrameLevel())
    border:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=12})
    border:SetBackdropColor(0.05,0.04,0.025,0.6);border:SetBackdropBorderColor(0.45,0.30,0.13,1)
    border:EnableMouse(false)
    local e=CreateFrame("EditBox",nil,s)
    e:SetMultiLine(true);e:SetAutoFocus(false);e:SetFontObject(textFont("GameFontHighlight"))
    e:SetWidth(width);e:SetHeight(height);e:SetMaxLetters(limit or 8000)
    e:SetTextInsets(5,5,5,5);e:SetScript("OnEscapePressed",e.ClearFocus)
    s:SetScrollChild(e);ns.AutoHideScrollBar(s)
    if s.ScrollBar then ns.StyleScrollBarTrack(s.ScrollBar,0.4) end
    -- Native cursor scrolling keeps long journal edits inside the viewport.
    e:SetScript("OnCursorChanged",function(_,_,cy,_,ch)
        local yOffset=-cy;local top=s:GetVerticalScroll()
        if yOffset<top then s:SetVerticalScroll(math.max(0,yOffset))
        elseif yOffset+ch>top+s:GetHeight() then s:SetVerticalScroll(math.max(0,yOffset+ch-s:GetHeight())) end
    end)
    e:SetScript("OnTextChanged",function() s:UpdateScrollChildRect();s:RefreshScrollBar() end)
    s:SetScript("OnMouseDown",function() e:SetFocus() end)
    return e,s
end
-- Annals lines up its playback panel with the tabs below the full-size Atlas map.
U.AtlasLayout={zoneTop=143,mapTop=185,tabsTop=572}
function U.FooterBackground(parent,shell,y)
    local paper=parent:CreateTexture(nil,"BACKGROUND")
    paper:SetPoint("TOPLEFT",332,y);paper:SetSize(600,123)
    shell:AddPanelPaper(paper)
    for _,edge in ipairs({{"TOPLEFT","TOPRIGHT",true},{"BOTTOMLEFT","BOTTOMRIGHT",true},{"TOPLEFT","BOTTOMLEFT",false},{"TOPRIGHT","BOTTOMRIGHT",false}}) do
        local border=parent:CreateTexture(nil,"BORDER")
        border:SetColorTexture(unpack(U.DetailGold))
        border:SetPoint(edge[1],paper,edge[1]);border:SetPoint(edge[2],paper,edge[2])
        if edge[3] then border:SetHeight(1) else border:SetWidth(1) end
    end
    return paper
end
-- Match the Options edge fade against the footer's dark parchment.
function U.AlignFooterScrollBar(scroll,paper,expand)
    local bar=scroll.ScrollBar
    if not bar or type(bar)=="function" then return end
    local up,down=bar.ScrollUpButton,bar.ScrollDownButton
    local upHeight=up and type(up)~="function" and up:GetHeight() or 16
    local downHeight=down and type(down)~="function" and down:GetHeight() or 16
    bar:ClearAllPoints()
    if expand then bar:SetPoint("TOP",expand,"BOTTOM",0,-4-upHeight)
    else bar:SetPoint("TOP",paper,"TOPRIGHT",-15,-6-upHeight) end
    bar:SetPoint("BOTTOM",paper,"BOTTOMRIGHT",-15,4+downHeight)
    if up and type(up)~="function" then up:ClearAllPoints();up:SetPoint("BOTTOM",bar,"TOP",0,0) end
    if down and type(down)~="function" then down:ClearAllPoints();down:SetPoint("TOP",bar,"BOTTOM",0,0) end
end

function U.FooterFades(scroll,shell,topInset)
    local steps,fadeHeight=24,12
    local function makeEdge(top)
        local edge=CreateFrame("Frame",nil,scroll)
        edge:SetFrameLevel(scroll:GetFrameLevel()+10);edge:EnableMouse(false)
        edge:SetPoint(top and "TOPLEFT" or "BOTTOMLEFT",scroll,top and "TOPLEFT" or "BOTTOMLEFT",0,top and 1 or -2)
        edge.strips={}
        for i=1,steps do
            local strip=edge:CreateTexture(nil,"ARTWORK")
            strip:SetPoint(top and "TOPLEFT" or "BOTTOMLEFT",0,(top and -1 or 1)*(i-1)*fadeHeight/steps)
            shell:AddPanelPaper(strip)
            strip:SetAlpha(1-(i-1)/(steps-1))
            edge.strips[i]=strip
        end
        return edge
    end
    scroll.topFade,scroll.bottomFade=makeEdge(true),makeEdge(false)
    local function update()
        local width,height=scroll:GetWidth(),scroll:GetHeight()
        local paperHeight=topInset+height+6
        local range=math.max(0,scroll:GetVerticalScrollRange() or 0)
        local offset=scroll:GetVerticalScroll() or 0
        for _,edge in ipairs({scroll.topFade,scroll.bottomFade}) do
            edge:SetSize(width,fadeHeight)
            for i,strip in ipairs(edge.strips) do
                local y=edge==scroll.topFade and topInset-1+(i-1)*fadeHeight/steps or topInset+height+2-i*fadeHeight/steps
                strip:SetSize(width,fadeHeight/steps)
                strip:SetTexCoord(10/600,(10+width)/600,y/paperHeight,(y+fadeHeight/steps)/paperHeight)
            end
        end
        scroll.topFade:SetShown(range>0 and offset>0)
        scroll.bottomFade:SetShown(range>0 and offset<range)
    end
    for _,event in ipairs({"OnVerticalScroll","OnScrollRangeChanged","OnShow","OnSizeChanged"}) do scroll:HookScript(event,update) end
    update()
end
-- Compact maps use the reader's top edge. The Atlas stays at the full map height.
local COMPACT_MAP=0.65
local READER_BOTTOM=701
local journalLayout={readerTop=408,mapReaderTop=590,fullReaderTop=148,tabInset=36}
function U.InstallReaderTabs(c,shell,tabs)
    local m=c.main
    m.notesOverlay=CreateFrame("Frame",nil,m)
    m.notesOverlay:SetWidth(580);m.notesOverlay:SetFrameLevel(m:GetFrameLevel()+30)
    m.notesPaper=m.notesOverlay:CreateTexture(nil,"BACKGROUND")
    m.notesPaper:SetPoint("TOPLEFT",m.notesOverlay,"TOPLEFT",-10,4)
    m.notesPaper:SetPoint("BOTTOMRIGHT",m.notesOverlay,"BOTTOMRIGHT",10,-6)
    shell:AddPanelPaper(m.notesPaper)
    m.tabScroll={}
    m.detailButtons=ns.FieldbookUI.TabRow(m.notesOverlay,0,0,tabs,function(key) c:SelectTab(key) end)
end

function U.InstallMapReader(c,shell,tabs,createMap,layout)
    layout=layout or journalLayout
    local m=c.main
    m.mapArea=CreateFrame("Frame",nil,m);m.mapArea:SetAllPoints()
    m.mapControls=CreateFrame("Frame",nil,m.mapArea);m.mapControls:SetAllPoints()
    m.side=CreateFrame("Frame",nil,m.mapControls)
    m.side:SetPoint("TOPLEFT",732,-layout.fullReaderTop);m.side:SetSize(190,243)
    m.wide=CreateFrame("Frame",nil,m.mapControls)
    m.wide:SetPoint("TOPLEFT",342,-U.AtlasLayout.zoneTop);m.wide:SetSize(580,32)
    m.map=createMap(m.mapArea)
    m.mapTime,m.notesProgress=layout.startExpanded and 1 or 0,0
    U.InstallReaderTabs(c,shell,tabs)
    m.expand=U.Button(m.notesOverlay,"",0,0,22,function() c:Expand() end);m.expand:SetSize(22,22)
    m.expand:ClearAllPoints();m.expand:SetPoint("TOPRIGHT",m.notesPaper,"TOPRIGHT",-4,-6)
    U.StyleSelection(m.expand)
    m.notesArrow={}
    for row=0,4 do
        local stroke=m.expand:CreateTexture(nil,"OVERLAY")
        stroke:SetSize(9-row*2,1);stroke:SetPoint("CENTER",0,row-2);stroke:SetColorTexture(1,0.82,0.14,1)
        m.notesArrow[#m.notesArrow+1]=stroke
    end
    m.expand:SetScript("OnEnter",function(self)
        if GameTooltip then GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText(m.notesExpanded and "Collapse details" or "Expand details");GameTooltip:Show() end
    end)
    m.expand:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)

    local map=m.map
    local button=U.Button(map,"",0,0,28,function()
        if GameTooltip then GameTooltip:Hide() end
        c:ExpandMap()
    end)
    button:ClearAllPoints();button:SetPoint("TOPRIGHT",map,"TOPRIGHT",-4,-4)
    button:SetFrameLevel(map:GetFrameLevel()+9)
    button.arrow=button:CreateTexture(nil,"OVERLAY")
    button.arrow:SetTexture("Interface\\AddOns\\AzerothFieldbook\\Artwork\\MapExpandArrow.png")
    button.arrow:SetPoint("CENTER");button.arrow:SetSize(16,16)
    U.StyleSelection(button)
    button:SetScript("OnEnter",function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        GameTooltip:SetText(self.afbSelected and "Minimise map" or "Maximise map")
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
    map.expandButton=button
    local function setMapButton(expanded)
        button:SetSelected(expanded)
        button.arrow:SetTexCoord(0,1,expanded and 1 or 0,expanded and 0 or 1)
    end
    setMapButton(m.mapTime==1)

    function c:CreateReaderScroll(parent)
        local scroll,body=U.Scroll(parent,0,-layout.tabInset,555,READER_BOTTOM-layout.readerTop-layout.tabInset)
        U.AlignFooterScrollBar(scroll,m.notesPaper,m.expand)
        U.FooterFades(scroll,shell,layout.tabInset+4)
        return scroll,body
    end
    function c:UseReader(scroll)
        m.details=scroll
        scroll:SetHeight(m.notesOverlay:GetHeight()-layout.tabInset)
    end
    function c:LayoutDetails(progress)
        m.notesProgress=progress
        local top=layout.readerTop+(layout.mapReaderTop-layout.readerTop)*m.mapProgress
        top=top+(layout.fullReaderTop-top)*progress
        m.notesOverlay:ClearAllPoints();m.notesOverlay:SetPoint("TOPLEFT",342,-top)
        m.notesOverlay:SetHeight(READER_BOTTOM-top)
        m.details:SetHeight(READER_BOTTOM-top-layout.tabInset)
        if layout.sizeDetails then layout.sizeDetails(self) end
        m.notesOverlay:EnableMouse(progress>0)
        m.mapArea:SetShown(progress<1)
    end
    function c:LayoutMap(progress,skipRender)
        m.mapProgress=progress
        -- Refit and regroup pins only at the midpoint. Between layouts the
        -- whole live map moves together, with the arrow kept at book scale.
        local expanded=progress>=0.5
        local fitScale=expanded and 1 or COMPACT_MAP
        if map.expanded~=expanded then
            map.expanded=expanded
            map:SetFitScale(fitScale)
            m.side:SetShown(not expanded);m.wide:SetShown(expanded)
            self:LayoutMapControls(expanded)
            if not skipRender then
                if layout.renderMap then layout.renderMap(self) else map:Render() end
            end
        end
        local scale=(COMPACT_MAP+(1-COMPACT_MAP)*progress)/fitScale
        map:SetScale(scale);map.expandButton:SetScale(1/scale)
        map:ClearAllPoints()
        local top=layout.fullReaderTop+(U.AtlasLayout.mapTop-layout.fullReaderTop)*progress
        map:SetPoint("TOP",m.mapArea,"TOPLEFT",(528+104*progress)/scale,-top/scale)
        m.mapControls:SetAlpha(math.abs(2*progress-1)^3)
        self:LayoutDetails(m.notesProgress)
    end
    function c:ExpandMap()
        local expanded=not button.afbSelected
        setMapButton(expanded)
        m.map:CancelPan()
        m.mapArea:SetScript("OnUpdate",function(frame,delta)
            local t=math.max(0,math.min(1,m.mapTime+(expanded and delta or -delta)/0.24))
            m.mapTime=t
            c:LayoutMap(t*t*(3-2*t))
            if t==0 or t==1 then
                frame:SetScript("OnUpdate",nil)
                m.details:RefreshScrollBar()
            end
        end)
    end
    function c:Expand()
        m.notesExpanded=not m.notesExpanded
        m.expand:SetSelected(m.notesExpanded)
        local from=m.notesProgress or 0
        local target=m.notesExpanded and 1 or 0
        for row,stroke in ipairs(m.notesArrow) do
            stroke:ClearAllPoints();stroke:SetPoint("CENTER",0,m.notesExpanded and 3-row or row-3)
        end
        local elapsed=0
        m.notesOverlay:SetScript("OnUpdate",function(frame,delta)
            elapsed=math.min(0.18,elapsed+delta)
            local t=elapsed/0.18;local eased=1-(1-t)^3
            c:LayoutDetails(from+(target-from)*eased)
            if t>=1 then
                frame:SetScript("OnUpdate",nil)
                m.details:RefreshScrollBar()
            end
        end)
    end
    function c:SuspendMapReader()
        m.mapArea:SetScript("OnUpdate",nil);m.notesOverlay:SetScript("OnUpdate",nil)
        m.mapTime=m.map.expandButton.afbSelected and 1 or 0
        self:LayoutMap(m.mapTime,true);self:LayoutDetails(m.notesExpanded and 1 or 0)
        m.map:SuspendPlayer()
    end
end

function U.ContactListFades(scroll,shell,parent,x,y)
    local steps,fadeHeight=24,12
    local function edge(top)
        local frame=CreateFrame("Frame",nil,parent)
        frame:SetFrameLevel(scroll:GetFrameLevel()+10);frame:EnableMouse(false)
        frame:SetPoint(top and "TOPLEFT" or "BOTTOMLEFT",scroll,top and "TOPLEFT" or "BOTTOMLEFT",0,top and 2 or -2)
        frame.strips={}
        for i=1,steps do
            local strip=frame:CreateTexture(nil,"ARTWORK")
            strip:SetPoint(top and "TOPLEFT" or "BOTTOMLEFT",0,(top and -1 or 1)*(i-1)*fadeHeight/steps)
            strip:SetTexture("Interface\\AddOns\\AzerothFieldbook\\Artwork\\ParchmentBook.png")
            strip:SetAlpha(1-(i-1)/(steps-1))
            shell:AddBackgroundLayer(strip,0.504,0.504,0.48888)
            frame.strips[i]=strip
        end
        return frame
    end
    scroll.topFade,scroll.bottomFade=edge(true),edge(false)
    local bar=scroll.ScrollBar
    if bar then bar:SetFrameLevel(scroll.topFade:GetFrameLevel()+1) end
    local function update()
        local width,height=scroll:GetWidth(),scroll:GetHeight()
        local paperWidth,paperHeight=parent:GetWidth()-8,parent:GetHeight()-15
        local originY=type(y)=="function" and y() or y
        for _,frame in ipairs({scroll.topFade,scroll.bottomFade}) do
            frame:SetSize(width,fadeHeight)
            for i,strip in ipairs(frame.strips) do
                local py=frame==scroll.topFade and -originY-2+(i-1)*fadeHeight/steps or -originY+height+2-i*fadeHeight/steps
                strip:SetSize(width,fadeHeight/steps)
                strip:SetTexCoord((x-6)/paperWidth,(x+width-6)/paperWidth,(py-9)/paperHeight,(py+fadeHeight/steps-9)/paperHeight)
            end
        end
        local range=math.max(0,scroll:GetVerticalScrollRange() or 0)
        local offset=scroll:GetVerticalScroll() or 0
        scroll.topFade:SetShown(scroll:IsShown() and range>0 and offset>0)
        scroll.bottomFade:SetShown(scroll:IsShown() and range>0 and offset<range)
    end
    for _,event in ipairs({"OnVerticalScroll","OnScrollRangeChanged","OnShow","OnSizeChanged","OnHide"}) do scroll:HookScript(event,update) end
    update()
end
function U.ReadArea(parent,x,y,width,height)
    local s,body=U.Scroll(parent,x,y,width,height)
    local t=ui.Label(body,"",0,0,width,"GameFontHighlightSmall");t:SetWordWrap(true);t:SetSpacing(3)
    function s:SetText(text,reset)
        t:SetText(ns.Atlas.Safe(text));body:SetHeight(math.max(height,t:GetStringHeight()+12))
        if reset then self:SetVerticalScroll(0) end
        self:UpdateScrollChildRect();self:RefreshScrollBar()
    end
    s.text=t;return s,body
end
function U.Panel(parent,shell,title,back)
    local p=CreateFrame("Frame",nil,parent,"BackdropTemplate")
    p:SetPoint("TOPLEFT",38,-53);p:SetSize(884,652);p:EnableMouse(true)
    p:SetBackdrop({edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",edgeSize=20})
    local paper=p:CreateTexture(nil,"BACKGROUND");paper:SetPoint("TOPLEFT",5,-5);paper:SetPoint("BOTTOMRIGHT",-5,5)
    shell:AddPanelPaper(paper)
    p.title=U.Label(p,title,20,-18,720,"GameFontNormalLarge");p.title:SetWordWrap(false)
    p.back=ui.Button(p,"Back",770,-12,90,back)
    p.message=ui.Label(p,"",20,-615,835,"GameFontHighlightSmall");p.message:SetWordWrap(true)
    p:SetScript("OnHide",function(self)
        for _,control in ipairs(self.inputs or {}) do control:ClearFocus() end
        if self.search then self.search:ClearFocus() end
        if GameTooltip then GameTooltip:Hide() end
    end)
    return p
end
function U.Field(parent,title,x,y,width,limit)
    local label=U.Label(parent,title,x,y,width,"GameFontNormalSmall")
    local edit=ui.Edit(parent,x+5,y-21,width-10,limit or 160)
    edit.fieldLabel=label;return edit
end
function U.Date(stamp)
    return type(date)=="function" and date("%d %b %Y, %H:%M",stamp or 0) or tostring(stamp or 0)
end
function U.Toggle(values,id)
    for i,v in ipairs(values) do if v==id then table.remove(values,i);return false end end
    values[#values+1]=id;return true
end
function U.Contains(values,id) for _,v in ipairs(values) do if v==id then return true end end;return false end
