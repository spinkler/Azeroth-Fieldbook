"""Native filter integration and recorded merchant/node layers (widget host)."""
import unittest
from ui_test_harness import new_ui_client
from ledger_test_harness import new_ledger
from test_gathering import client
from atlas_test_harness import new_atlas


MENU = r'''
    calls=0
    MenuResponse={Refresh=2}
    Menu={ModifyMenu=function(tag,fn)
        assert(tag=='MENU_WORLD_MAP_TRACKING');calls=calls+1;modifier=fn
    end}
    entries={};order={};root={}
    function root:CreateDivider() end
    function root:CreateTitle(title) assert(title=='Azeroth Fieldbook') end
    function root:CreateCheckbox(label,selected,toggle)
        if self==root then order[#order+1]=label end
        local entry={selected=selected,children={},CreateCheckbox=root.CreateCheckbox}
        function entry.toggle()
            inMenuCallback=true
            local result=toggle()
            inMenuCallback=false
            assert(result==nil,'Native checkbox default must handle the response')
        end
        function entry:SetEnabled(on) self.enabled=on end
        function entry:SetSelectionIgnored() self.selectionIgnored=true end
        local items=self==root and entries or self.children
        items[label]=entry;return entry
    end
    function nextFrame()
        local work={}
        for _,frame in ipairs(objects) do
            if frame.scripts and frame.scripts.OnUpdate and frame:IsShown() then
                work[#work+1]={frame,frame.scripts.OnUpdate}
            end
        end
        for _,row in ipairs(work) do row[2](row[1],0) end
    end
'''


class WorldMapLayerTests(unittest.TestCase):
    def test_atlas_map_filters_work_without_removed_checkbox_and_preserve_legacy_choices(self):
        lua=new_atlas(ui=True)
        lua.execute(MENU)
        lua.execute(r'''
            assert(m.worldSubzones==nil)
            j.state.showSubzones=true;j.state.showSubzonePoints=true
            j.state.showSubzonesOnWorldMap=false
            ns.AtlasSubzones.CreateWorldOverlay(j);modifier(nil,root)
            assert(not entries.Zones.selected() and not entries.Points.selected())
            entries.Zones.toggle()
            assert(entries.Zones.selected() and not entries.Points.selected())
            entries.Labels.toggle();entries.Zones.toggle()
            assert(entries.Labels.selected() and not entries.Zones.selected())
            assert(j.state.showSubzones and j.state.showSubzonePoints,'Atlas choices stay independent')
            ns.AtlasSubzones.CreateWorldOverlay(j);modifier(nil,root)
            assert(entries.Labels.selected() and not entries.Zones.selected())
        ''')

    def test_tutorial_waits_for_first_map_open_and_does_not_repeat(self):
        lua=new_ui_client()
        lua.execute(MENU)
        lua.execute(r'''
            AzerothFieldbookAccountDB={}
            ns.RegisterWorldMapLayer('Nodes',function() return false end,function() end)
            local shows,hides=0,0
            HelpTip={ButtonStyle={Close=2},Point={LeftEdgeCenter=7}}
            function HelpTip:Show(parent,info,anchor)
                assert(parent==WorldMapFrame and anchor==filter)
                assert(info.text=='Click the drop down list for Azeroth Fieldbook filters')
                assert(info.targetPoint==7 and info.autoHideWhenTargetHides)
                shows=shows+1;return true
            end
            function HelpTip:Hide() hides=hides+1 end
            WorldMapFrame=CreateFrame('Frame');WorldMapFrame:Hide()
            filter=CreateFrame('DropdownButton',nil,WorldMapFrame)
            filter.worldMapFilters={};function filter:GetWorldMapFilters() return self.worldMapFilters end
            WorldMapFrame.overlayFrames={filter}
            for _,frame in ipairs(objects) do
                if frame.scripts.OnEvent then frame.scripts.OnEvent(frame,'ADDON_LOADED','Blizzard_WorldMap') end
            end
            nextFrame();assert(shows==0 and not AzerothFieldbookAccountDB.worldMapFiltersTutorialSeen)
            WorldMapFrame:Show();WorldMapFrame.scripts.OnShow(WorldMapFrame);nextFrame()
            assert(shows==1 and AzerothFieldbookAccountDB.worldMapFiltersTutorialSeen)
            filter.scripts.OnMouseDown(filter);assert(hides==1)
            WorldMapFrame:Hide();WorldMapFrame:Show();WorldMapFrame.scripts.OnShow(WorldMapFrame);nextFrame();assert(shows==1)
        ''')
        # Reload the module with the same saved account preference.
        from ui_test_harness import ROOT
        lua.execute((ROOT/'WorldMapLayers.lua').read_text(encoding='utf-8'), 'AzerothFieldbook', lua.globals().ns)
        lua.execute("HelpTip.Show=function() error('Tutorial repeated after reload') end; ns.RegisterWorldMapLayer('Nodes',function() return false end,function() end);nextFrame()")

    def test_suppressed_tutorial_does_not_consume_first_display(self):
        lua=new_ui_client()
        lua.execute(MENU)
        lua.execute(r'''
            AzerothFieldbookAccountDB={}
            ns.RegisterWorldMapLayer('Nodes',function() return false end,function() end)
            WorldMapFrame=CreateFrame('Frame');WorldMapFrame:Hide()
            local filter=CreateFrame('DropdownButton',nil,WorldMapFrame)
            filter.worldMapFilters={};function filter:GetWorldMapFilters() return self.worldMapFilters end
            WorldMapFrame.overlayFrames={filter}
            local allowed=false
            HelpTip={ButtonStyle={Close=2},Point={LeftEdgeCenter=7},Hide=function() end,
                Show=function() return allowed end}
            for _,frame in ipairs(objects) do
                if frame.scripts.OnEvent then frame.scripts.OnEvent(frame,'PLAYER_LOGIN') end
            end
            WorldMapFrame:Show();WorldMapFrame.scripts.OnShow(WorldMapFrame);nextFrame();assert(not AzerothFieldbookAccountDB.worldMapFiltersTutorialSeen)
            allowed=true;WorldMapFrame:Hide();WorldMapFrame:Show();WorldMapFrame.scripts.OnShow(WorldMapFrame);nextFrame()
            assert(AzerothFieldbookAccountDB.worldMapFiltersTutorialSeen)
        ''')

    def test_nodes_filter_updates_compendium_checkbox_visible_and_after_reopening(self):
        lua=client(ui=True)
        lua.execute(MENU)
        lua.execute(r'''
            ns.CreateGatheringMapPins(journal)
            shell:ShowSection('gathering');local book=gathering.frame
            modifier(nil,root)
            local checkbox=book.mapOptions.worldMap
            assert(not checkbox:GetChecked())
            for _,on in ipairs({true,false}) do
                entries.Nodes.toggle()
                book.scripts.OnUpdate(book,0.25)
                assert(checkbox:GetChecked()==on)
                assert(not book.mapOptions.minimap:GetChecked())
            end
            shell:Hide();entries.Nodes.toggle();shell:ShowSection('gathering')
            assert(checkbox:GetChecked())
            checkbox:SetChecked(false);checkbox.scripts.OnClick(checkbox)
            assert(not entries.Nodes.selected())
        ''')

    def test_menu_can_load_after_layers_without_duplicate_hooks(self):
        lua=new_ui_client()
        lua.execute("ns.RegisterWorldMapLayer('Points',function() return true end,function() end)")
        lua.execute(MENU)
        lua.execute(r'''
            for _,frame in ipairs(objects) do
                if frame.scripts and frame.scripts.OnEvent then
                    frame.scripts.OnEvent(frame,'ADDON_LOADED','Blizzard_Menu')
                    frame.scripts.OnEvent(frame,'ADDON_LOADED','Blizzard_WorldMap')
                end
            end
            assert(calls==1);modifier(nil,root);assert(entries.Points.selected())
        ''')

    def test_native_menu_registers_once_with_stable_order_and_read_only_guard(self):
        lua=new_ui_client()
        lua.execute(MENU)
        lua.execute(r'''
            local values={};local writable=true
            for _,name in ipairs({'Nodes','Merchants','Zones','Labels','Points'}) do
                local key=name
                ns.RegisterWorldMapLayer(key,function() return values[key]==true end,
                    function(on) values[key]=on end,function() return writable end)
            end
            assert(calls==1,'One native hook even when journals register separately')
            modifier(nil,root)
            assert(table.concat(order,',')=='Points,Labels,Zones,Merchants,Nodes')
            for _,entry in pairs(entries) do assert(entry.selectionIgnored) end
            entries.Nodes.toggle();assert(entries.Nodes.selected() and not entries.Merchants.selected())
            writable=false;entries.Nodes.toggle();assert(entries.Nodes.selected())
            modifier(nil,root);assert(entries.Nodes.enabled==false)
            ns.RegisterWorldMapLayer('Nodes',function() return false end,function() error('new journal') end)
            assert(calls==1);modifier(nil,root);assert(not entries.Nodes.selected(),'Rebinding replaces stale journals')
        ''')

    def test_clicks_defer_and_coalesce_redraws_and_drop_replaced_journals(self):
        lua=new_ui_client()
        lua.execute(MENU)
        lua.execute(r'''
            local value,draws=false,0
            ns.RegisterWorldMapLayer('Nodes',function() return value end,function(on) value=on end,nil,function()
                assert(not inMenuCallback,'No map rendering on the menu response stack')
                draws=draws+1
            end)
            modifier(nil,root)
            entries.Nodes.toggle();assert(value and draws==0,'Preference and check state change immediately')
            entries.Nodes.toggle();entries.Nodes.toggle();nextFrame()
            assert(value and draws==1,'One redraw for rapid clicks using the final preference')
            nextFrame();assert(draws==1,'Worker sleeps once the queue is drained')
            entries.Nodes.toggle()
            local previous=entries.Nodes
            ns.RegisterWorldMapLayer('Nodes',function() return true end,function() error('stale menu') end)
            nextFrame();assert(draws==1,'Do not redraw a replaced journal')
            previous.toggle();assert(not value,'An already-open menu cannot change the old journal')
        ''')

    def test_nodes_use_existing_world_setting_without_changing_minimap_or_evidence(self):
        lua=client(ui=True)
        lua.execute(MENU)
        lua.execute(r'''
            WorldMapFrame=CreateFrame('Frame');WorldMapFrame:Show()
            local canvas=CreateFrame('Frame',nil,WorldMapFrame);canvas:SetSize(1000,600)
            function WorldMapFrame:GetCanvas() return canvas end
            function WorldMapFrame:GetMapID() return 37 end
            journal:RecordInteraction('herb','Silverleaf',{mapID=37,name='Elwynn',point={x=2000,y=3000,seenAt=10}},'Elwynn',10)
            journal:SetShowNodesOn('minimap',true)
            local pins=ns.CreateGatheringMapPins(journal)
            local refresh=pins.RefreshWorld
            function pins:RefreshWorld() assert(not inMenuCallback);return refresh(self) end
            modifier(nil,root);assert(not entries.Nodes.selected())
            entries.Nodes.toggle()
            assert(journal:ShowNodesOn('worldMap') and journal:ShowNodesOn('minimap'))
            assert(#pins.worldPins==0,'No frames created while handling the click');nextFrame()
            assert(pins.worldPins[1]:IsShown())
            entries.Nodes.toggle();nextFrame();assert(not pins.worldPins[1]:IsShown())
            assert(journal:ShowNodesOn('minimap'))
            journal.readOnly=true;entries.Nodes.toggle();assert(not journal:ShowNodesOn('worldMap'))
        ''')

    def test_merchants_use_recorded_locations_zoom_cache_and_map_lifecycle(self):
        lua=new_ledger()
        lua.execute(MENU)
        lua.execute(r'''
            local merchant=visit()
            local trainer=j:New('Trainer');trainer.roles.trainer=true
            local unknown=j:New('Unlocated merchant');unknown.roles.merchant=true
            local original=#merchant.sightings
            WorldMapFrame=CreateFrame('Frame');WorldMapFrame:Show()
            local canvas=CreateFrame('Frame',nil,WorldMapFrame);canvas:SetSize(1000,600)
            local id,scale=101,1
            function WorldMapFrame:GetCanvas() return canvas end
            function WorldMapFrame:GetMapID() return id end
            function WorldMapFrame:GetCanvasScale() return scale end
            local levels={PIN_FRAME_LEVEL_FOG_OF_WAR=2006,PIN_FRAME_LEVEL_MAP_HIGHLIGHT=2009,
                PIN_FRAME_LEVEL_AREA_POI=2023,PIN_FRAME_LEVEL_QUEST_OFFER=2228}
            function WorldMapFrame:GetPinFrameLevelsManager()
                return {GetValidFrameLevel=function(_,kind) return levels[kind] end}
            end
            local pins=ns.CreateLedgerWorldPins(j)
            local refresh=pins.Refresh
            function pins:Refresh() assert(not inMenuCallback);return refresh(self) end
            modifier(nil,root);assert(not entries.Merchants.selected())
            entries.Merchants.toggle()
            assert(#pins.pins==0,'No merchant frames created while handling the click');nextFrame()
            assert(entries.Merchants.selected() and #pins.pins==1)
            local pin=pins.pins[1];assert(pin.row.entry==merchant and pin:IsShown())
            local questieObjective=2020
            assert(pin:GetFrameLevel()>levels.PIN_FRAME_LEVEL_FOG_OF_WAR)
            assert(pin:GetFrameLevel()<questieObjective and pin:GetFrameLevel()<levels.PIN_FRAME_LEVEL_QUEST_OFFER)
            levels.PIN_FRAME_LEVEL_MAP_HIGHLIGHT=2089
            pins:Refresh();assert(pin:GetFrameLevel()==2089,'Follow shifted map layers without a hardcoded level')
            pin.scripts.OnEnter(pin);assert(GameTooltip:IsOwned(pin))
            local count=#objects;scale=2;pins:Refresh()
            assert(#objects==count and pin:GetScale()==0.5 and #merchant.sightings==original)
            id=102;pins:Refresh();assert(not pin:IsShown())
            id=101;pins:Refresh();assert(pin:IsShown())
            WorldMapFrame:Hide();WorldMapFrame.scripts.OnHide(WorldMapFrame)
            assert(not pin:IsShown() and not pins.frame:IsShown())
            WorldMapFrame:Show();WorldMapFrame.scripts.OnShow(WorldMapFrame);assert(pin:IsShown())
            entries.Merchants.toggle();nextFrame();assert(not pin:IsShown())
            assert(ns.CreateLedgerJournal(saved).state.showMerchantsOnWorldMap==false)
            j.readOnly=true;entries.Merchants.toggle();assert(not entries.Merchants.selected())
        ''')

    def test_merchants_nested_types_keep_the_master_compact_and_remember_the_subset(self):
        lua=new_ledger()
        lua.execute(MENU)
        lua.execute(r'''
            WorldMapFrame=CreateFrame('Frame');WorldMapFrame:Show()
            local canvas=CreateFrame('Frame',nil,WorldMapFrame);canvas:SetSize(1000,600)
            function WorldMapFrame:GetCanvas() return canvas end
            function WorldMapFrame:GetMapID() return 101 end
            local people={}
            for index,key in ipairs(L.roleOrder) do
                local e=j:New(key);people[key]=e;e.roles[key]=true
                if key=='repair' or key=='innkeeper' then e.roles.merchant=true end
                j:Sighting(e,{zone='Town',mapID=101,x=1000*index,y=3000,precision='npc'},now)
            end
            people.innkeeper.mapIcon='bag'
            local pins=ns.CreateLedgerWorldPins(j)
            local refresh=pins.Refresh
            function pins:Refresh() assert(not inMenuCallback);refresh(self) end
            modifier(nil,root)
            assert(table.concat(order,',')=='Merchants')
            local master=entries.Merchants;local types=master.children
            assert(L.Count(types)==9 and not master.selected())
            for _,v in pairs(types) do assert(v.selectionIgnored and v.enabled and not v.selected()) end
            local inn=types[L.IconLabel('innkeeper','Innkeepers')]
            local teacher=types[L.IconLabel('trainer','Trainers')]
            inn.toggle();assert(master.selected() and inn.selected() and not teacher.selected() and #pins.pins==0)
            nextFrame();assert(pins.visibleCount==1 and pins.pins[1].row.entry==people.innkeeper)
            assert(pins.pins[1].icon.texture:find('INV_Misc_Bag_07',1,true))
            teacher.toggle();nextFrame();assert(pins.visibleCount==2 and not types['All types'].selected())
            master.toggle();nextFrame();assert(pins.visibleCount==0 and not teacher.selected())
            master.toggle();nextFrame();assert(pins.visibleCount==2 and teacher.selected())
            local loaded=ns.CreateLedgerJournal(saved)
            assert(loaded.state.worldMapServices.trainer and loaded.state.worldMapServices.innkeeper)
            types['All types'].toggle();nextFrame();assert(pins.visibleCount==8 and types['All types'].selected())
            inn.toggle();nextFrame();assert(pins.visibleCount==7,'Innkeepers cannot leak through General vendors')
            master.toggle();teacher.toggle();nextFrame();assert(pins.visibleCount==1)
            teacher.toggle();nextFrame();assert(not master.selected() and pins.visibleCount==0)
            j.readOnly=true;inn.toggle();assert(not master.selected())
            modifier(nil,root);assert(not entries.Merchants.children['All types'].enabled)
            j.readOnly=false
            ns.CreateLedgerWorldPins(loaded);teacher.toggle();assert(not master.selected(),'Old submenu is inert after rebinding')
        ''')

    def test_overlapping_contacts_cycle_keep_provenance_and_split_on_zoom(self):
        lua=new_ledger()
        lua.execute(r'''
            WorldMapFrame=CreateFrame('Frame');WorldMapFrame:Show()
            local canvas=CreateFrame('Frame',nil,WorldMapFrame);canvas:SetSize(1000,600)
            function WorldMapFrame:GetCanvas() return canvas end
            function WorldMapFrame:GetMapID() return 101 end
            sublabel='Innkeeper';repair=false
            local source=visit();local receiver=ns.CreateLedgerJournal({})
            local inn=import(receiver,reportFor(source))
            local vendor=receiver:New('General vendor');vendor.roles.merchant=true
            receiver:Sighting(vendor,{mapID=101,x=2630,y=7500,zone='Town',subzone='',precision='npc'},now+1)
            receiver.state.showMerchantsOnWorldMap=true
            local create=CreateFrame
            function CreateFrame(kind,...)
                local f=create(kind,...)
                if kind=='FontString' then
                    function f:GetFont() return 'original',11,'' end
                    function f:SetFont(path,size,flags) self.font=path;self.fontSize=size;self.flags=flags end
                end
                return f
            end
            local pins=ns.CreateLedgerWorldPins(receiver);local pin=pins.pins[1]
            assert(pins.visibleCount==1 and pin.row.entry==inn and pin.count:GetText()=='2' and pin.count:IsShown())
            assert(not pin.badge and pin.count.point[2]==pin and pin.count.point[3]=='BOTTOMRIGHT')
            assert(pin.count.font=='original' and pin.count.fontSize==11 and pin.count.flags=='OUTLINE')
            pin.scripts.OnEnter(pin)
            assert(snapshot(GameTooltip.lines):find('Innkeeper (reported)',1,true))
            assert(snapshot(GameTooltip.lines):find('Merchant (reported)',1,true) and pin.icon.vertexColor[1]==0.55)
            local count=#objects
            local anchors,place=0,pin.SetPoint
            function pin:SetPoint(...) anchors=anchors+1;place(self,...) end
            pin.scripts.OnClick(pin);pins:Refresh()
            assert(GameTooltip:GetText()==vendor.name and pin.row.entry==vendor and pin.icon.vertexColor[1]==1)
            assert(anchors==0,'A stationary map must not reposition every button each tick')
            pin.scripts.OnClick(pin);assert(pin.row.entry==inn and #objects==count)
            canvas:SetFrameLevel(80);pins:Refresh()
            assert(pin:GetFrameLevel()==canvas:GetFrameLevel()+1 and pin.row.entry==inn)
            for _,scale in ipairs({1.1,1.2,1.3}) do
                canvas:SetScale(scale);pins.frame.scripts.OnUpdate(pins.frame,1/60)
                assert(pin.count:IsShown() and math.abs(pin.count:GetEffectiveScale()-1)<0.00001)
                assert(math.abs(pin:GetWidth()*pin:GetEffectiveScale()-14)<0.00001)
            end
            canvas:SetScale(2);pins.frame.scripts.OnUpdate(pins.frame,1/60)
            assert(pins.visibleCount==2 and not pin.count:IsShown())
            assert(pin:GetWidth()*pin:GetEffectiveScale()==14 and pin.row.entry==vendor)
            receiver.state.worldPinSize=24;pins:Refresh()
            assert(pins.visibleCount==1 and pin:GetWidth()*pin:GetEffectiveScale()==24)
            assert(not pins.pins[2]:IsShown() and not pins.pins[2].row)
            local same=receiver:New('Another vendor');same.roles.merchant=true
            receiver:Sighting(same,{mapID=101,x=2630,y=7500,zone='Town',subzone='',precision='npc'},now-1)
            receiver:Changed(same.id);pins:Refresh()
            assert(pin.count:GetText()=='3')
            canvas:SetScale(10);pins:Refresh();assert(pins.visibleCount==2 and pin.count:GetText()=='2')
            assert(receiver:Annotate(same.id,'',nil,nil,nil,'book'));pins:Refresh()
            assert(pin.row.entry==same and pin.icon.texture==L.mapIcons.book[3])
            local old=canvas;canvas=CreateFrame('Frame',nil,WorldMapFrame)
            canvas:SetSize(old:GetWidth(),old:GetHeight());canvas:SetScale(old:GetScale());canvas:SetFrameLevel(old:GetFrameLevel())
            pins:Refresh();assert(pin:GetParent()==canvas and pin.row.entry==same)
        ''')

    def test_reported_merchants_remain_labelled_as_reported(self):
        lua=new_ledger()
        lua.execute(MENU)
        lua.execute(r'''
            local merchant=visit();local recipient=ns.CreateLedgerJournal({})
            import(recipient,reportFor(merchant))
            WorldMapFrame=CreateFrame('Frame');WorldMapFrame:Show()
            local canvas=CreateFrame('Frame',nil,WorldMapFrame);canvas:SetSize(1000,600)
            function WorldMapFrame:GetCanvas() return canvas end
            function WorldMapFrame:GetMapID() return 101 end
            local pins=ns.CreateLedgerWorldPins(recipient)
            modifier(nil,root);entries.Merchants.toggle();nextFrame()
            assert(#pins.pins==1 and pins.pins[1].row.point.reported)
            pins.pins[1].scripts.OnEnter(pins.pins[1])
            local found=false
            for _,line in ipairs(GameTooltip.lines) do if line.text:find('Reported by',1,true) then found=true end end
            assert(found)
        ''')


if __name__ == '__main__':
    unittest.main()
