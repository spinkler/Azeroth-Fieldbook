local _, ns = ...

-- Both maps draw in their own canvas coordinates and reuse their own texture pools.
-- Only the journal map supplies navigation. World map samples pass input through.
function ns.CreateCreatureLocationOverlay(parent,navigate,bindGestures)
    local overlay={}
    local fills,dots,glows={},{},{}
    local trackingMode
    local palettes={
        kills={fill={0.9,0.18,1},border={1,0.55,1}},
        observations={fill={0.05,0.8,1},border={0.45,1,1}},
    }
    local function colour(texture,kind,alpha)
        local c=palettes[trackingMode][kind]
        texture:SetColorTexture(c[1],c[2],c[3],alpha)
    end
    local function hidePointTip(dot)
        if GameTooltip and (not GameTooltip.IsOwned or GameTooltip:IsOwned(dot)) then GameTooltip:Hide() end
    end
    local function showPoint(dot)
        if not GameTooltip then return end
        local p=dot.location
        GameTooltip:SetOwner(dot,"ANCHOR_RIGHT")
        GameTooltip:SetText(trackingMode=="observations" and "Observation location"
            or p.approximate and "Approximate kill location" or "Creature kill location")
        GameTooltip:AddLine(string.format("%.1f, %.1f",p.u*100,p.v*100),1,1,1)
        if trackingMode=="observations" then GameTooltip:AddLine("Your position when you observed this creature.",0.7,0.7,0.7)
        elseif p.approximate then GameTooltip:AddLine("Your position when the kill was credited.",0.7,0.7,0.7) end
        GameTooltip:Show()
    end
    function overlay:Clear()
        for _,texture in ipairs(fills) do texture:Hide() end
        for _,texture in ipairs(glows) do texture:Hide() end
        for _,dot in ipairs(dots) do dot:Hide();dot.location=nil end
    end
    local function drawBoundary(points,triangles,w,h)
        local edges={}
        for _,t in ipairs(triangles) do
            for i=1,3 do
                local a,b=t[i],t[i%3+1]
                if a>b then a,b=b,a end
                local k=a..":"..b
                if edges[k] then edges[k].count=edges[k].count+1 else edges[k]={a,b,count=1} end
            end
        end
        local index=0
        for _,edge in pairs(edges) do
            -- Outline only exposed edges, not the triangulation's internal seams.
            if edge.count==1 then
                local a,b=points[edge[1]],points[edge[2]]
                local ax,ay,bx,by=a.u*w,a.v*h,b.u*w,b.v*h
                local dx,dy=bx-ax,by-ay
                local length=math.sqrt(dx*dx+dy*dy)
                for _,style in ipairs({{8,0.07},{4,0.16},{1.5,0.85}}) do
                    index=index+1
                    local t=glows[index] or parent:CreateTexture(nil,"ARTWORK",nil,1)
                    glows[index]=t
                    local nx,ny=-dy/length*style[1]/2,dx/length*style[1]/2
                    local corners={{ax-nx,ay-ny},{ax+nx,ay+ny},{bx-nx,by-ny},{bx+nx,by+ny}}
                    local left,right,top,bottom=math.huge,-math.huge,math.huge,-math.huge
                    for _,p in ipairs(corners) do
                        left=math.min(left,p[1]);right=math.max(right,p[1]);top=math.min(top,p[2]);bottom=math.max(bottom,p[2])
                    end
                    local tw,th=right-left,bottom-top
                    t:ClearAllPoints();t:SetPoint("TOPLEFT",parent,"TOPLEFT",left,-top);t:SetSize(tw,th)
                    colour(t,"border",style[2]);t:SetBlendMode("ADD")
                    local base={{0,0},{0,-th},{tw,0},{tw,-th}}
                    for i,p in ipairs(corners) do t:SetVertexOffset(i,p[1]-left-base[i][1],top-p[2]-base[i][2]) end
                    t:Show()
                end
            end
        end
    end
    function overlay:Draw(map,mode)
        self:Clear()
        trackingMode=mode
        local points,triangles,covered=ns.LocationGeometry.Build(map)
        local w,h=parent:GetWidth(),parent:GetHeight()
        local approx=0
        for _,p in ipairs(points) do if p.approximate then approx=approx+1 end end
        for i,t in ipairs(triangles) do
            local texture=fills[i] or parent:CreateTexture(nil,"ARTWORK")
            fills[i]=texture
            local a,b,c=points[t[1]],points[t[2]],points[t[3]]
            -- UL=a, LL=b, UR=c, LR=b: one triangle plus a degenerate one.
            if (b.u-a.u)*(c.v-a.v)-(b.v-a.v)*(c.u-a.u)>0 then b,c=c,b end
            local left,top=math.min(a.u,b.u,c.u)*w,math.min(a.v,b.v,c.v)*h
            local tw,th=math.max(a.u,b.u,c.u)*w-left,math.max(a.v,b.v,c.v)*h-top
            texture:ClearAllPoints();texture:SetPoint("TOPLEFT",parent,"TOPLEFT",left,-top)
            texture:SetSize(tw,th);colour(texture,"fill",0.46)
            texture:SetVertexOffset(1,a.u*w-left,top-a.v*h)
            texture:SetVertexOffset(2,b.u*w-left,top+th-b.v*h)
            texture:SetVertexOffset(3,c.u*w-left-tw,top-c.v*h)
            texture:SetVertexOffset(4,b.u*w-left-tw,top+th-b.v*h)
            texture:Show()
        end
        drawBoundary(points,triangles,w,h)
        local index=0
        for i,p in ipairs(points) do
            if not covered[i] then
                index=index+1
                local dot=dots[index]
                if not dot then
                    dot=CreateFrame("Frame",nil,parent);dots[index]=dot;dot:SetSize(10,10)
                    dot.border=dot:CreateTexture(nil,"BACKGROUND");dot.border:SetAllPoints()
                    dot.texture=dot:CreateTexture(nil,"OVERLAY")
                    dot.texture:SetPoint("TOPLEFT",2,-2);dot.texture:SetPoint("BOTTOMRIGHT",-2,2)
                    if navigate then
                        dot:EnableMouse(true)
                        dot:SetScript("OnMouseUp",function(_,button) navigate(button) end)
                        if bindGestures then bindGestures(dot) end
                        dot:SetScript("OnEnter",showPoint)
                        dot:SetScript("OnLeave",hidePointTip)
                        dot:SetScript("OnHide",hidePointTip)
                    else
                        dot:EnableMouse(false)
                    end
                end
                dot.location=p;dot:ClearAllPoints();dot:SetPoint("CENTER",parent,"TOPLEFT",p.u*w,-p.v*h)
                colour(dot.border,"border",1);colour(dot.texture,"fill",1);dot:Show()
            end
        end
        return #points,approx,#triangles
    end
    return overlay
end
