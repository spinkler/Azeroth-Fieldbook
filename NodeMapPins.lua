local _,ns=...

-- Gathering and Treasure share projection, clipping and marker styling. Keep
-- separate pools so a dense resource layer can't displace the other journal.
-- Native frames cannot be reclaimed during a session. Limit display pools;
-- the journal keeps all saved positions regardless of the display budget.
local WORLD_PIN_LIMIT, MINIMAP_PIN_LIMIT = 512, 128
local function finite(v,low,high)
    return not (issecretvalue and issecretvalue(v)) and type(v)=="number" and v>=low and v<=high
end
local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,value=pcall(fn,...)
    if ok and not (issecretvalue and issecretvalue(value)) then return value end
end
local RING="Interface\\AddOns\\AzerothFieldbook\\Artwork\\MinimapRings.png"
local function nearestFirst(a,b)
    if a.imported~=b.imported then return not a.imported end
    if a.distance~=b.distance then return a.distance<b.distance end
    return a.order<b.order
end
local function leave(pin)
    if GameTooltip and GameTooltip:IsOwned(pin) then GameTooltip:Hide() end
end
local function styleRing(p,node,opacity,inspect)
    if not p.texture then
        p:SetSize(16,16)
        p:SetMouseClickEnabled(false)
        p.texture=p:CreateTexture(nil,"BACKGROUND")
        p.texture:SetAllPoints()
        p.texture:SetTexture(RING,"CLAMP","CLAMP","TRILINEAR")
    end
    -- Let the native minimap handle hover and clicks unless the player
    -- explicitly asks to inspect a saved position.
    if p.inspect~=inspect then
        p.inspect=inspect
        p:SetMouseMotionEnabled(inspect)
        if not inspect then leave(p) end
    end
    p:SetAlpha(opacity)
    local kind=node.kind or node.entry.kind
    if p.markerKind==kind and p.imported==node.imported then return end
    p.markerKind,p.imported=kind,node.imported
    local art=p.texture
    -- Keep rings at the minimap's own level, just above its background.
    -- Never raise them to a child overlay. The centre is transparent even
    -- when the client composites tracking blips with the terrain.
    art:SetDrawLayer("BACKGROUND",node.imported and 1 or 2)
    if node.imported then
        art:SetTexCoord(0.5,1,0,1)
        if kind=="mineral" then art:SetVertexColor(0.95,0.76,0.42)
        else art:SetVertexColor(0.47,0.87,0.64) end
    else
        art:SetTexCoord(0,0.5,0,1)
        if kind=="mineral" then art:SetVertexColor(1,0.78,0.18)
        elseif kind=="herb" then art:SetVertexColor(0.3,1,0.35)
        else art:SetVertexColor(0.88,0.5,1) end
    end
end

-- Each journal supplies LayerEnabled, Nodes, StyleWorld and Tooltip.
-- Nodes returns the map's positions in display priority order.
function ns.CreateNodeMapPins(section,journal,layerName,onWorldChange)
    local controller={worldPins={},miniPins={},cache={},worldLimit=WORLD_PIN_LIMIT}
    -- Track cleanup independently of the revision cache: another active view
    -- may invalidate that cache while this view still has pins to release.
    local active={}
    local function nodes(mapID,view)
        if controller.revision~=journal.revision then
            controller.cache={};controller.revision=journal.revision
        end
        return controller:Nodes(mapID,view)
    end
    local function hide(pool,first)
        for i=first or 1,#pool do pool[i]:Hide();pool[i].node=nil end
    end
    local function release(view,pool)
        if not active[view] then return end
        active[view]=nil;controller.cache[view]=nil;hide(pool)
    end
    local function enter(p)
        if not GameTooltip or not p.node then return end
        GameTooltip:SetOwner(p,"ANCHOR_RIGHT")
        controller:Tooltip(p.node)
        GameTooltip:Show()
    end
    local function pin(pool,index,parent,node,x,y,anchor,scale)
        local p=pool[index]
        if not p then
            p=CreateFrame("Frame",nil,parent)
            p:SetScript("OnEnter",enter)
            p:SetScript("OnLeave",leave);p:SetScript("OnHide",leave);pool[index]=p
        end
        if p:GetParent()~=parent then p:SetParent(parent) end
        if p.node and p.node~=node then leave(p) end
        p.node=node
        p:SetScale(scale)
        p:ClearAllPoints();p:SetPoint("CENTER",parent,anchor,x/scale,y/scale)
        return p
    end
    local function enabled(layer)
        return (not ns.IsFieldbookSectionEnabled or ns.IsFieldbookSectionEnabled(section))
            and controller:LayerEnabled(layer)
    end
    function controller:RefreshWorld()
        self.visibleCount=0
        local map=WorldMapFrame
        local canvas=map and enabled("worldMap") and map:IsShown() and read(map.GetCanvas,map)
        local id=canvas and read(map.GetMapID,map)
        if not finite(id,1,2147483647) then release("world",self.worldPins);return end
        local width,height=canvas:GetWidth(),canvas:GetHeight()
        if not finite(width,1,100000) or not finite(height,1,100000) then release("world",self.worldPins);return end
        -- The map canvas is terrain-sized and scaled down to fit the window.
        -- Native pins counter-scale their artwork and divide anchor offsets by
        -- that pin scale. Without this a six-pixel dot can become subpixel.
        local canvasScale=read(map.GetCanvasScale,map) or read(canvas.GetScale,canvas)
        local scale=finite(canvasScale,0.0001,1000) and 1/canvasScale or 1
        -- DEFAULT is below Blizzard's exploration and fog pins. Use the normal
        -- location-icon layer: lower layers can hide the art without blocking
        -- this frame's mouse input, leaving an apparently invisible tooltip pin.
        local manager=read(map.GetPinFrameLevelsManager,map)
        local level=manager and read(manager.GetValidFrameLevel,manager,"PIN_FRAME_LEVEL_AREA_POI")
        if not finite(level,0,65535) then level=canvas:GetFrameLevel()+10 end
        local visible=nodes(id,"world")
        if not visible then release("world",self.worldPins);return end
        active.world=true
        local count=math.min(WORLD_PIN_LIMIT,#visible)
        self.visibleCount=count
        for i=1,count do
            local node=visible[i]
            local p=pin(self.worldPins,i,canvas,node,node.point.x/10000*width,-node.point.y/10000*height,"TOPLEFT",scale)
            self:StyleWorld(p,node,level)
            p:Show()
        end
        hide(self.worldPins,count+1)
    end
    function controller:RefreshMinimap()
        local mini=Minimap
        if not mini or not enabled("minimap") or not mini:IsVisible() then
            release("minimap",self.miniPins);return
        end
        local opacity=ns.GetMinimapNodeOpacity and ns.GetMinimapNodeOpacity() or 0.65
        if opacity==0 then release("minimap",self.miniPins);return end
        local map=ns.CreatureLocations.CurrentMap()
        local position=map and read(C_Map and C_Map.GetPlayerMapPosition,map.mapID,"player")
        local radius=read(C_Minimap and C_Minimap.GetViewRadius)
        if not map or not map.width or not map.height or type(position)~="table"
            or not finite(position.x,0,1) or not finite(position.y,0,1)
            or (position.x==0 and position.y==0) or not finite(radius,1,100000) then
            release("minimap",self.miniPins);return
        end
        local facing=0
        local rotating=read(GetCVar,"rotateMinimap")=="1"
        if rotating and read(C_Minimap and C_Minimap.IsRotateMinimapIgnored)~=true then
            facing=read(GetPlayerFacing)
            if not finite(facing,-100,100) then release("minimap",self.miniPins);return end
        end
        local width,height=mini:GetWidth()/2,mini:GetHeight()/2
        local cos,sin=math.cos(facing),math.sin(facing)
        local nearby={}
        local inset=1-8/math.max(8,math.min(width,height))
        active.minimap=true
        for order,node in ipairs(nodes(map.mapID,"minimap")) do
            local east=(node.point.x/10000-position.x)*map.width
            local north=(position.y-node.point.y/10000)*map.height
            local x,y=(east*cos+north*sin)/radius,(north*cos-east*sin)/radius
            -- Keep the complete icon inside the circular map, never clamp distant nodes to its edge.
            local distance=x*x+y*y
            if distance<=inset*inset then
                node.order=order
                node.miniX,node.miniY,node.distance=x*width,y*height,distance
                nearby[#nearby+1]=node
            end
        end
        table.sort(nearby,nearestFirst)
        local count=math.min(MINIMAP_PIN_LIMIT,#nearby)
        local inspect=IsShiftKeyDown and IsShiftKeyDown() or false
        local level=mini:GetFrameLevel()
        for i=1,count do
            local node=nearby[i]
            local p=pin(self.miniPins,i,mini,node,node.miniX,node.miniY,"CENTER",1)
            p:SetFrameLevel(level)
            styleRing(p,node,opacity,inspect)
            p:Show()
        end
        hide(self.miniPins,count+1)
    end
    function controller:Refresh() self:RefreshWorld();self:RefreshMinimap() end
    if ns.RegisterSectionVisibilityListener then ns.RegisterSectionVisibilityListener(section,function() controller:Refresh() end) end
    if ns.RegisterWorldMapLayer then
        ns.RegisterWorldMapLayer(layerName,function() return journal:ShowNodesOn("worldMap") end,function(on)
            journal:SetShowNodesOn("worldMap",on)
        end,function() return not journal.readOnly end,function()
            controller:RefreshWorld()
            if onWorldChange then onWorldChange() end
        end)
    end
    controller.frame=CreateFrame("Frame")
    local elapsed=0
    controller.frame:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt
        if elapsed>=0.1 then elapsed=0;controller:Refresh() end
    end)
    return controller
end
