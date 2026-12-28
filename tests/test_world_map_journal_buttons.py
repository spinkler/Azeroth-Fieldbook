"""Viewed-zone navigation, placement among foreign map controls and the saved switch."""
import unittest

import test_locations as locations


class WorldMapJournalButtonTests(unittest.TestCase):
    def setUp(self):
        self.lua = locations.LocationsWindowTests().client(book=True)
        for module in ('SectionVisibility.lua', 'AtlasJournal.lua', 'AtlasUI.lua', 'AtlasMap.lua',
                       'LedgerJournal.lua', 'LedgerIcons.lua', 'LedgerReports.lua', 'LedgerMap.lua', 'LedgerBook.lua',
                       'GatheringJournal.lua', 'GatheringModels.lua', 'GatheringLocationsWindow.lua',
                       'GatheringMapPins.lua', 'GatheringBook.lua', 'WorldMapJournalDrawer.lua', 'WorldMapJournalButtons.lua'):
            self.lua.execute((locations.ROOT / module).read_text(encoding='utf-8'),
                             'AzerothFieldbook', self.lua.globals().ns)
        self.lua.execute('''
            AzerothFieldbookDB=db
            shell=ns.CreateBestiaryBook(j):GetShell()
            merchants=ns.CreateLedgerJournal({})
            ledger=ns.CreateLedgerBook(merchants,{},shell)
            resources=ns.CreateGatheringJournal({})
            gathering=ns.CreateGatheringBook(resources,shell)
            gathering.mapPins=ns.CreateGatheringMapPins(resources)
            GameTooltip={SetOwner=function(self,b) self.owner=b end,
                IsOwned=function(self,b) return self.owner==b end,
                Hide=function(self) self.owner=nil end,Show=function() end,
                SetText=function(self) self.lines={} end,
                AddLine=function(self,s) self.lines[#self.lines+1]=s;self.line=s end}
            function hooksecurefunc(frame,key,post)
                local original=frame[key]
                frame[key]=function(...) original(...);post(...) end
            end
            function HideUIPanel(frame) frame:Hide() end
            ns.InitializeWorldMapJournalButtons(j,shell,ledger,gathering)
            assert(not AzerothFieldbookWorldMapBestiaryButton)
            map=CreateFrame('Frame',nil,UIParent)
            map.BlackoutFrame=CreateFrame('Frame',nil,map)
            map.BlackoutFrame:SetFrameStrata('LOW');map.BlackoutFrame:SetFrameLevel(6)
            view=CreateFrame('Frame',nil,map); map.ScrollContainer=view
            function view:GetFrameStrata() return 'MEDIUM' end
            function view:GetRect() return 100,100,400,300 end
            local canvas=CreateFrame('Frame',nil,view)
            function map:GetCanvas() return canvas end
            function canvas:GetChildren() error('Map pins must not be scanned') end
            local maps={[1]={name='Continent',mapType=2},[2]={name='Test zone',mapType=3},
                [3]={name='Unknown zone',mapType=3},[4]={name='Cave',mapType=5,parentMapID=2}}
            function C_Map.GetMapInfo(id) return maps[id] end
            viewed=2
            function map:GetMapID() return viewed end
            function map:OnMapChanged() end
            function showMap() map:Show();map.scripts.OnShow(map) end
            function browse(id) viewed=id;showMap();map:OnMapChanged() end
            WorldMapFrame=map
            for _,f in ipairs(objects) do
                if f.scripts.OnEvent then f.scripts.OnEvent(f,'ADDON_LOADED','Blizzard_WorldMap') end
            end
            icon=assert(AzerothFieldbookWorldMapBestiaryButton)
            coin=assert(AzerothFieldbookWorldMapMerchantButton)
            leaf=assert(AzerothFieldbookWorldMapGatheringButton)
            function clickJournal(button)
                button.scripts.OnClick(button,'RightButton')
            end
            function toggleDrawer(button)
                button=button or icon;button.scripts.OnClick(button,'LeftButton')
            end
        ''')

    def open_drawer(self, first='icon'):
        self.lua.globals().initialButton = self.lua.globals()[first]
        self.lua.execute('''
            view:SetSize(400,300)
            left,right=500,900
            function map:GetLeft() return left end
            function map:GetRight() return right end
            canvas=map:GetCanvas();canvas:SetSize(1000,668)
            local create=CreateFrame
            function CreateFrame(kind,name,parent,...)
                local frame=create(kind,name,parent,...)
                if kind=='Button' then
                    function frame:RegisterForClicks(...) self.clicks={...} end
                end
                if kind=='Frame' and parent==canvas then
                    function frame:SetAllPoints(anchor)
                        self.anchor=anchor;layer=self
                        function self:GetWidth() return self.anchor:GetWidth() end
                        function self:GetHeight() return self.anchor:GetHeight() end
                    end
                end
                return frame
            end
            function tick()
                for _,f in ipairs(objects) do
                    if f.parent==view and f:IsVisible() and f.scripts.OnUpdate then f.scripts.OnUpdate(f,0.5) end
                end
            end
            function row(id)
                for _,f in ipairs({panel:GetChildren()}) do if f.id==id and f:IsVisible() then return f end end
            end
            function pick(id,button) local r=assert(row(id));r.scripts.OnClick(r,button or 'LeftButton') end
            function visibleText(s)
                for _,f in ipairs(objects) do
                    if f.parent==panel and f:IsVisible() and f:GetText()==s then return f end
                end
            end
            function record(entry,id,x,y,mode)
                ns.CreatureLocations.Record(entry,{mapID=id,name=id==3 and 'Unknown zone' or 'Test zone',
                    width=4000,height=3000,point={x=x,y=y,seenAt=now}},mode)
            end
            function contact(name,role,id,x,y)
                local item=merchants:New(name);item.roles[role]=true;item.personal=true
                merchants:Sighting(item,{zone=id==3 and 'Unknown zone' or 'Test zone',subzone='',
                    mapID=id,x=x,y=y,precision=x and 'npc' or 'unknown'},now)
                merchants:Changed(item.id);return item
            end
            function gather(kind,name,id,x,y,stamp)
                local zone=id==3 and 'Unknown zone' or 'Test zone'
                local mapInfo={mapID=id,name=zone}
                if not x then return resources:Discover(kind,name,now,zone,mapInfo) end
                mapInfo.point={x=x,y=y,seenAt=stamp or now}
                return resources:RecordInteraction(kind,name,mapInfo,zone,stamp or now)
            end
            toggleDrawer(initialButton)
            drawer=assert(AzerothFieldbookWorldMapJournalDrawer)
            panel=drawer:GetChildren()
            for _,f in ipairs({panel:GetChildren()}) do
                if rawget(f,'ResetFilters') then filter=f end
                if f.kind=='EditBox' then search=f end
            end
            assert(filter and search and drawer.open and drawer:IsVisible() and not shell:IsSectionShown('bestiary'))
            MenuResponse={Refresh=2}
            local function menu()
                local m={}
                function m:CreateButton(label,action) local group=menu();group.click=action;self[label]=group;return group end
                function m:CreateRadio(label,checked,action)
                    self[label]={checked=checked,click=action,SetResponse=function() end};return self[label]
                end
                m.CreateCheckbox=m.CreateRadio
                function m:CreateDivider() end
                function m:CreateTitle() end
                return m
            end
            MenuUtil={CreateContextMenu=function(owner,build) eq(owner,filter);options=menu();build(owner,options) end}
        ''')

    def test_drawer_menus_exclude_locations_and_keep_journal_filters_separate(self):
        self.open_drawer('coin')
        self.lua.execute('''
            local a=contact('Albert','merchant',2,2500,5000)
            local z=contact('Zara','trainer',2,4500,7000)
            local ore=gather('mineral','Copper Vein',2,2600,4800)
            local herb=gather('herb','Silverleaf',2,6600,8100)
            merchants:Favourite(z.id);tick()
            filter.scripts.OnClick(filter,'LeftButton')
            assert(options.Roles and options['Contact source'] and options.Favourites and options.Recipes and options.Duplicates)
            assert(not options['Current Zone'] and not options['Zone / location'] and not options.Locations)
            pick(a.id);options.Roles.Trainer.click()
            assert(row(z.id) and not row(a.id) and not ledger.mapPins.pins[1]:IsShown())
            options.Favourites.click();options['Contact source'].Personal.click()
            assert(row(z.id) and not next(ledger.state.roles) and not ledger.state.favourites)
            search:SetText('Zar');toggleDrawer(leaf)
            filter.scripts.OnClick(filter,'LeftButton')
            assert(options.Herbs and options.Minerals and not options.Locations and not options.Roles)
            pick(ore);options.Herbs.click()
            assert(row(herb) and not row(ore) and gathering.mapPins.worldPins[1]:IsShown())
            pick(herb);eq(gathering.mapPins.visibleCount,2)
            options.Minerals.click();assert(row(ore).check:IsShown() and not row(herb))
            search:SetText('vein');toggleDrawer(coin);eq(search:GetText(),'Zar')
            filter.scripts.OnClick(filter,'LeftButton')
            assert(options.Roles.Trainer.checked() and options.Favourites.checked())
            filter.scripts.OnClick(filter,'RightButton')
            assert(row(a.id) and row(z.id) and search:GetText()=='')
            toggleDrawer(leaf);eq(search:GetText(),'vein');assert(not row(ore).check:IsShown())
            filter.scripts.OnClick(filter,'RightButton')
            assert(row(herb) and row(ore) and search:GetText()=='')
        ''')

    def test_gathering_option_and_section_visibility_only_affect_their_own_drawer(self):
        self.open_drawer('leaf')
        self.lua.execute('''
            eq(icon.lastTop,4);eq(coin.lastTop,38);eq(leaf.lastTop,72)
            local herb=gather('herb','Silverleaf',2,6600,8100);tick();pick(herb)
            local dot=gathering.mapPins.worldPins[1]
            j:SetWorldMapBestiaryButton(false);eq(leaf.lastTop,38)
            assert(drawer.open and dot:IsVisible())
            shell:ShowSection('bestiary');shell:TogglePage('options')
            local o=shell.sections.bestiary.pages.options;o.scripts.OnShow(o)
            local toggle=o.showWorldMapGatheringButton
            assert(o.activeTab=='General' and toggle:IsShown() and toggle:GetChecked())
            toggle:SetChecked(false);toggle.scripts.OnClick(toggle)
            assert(db.showWorldMapGatheringButton==false and not leaf:IsShown() and coin:IsShown())
            assert(not drawer.open and not drawer:IsShown() and not dot:IsShown())
            browse(2);assert(not leaf:IsShown())
            toggle:SetChecked(true);toggle.scripts.OnClick(toggle)
            assert(leaf:IsShown() and not drawer.open)
            toggleDrawer(coin);shell:SetSectionEnabled('gathering',false)
            assert(drawer.open and not leaf:IsShown() and coin:IsShown())
            shell:SetSectionEnabled('gathering',true);toggleDrawer(leaf);pick(herb)
            shell:SetSectionEnabled('gathering',false)
            assert(not drawer.open and not dot:IsShown() and not leaf:IsShown())
        ''')

    def test_one_drawer_swaps_in_place_and_restores_each_journals_search(self):
        self.open_drawer()
        self.lua.execute('''
            record(e,2,3600,4000,'observations');e.rank='Elite';j:Touch();tick()
            local vendor=contact('Talia','merchant',2,2500,5000)
            local herb=gather('herb','Silverleaf',2,4400,5000)
            local first=row(42);search:SetText('creat');pick(42);assert(layer:IsVisible())
            toggleDrawer(coin)
            assert(drawer.open and visibleText('Merchant’s Ledger') and first==row(vendor.id))
            eq(panel.point[4],0);eq(search:GetText(),'');assert(not layer:IsVisible())
            assert(not first.rankIcon:IsShown() and not first.levels:IsShown() and first.icon:IsShown())
            assert(not visibleText('Tracking: Observations') and not shell:IsSectionShown('merchants'))
            search:SetText('taL');pick(vendor.id)
            local pin=ledger.mapPins.pins[1];assert(pin:IsVisible())
            toggleDrawer(leaf)
            eq(row(herb),first);eq(search:GetText(),'');assert(not pin:IsShown())
            assert(visibleText("Gatherer's Compendium") and drawer:IsVisible())
            pick(herb);local node=gathering.mapPins.worldPins[1];assert(node:IsVisible() and first.check:IsShown())
            toggleDrawer(icon)
            eq(search:GetText(),'creat');eq(row(42),first)
            assert(not first.check:IsShown() and not visibleText('Clear All'))
            assert(not node:IsShown() and not layer:IsVisible() and not first.icon:IsShown())
            assert(first.rankIcon:IsShown() and first.levels:IsShown() and not first.selected:IsShown())
            toggleDrawer(coin);eq(search:GetText(),'taL');assert(not pin:IsShown())
            toggleDrawer(coin);assert(not drawer.open)
        ''')

    def test_merchant_pins_use_recorded_stops_stay_small_and_restore_the_normal_layer(self):
        self.open_drawer('coin')
        self.lua.execute('''
            local a=contact('Air master','transport',2,2500,5000)
            merchants:Sighting(a,{zone='Test zone',subzone='',mapID=2,x=3500,y=6000,precision='npc'},now-1)
            merchants:Sighting(a,{zone='Test zone',subzone='Hill',mapID=2,x=2500,y=5000,precision='npc'},now-2)
            merchants:Sighting(a,{zone='Unknown zone',subzone='',mapID=3,x=1000,y=2700,precision='npc'},now-3)
            local vendor=contact('Vendor','merchant',2,5000,5000)
            local trainer=contact('Trainer','trainer',2)
            local remote=contact('Remote','merchant',3,1500,2300)
            tick();assert(row(vendor.id) and row(a.id) and row(trainer.id) and not row(remote.id))
            local pins=ledger.mapPins
            pick(a.id);eq(#pins.pins,2);assert(visibleText('2 recorded positions'))
            local pin=pins.pins[1];eq(pin.row.entry,a);assert(pin.icon.textureID:find('FlightMaster',1,true))
            eq(pin.icon.textureID,row(a.id).icon.textureID);eq(pin.point[4],250);eq(pin.point[5],-334)
            eq(pin:GetWidth(),14);eq(pin:GetHeight(),14)
            canvas:SetScale(2);pins.frame.scripts.OnUpdate(pins.frame,1/60)
            eq(pin:GetScale(),0.5);eq(pin.point[4],500)
            eq(pin:GetWidth()*pin:GetEffectiveScale(),14)
            pick(vendor.id);eq(pin.row.entry,vendor);assert(not pins.pins[2]:IsShown())
            assert(pin.icon.textureID:find('INV_Misc_Coin_01',1,true))
            pick(trainer.id);assert(not pin:IsShown() and visibleText('No positions on this map.'))
            pick(trainer.id);assert(not pin:IsShown() and not merchants.state.showMerchantsOnWorldMap)
            merchants.state.showMerchantsOnWorldMap=true;pins:Refresh()
            eq(pins.visibleCount,2);eq(pin.row.entry,a);eq(pins.pins[2].row.entry,vendor)
            merchants.state.worldMapServices={merchant=true};merchants:Changed();pins:Refresh()
            eq(pin.row.entry,vendor)
            pick(a.id);eq(pin.row.entry,a);assert(pins.pins[2]:IsVisible())
            pick(a.id);eq(pin.row.entry,vendor);assert(merchants.state.showMerchantsOnWorldMap)
            assert(not pins.pins[2]:IsShown())
        ''')

    def test_right_click_opens_the_displayed_member_of_a_numbered_contact_pin(self):
        self.open_drawer('coin')
        self.lua.execute('''
            local supplier=contact('Albert','merchant',2,2500,5000)
            local teacher=contact('Zara','trainer',2,2500,5000)
            merchants.state.showMerchantsOnWorldMap=true
            local pins=ledger.mapPins;pins:Refresh()
            local pin=pins.pins[1]
            eq(table.concat(pin.clicks,','),'LeftButtonUp,RightButtonUp')
            assert(pins.visibleCount==1 and pin.row.entry==teacher)
            pin.scripts.OnEnter(pin)
            local hint='Right-click to open this contact in the Merchant’s Ledger.'
            assert(table.concat(GameTooltip.lines):find('Left-click to cycle.',1,true))
            eq(GameTooltip.line,hint)
            pin.scripts.OnClick(pin,'RightButton')
            assert(shell:IsSectionShown('merchants') and ledger.state.selected==teacher.id)
            assert(map:IsShown() and drawer.open and not GameTooltip:IsOwned(pin))
            assert(pin.row.entry==teacher and focusedWindow==shell:GetFrame())
            ledger.main.search:SetText('Zara')
            pin.scripts.OnEnter(pin);pin.scripts.OnClick(pin,'LeftButton')
            eq(GameTooltip.line,hint)
            assert(pin.row.entry==supplier and ledger.state.selected==teacher.id)
            pin.scripts.OnClick(pin,'RightButton')
            assert(ledger.state.selected==supplier.id and ledger.state.query=='' and pin.row.entry==supplier)
        ''')

    def test_right_click_opens_drawer_and_regular_pins_without_requiring_a_shortcut(self):
        self.open_drawer('coin')
        self.lua.execute('''
            local vendor=contact('Albert','merchant',2,2500,5000)
            local teacher=contact('Zara','trainer',2,4500,7000)
            tick();pick(teacher.id)
            local pins=ledger.mapPins;local pin=pins.pins[1]
            assert(not merchants.state.showMerchantsOnWorldMap and pin.row.entry==teacher)
            search:SetFocus()
            pin.scripts.OnEnter(pin)
            assert(not table.concat(GameTooltip.lines):find('Left-click',1,true))
            assert(GameTooltip.line:find('Right-click to open',1,true))
            pin.scripts.OnClick(pin,'RightButton')
            assert(shell:IsSectionShown('merchants') and ledger.state.selected==teacher.id and map:IsShown() and not search.focus)
            toggleDrawer(coin);j:SetWorldMapMerchantButton(false);assert(not coin:IsShown())
            merchants.state.showMerchantsOnWorldMap=true;merchants.state.worldMapServices={merchant=true}
            merchants:Changed();pins:Refresh();assert(pin.row.entry==vendor)
            j:SetCloseMapOnJournalOpen(true)
            pin.scripts.OnClick(pin,'RightButton')
            assert(not map:IsShown() and ledger.state.selected==vendor.id)
            showMap();shell:Hide()
            ns.InitializationBlocked=true;pin.scripts.OnClick(pin,'RightButton');ns.InitializationBlocked=nil
            assert(map:IsShown() and not shell:IsSectionShown('merchants'))
            shell:SetSectionEnabled('merchants',false)
            pin.scripts.OnEnter(pin);assert(not table.concat(GameTooltip.lines):find('Right-click',1,true))
            pin.scripts.OnClick(pin,'RightButton')
            assert(map:IsShown() and not shell:IsSectionShown('merchants'))
            shell:SetSectionEnabled('merchants',true)
            assert(merchants:Remove(vendor.id))
            pin.scripts.OnClick(pin,'RightButton')
            assert(map:IsShown() and not shell:IsSectionShown('merchants'))
        ''')

    def test_merchant_pin_follows_an_identity_link_before_the_map_refreshes(self):
        self.open_drawer('coin')
        self.lua.execute('''
            local old=contact('Albert','merchant',2,2500,5000)
            local current=merchants:New('Albert')
            merchants.state.showMerchantsOnWorldMap=true
            ledger.mapPins:Refresh();local pin=ledger.mapPins.pins[1]
            assert(pin.row.entry==old and merchants:Link(old.id,current.id))
            pin.scripts.OnClick(pin,'RightButton')
            assert(shell:IsSectionShown('merchants') and ledger.state.selected==current.id)
        ''')

    def test_merchant_drawer_updates_map_icons_and_ignores_hidden_types_when_selected(self):
        self.open_drawer('coin')
        self.lua.execute('''
            local teacher=contact('Teacher','trainer',2,4400,3200)
            teacher.sublabel='Mining Trainer'
            merchants.state.worldMapServices={merchant=true};merchants.state.showMerchantsOnWorldMap=true
            merchants:Changed(teacher.id);tick();pick(teacher.id)
            local pin=ledger.mapPins.pins[1]
            local function check(icon)
                tick();ledger.mapPins:Refresh()
                assert(pin:IsVisible() and pin.icon.textureID:find(icon,1,true))
                eq(pin.icon.textureID,row(teacher.id).icon.textureID)
            end
            check('Trade_Mining')
            merchants.state.mapIconStyle='services';merchants:Changed();check('Profession')
            assert(merchants:Annotate(teacher.id,'',nil,nil,nil,'reagents'));check('Reagents')
            merchants.state.worldPinSize=24;merchants:Changed();check('Reagents')
            eq(pin:GetWidth(),24);eq(row(teacher.id).icon:GetWidth(),16)
            pick(teacher.id);assert(not pin:IsVisible() and merchants.state.showMerchantsOnWorldMap)
        ''')

    def test_gathering_icons_use_the_primary_item_before_looting_and_on_row_reuse(self):
        self.open_drawer('leaf')
        self.lua.execute('''
            C_Item=C_Item or {}
            local icons={[3858]=101,[10620]=102,[13464]=103,[13465]=104,[2447]=105,[7911]=106}
            function C_Item.GetItemIconByID(id) return icons[id] end
            local mithril=gather('mineral','Mithril Deposit',2,2500,5000)
            local thorium=gather('mineral','Small Thorium Vein',2,3500,5100)
            local rich=gather('mineral','Ooze Covered Rich Thorium Vein',2,3600,5200)
            local sansam=gather('herb','Golden Sansam',2,4300,5300)
            local sage=gather('herb','Mountain Silversage',2,4500,5500)
            tick()
            eq(row(mithril).icon.textureID,101);eq(row(thorium).icon.textureID,102)
            eq(row(rich).icon.textureID,102);eq(row(sansam).icon.textureID,103)
            eq(row(sage).icon.textureID,104)
            local first=row(sansam)
            search:SetText('mithril');eq(row(mithril),first);eq(first.icon.textureID,101)
            pick(mithril);search:SetText('small');eq(row(thorium),first);eq(first.icon.textureID,102)
            assert(not first.check:IsShown())
            local localized=resources:RecordInteraction('herb','Friedensblume',
                {mapID=2,name='Test zone',point={x=1200,y=2400,seenAt=now}},'Test zone',now,219481)
            search:SetText('fried');eq(row(localized).icon.textureID,105)
            local shared={kind='mineral',modelFileID=219569,loot={[7911]={}}}
            eq(ns.GatheringResourceIcon(shared),106)
            icons[3858]=nil;search:SetText('mithril')
            eq(first.icon.textureID,ns.GatheringKinds.mineral.icon)
            assert(first.icon.textureID:find('Trade_Mining',1,true))
        ''')

    def test_world_map_icon_option_restyles_nodes_and_drawer_selections_in_place(self):
        self.open_drawer('leaf')
        self.lua.execute('''
            C_Item=C_Item or {}
            local icons={[765]=134190,[2770]=134566}
            function C_Item.GetItemIconByID(id) return icons[id] end
            local herb=gather('herb','Silverleaf',2,2500,5000,now)
            local ore=gather('mineral','Copper Vein',2,6000,2400,now-1)
            tick()
            local pins=gathering.mapPins
            resources:SetShowNodesOn('worldMap',true);pins:RefreshWorld()
            local first,second=pins.worldPins[1],pins.worldPins[2]
            local dot=first.texture.textureID
            assert(dot:find('GatheringDot.png',1,true) and first.border:IsShown())
            shell:ShowSection('bestiary');shell:TogglePage('options')
            local options=shell.sections.bestiary.pages.options;options.scripts.OnShow(options)
            local toggle=options.worldMapGatheringIcons
            local function setIcons(value)
                toggle:SetChecked(value);toggle.scripts.OnClick(toggle)
                pins.frame.scripts.OnUpdate(pins.frame,0.1)
            end
            local count=#objects
            local function checkIcon(pin,x)
                assert(pin.texture.textureID:find('GatheringIcons.png',1,true))
                eq(pin.texture.blendMode,'BLEND')
                assert(not pin.texture.mask and not pin.border:IsShown())
                local uv=pin.texture.texCoord
                eq(uv[1],(x+4)/512);eq(uv[2],(x+60)/512)
                eq(uv[3],4/512);eq(uv[4],60/512)
                for i=1,4 do eq(pin.texture.tint[i],1) end
            end
            setIcons(true)
            checkIcon(first,0);checkIcon(second,384)
            eq(first.point[4],250);eq(first.point[5],-334)
            first.scripts.OnEnter(first);assert(GameTooltip:IsOwned(first))
            setIcons(false)
            eq(first.texture.textureID,dot);eq(second.texture.textureID,dot)
            eq(first.texture.blendMode,'BLEND')
            assert(not first.texture.mask and not second.texture.mask)
            for i,value in ipairs({0,1,0,1}) do eq(first.texture.texCoord[i],value) end
            eq(first:GetWidth(),6);eq(first.texture.tint[1],0.3);eq(second.texture.tint[2],0.78)
            assert(first.border:IsShown() and second.border:IsShown())
            resources:SetShowNodesOn('worldMap',false)
            pick(herb);setIcons(true);checkIcon(first,0)
            eq(#objects,count,'switching styles reuses the same textures')
            pick(ore);pick(herb)
            eq(first.node.entry.id,ore);checkIcon(first,384)
            setIcons(false);eq(first.texture.textureID,dot);eq(first.texture.tint[2],0.78)
            assert(row(ore).check:IsShown() and not resources:ShowNodesOn('worldMap'))
            pick(ore);assert(not first:IsShown())
        ''')

    def test_gathering_drawer_requires_a_recorded_point_on_the_exact_viewed_map(self):
        self.open_drawer('leaf')
        self.lua.execute('''
            local herb=gather('herb','Peacebloom',2)
            local ore=gather('mineral','Iron Deposit',2)
            gather('mineral','Iron Deposit',3,2500,5100)
            local zoneOnly=resources:Discover('herb','Silverleaf',now,'Test zone')
            tick()
            assert(not row(herb) and not row(ore) and not row(zoneOnly))
            assert(visibleText('No gathering positions recorded on this map.'))
            clickJournal(leaf)
            local book=AzerothFieldbookGatheringSection
            assert(book.rows[1].id and book.rows[2].id and book.rows[3].id and not book.rows[4].id)
            clickJournal(leaf)
            gather('herb','Peacebloom',2,1200,3400);tick()
            assert(row(herb) and not row(ore) and not row(zoneOnly))
            pick(herb);eq(gathering.mapPins.visibleCount,1)
            resources.entries[herb].locations[2].points={};resources:Changed();tick()
            assert(not row(herb) and not visibleText('Clear All'):IsEnabled())
            eq(gathering.mapPins.visibleCount,0)
            browse(3);assert(row(ore) and not row(herb))
            gather('mineral','Iron Deposit',2,3700,2800);browse(2);assert(row(ore))
            browse(4);assert(not row(ore),'the parent zone has a position but the child map does not')
        ''')

    def test_gathering_toggles_multiple_highlighted_resources_and_only_the_viewed_map(self):
        self.open_drawer('leaf')
        self.lua.execute('''
            local herb=gather('herb','Silverleaf',2,2500,5000,now)
            gather('herb','Silverleaf',2,7500,5000,now-1)
            gather('herb','Silverleaf',3,1500,2700,now-2)
            local ore=gather('mineral','Copper Vein',2,6000,2400,now-3)
            local seen=gather('herb','Peacebloom',2)
            local remote=gather('mineral','Iron Deposit',3,4500,6800)
            tick();assert(row(herb) and row(ore) and not row(seen) and not row(remote))
            eq(row(ore).icon.textureID,ns.GatheringKinds.mineral.icon)
            local pins=gathering.mapPins
            resources:SetShowNodesOn('minimap',true)
            local clear=assert(visibleText('Clear All'));assert(not clear:IsEnabled())
            pick(herb);eq(#pins.worldPins,2);assert(visibleText('1 selected • 2 positions'))
            local dot=pins.worldPins[1]
            eq(dot.node.entry.id,herb);eq(dot.point[4],250);eq(dot.point[5],-334)
            eq(dot.texture.tint[2],1);eq(dot:GetWidth(),6)
            pick(ore);eq(pins.visibleCount,3);assert(visibleText('2 selected • 3 positions'))
            eq(pins.worldPins[3].node.entry.id,ore);eq(pins.worldPins[3].texture.tint[2],0.78)
            for _,id in ipairs({herb,ore}) do
                local r=row(id);r.scripts.OnLeave(r)
                assert(r.selected:IsShown() and r.check:IsShown() and r.check.textureID:find('UI-CheckBox-Check',1,true))
                assert(r.selected.rgba[1]>0.4 and r.text.textColor[1]==1)
            end
            assert(clear:IsEnabled() and not row(seen))
            map:Hide();assert(not dot:IsShown());showMap()
            assert(drawer.open and row(ore).selected:IsShown() and row(herb).check:IsShown() and dot:IsVisible())
            eq(pins.visibleCount,3)
            pick(herb);eq(dot.node.entry.id,ore);eq(pins.visibleCount,1)
            assert(not row(herb).selected:IsShown() and not row(herb).check:IsShown() and row(ore).check:IsShown())
            pick(ore);assert(not dot:IsShown() and not clear:IsEnabled())
            pick(herb);assert(dot:IsVisible());browse(3)
            assert(drawer.open and not row(herb).check:IsShown() and row(remote) and not row(ore) and not dot:IsVisible())
            assert(not clear:IsEnabled())
            pick(herb);eq(dot.node.point.x,1500);eq(pins.visibleCount,1)
            pick(herb);assert(not dot:IsVisible())
            assert(not resources:ShowNodesOn('worldMap') and resources:ShowNodesOn('minimap'))
            resources:SetShowNodesOn('worldMap',true);pins:RefreshWorld();eq(pins.visibleCount,2)
            pick(remote);eq(pins.visibleCount,1);clear.scripts.OnClick(clear)
            eq(pins.visibleCount,2);assert(resources:ShowNodesOn('worldMap'))
            assert(not row(remote).check:IsShown() and not clear:IsEnabled())
        ''')

    def test_gathering_clear_all_includes_hidden_rows_and_keeps_search_and_filters(self):
        self.open_drawer('leaf')
        self.lua.execute('''
            local ore=gather('mineral','Copper Vein',2,2700,4800)
            local herb=gather('herb','Silverleaf',2,6400,8200)
            local second=gather('herb','Peacebloom',2,4200,2200)
            tick();local pins=gathering.mapPins;local clear=visibleText('Clear All')
            search:SetText('copper');local first=row(ore);pick(ore)
            search:SetText('silver');eq(row(herb),first);assert(not first.check:IsShown())
            pick(herb);assert(first.check:IsShown());eq(pins.visibleCount,2)
            search:SetText('');filter.scripts.OnClick(filter,'LeftButton');options.Herbs.click()
            assert(row(herb).selected:IsShown() and not row(ore));pick(second)
            eq(pins.visibleCount,3)
            search:SetText('no matches');assert(not row(herb) and clear:IsEnabled())
            assert(visibleText('3 selected • 3 positions'))
            clear.scripts.OnClick(clear)
            assert(drawer.open and not clear:IsEnabled() and options.Herbs.checked())
            eq(search:GetText(),'no matches');eq(pins.visibleCount,0)
            for _,dot in ipairs(pins.worldPins) do assert(not dot:IsShown()) end
            filter.scripts.OnClick(filter,'RightButton')
            for _,id in ipairs({ore,herb,second}) do
                assert(not row(id).check:IsShown() and not row(id).selected:IsShown())
            end
            pick(herb);pick(ore);resources:DeleteEntry(herb);tick()
            eq(pins.visibleCount,1);assert(row(ore).check:IsShown() and not row(herb))
            resources:DeleteEntry(ore);tick()
            assert(not clear:IsEnabled() and not pins.worldPins[1]:IsShown())
        ''')

    def test_gathering_highlights_follow_resources_when_rows_are_recycled(self):
        self.open_drawer('leaf')
        self.lua.execute('''
            local ids={}
            for i=1,24 do
                ids[i]=gather('herb',string.format('Herb %02d',i),2,1500+i*100,5000)
            end
            tick();local first=row(ids[1]);pick(ids[1])
            panel.scripts.OnMouseWheel(panel,-100)
            assert(not row(ids[1]) and not first.check:IsShown() and not first.selected:IsShown())
            pick(ids[24]);eq(gathering.mapPins.visibleCount,2)
            panel.scripts.OnMouseWheel(panel,100)
            assert(row(ids[1])==first and first.selected:IsShown() and first.check:IsShown())
            local clear=visibleText('Clear All');clear.scripts.OnClick(clear)
            panel.scripts.OnMouseWheel(panel,-100)
            assert(not row(ids[24]).check:IsShown() and not row(ids[24]).selected:IsShown())
        ''')

    def test_right_click_opens_the_specific_contact_and_resource_despite_book_filters(self):
        self.open_drawer('coin')
        self.lua.execute('''
            local a=contact('Albert','merchant',2,2500,5000)
            local z=contact('Zara','trainer',2,4500,7000)
            local ore=gather('mineral','Copper Vein',2,2600,4800)
            local herb=gather('herb','Silverleaf',2,6600,8100)
            local remote=gather('mineral','Iron Deposit',3,4500,6800)
            tick();clickJournal(coin);ledger.main.search:SetText('Albert')
            pick(z.id,'RightButton')
            assert(shell:IsSectionShown('merchants') and ledger.state.selected==z.id and map:IsShown())
            eq(ledger.state.query,'');assert(drawer.open)
            toggleDrawer(leaf);pick(herb);pick(ore);clickJournal(leaf)
            local b=AzerothFieldbookGatheringSection
            assert(shell:IsSectionShown('gathering') and b.rows[1].id==ore and b.rows[2].id==herb and not b.rows[3].id)
            b.search:SetText('Copper');pick(herb,'RightButton')
            assert(b.title:GetText():find('Silverleaf',1,true));eq(b.search:GetText(),'')
            j:SetCloseMapOnJournalOpen(true);pick(ore,'RightButton')
            assert(not map:IsShown() and b.title:GetText():find('Copper Vein',1,true))
            showMap();assert(drawer.open and row(herb).check:IsShown() and row(ore).check:IsShown() and not row(remote))
            eq(gathering.mapPins.visibleCount,2)
            toggleDrawer(coin);pick(a.id,'RightButton')
            assert(not map:IsShown() and shell:IsSectionShown('merchants') and ledger.state.selected==a.id)
        ''')

    def test_map_button_clicks_and_tooltip_follow_the_drawer_and_book_state(self):
        self.lua.execute('''
            icon.scripts.OnEnter(icon)
            eq(GameTooltip.lines[1],'Left-click to open the creature drawer for Test zone.')
            eq(GameTooltip.lines[2],'Right-click to open the Bestiary for Test zone.')
        ''')
        self.open_drawer()
        self.lua.execute('''
            icon.scripts.OnEnter(icon)
            eq(GameTooltip.lines[1],'Left-click to close the drawer and clear the overlay.')
            icon.scripts.OnClick(icon,'RightButton')
            assert(drawer.open and shell:IsSectionShown('bestiary'))
            icon.scripts.OnEnter(icon)
            eq(GameTooltip.lines[2],'Already showing Test zone. Right-click to close Azeroth Fieldbook.')
            toggleDrawer();assert(not drawer.open and shell:IsSectionShown('bestiary'))
            icon.scripts.OnClick(icon,'RightButton')
            assert(not drawer.open and not shell:IsSectionShown('bestiary'))
            coin.scripts.OnEnter(coin)
            eq(GameTooltip.lines[1],'Left-click to open the merchant drawer for Test zone.')
            eq(GameTooltip.line,'Right-click to open the Merchant’s Ledger for Test zone.')
            leaf.scripts.OnEnter(leaf)
            eq(GameTooltip.lines[1],'Left-click to open the gathering drawer for Test zone.')
            eq(GameTooltip.line,"Right-click to open the Gatherer's Compendium for Test zone.")
        ''')

    def test_right_click_opens_the_entry_and_respects_the_close_map_preference(self):
        self.open_drawer()
        self.lua.execute('''
            local other=j:Ensure(43,false,'Timber Wolf');other.locations['Test zone']=true
            record(e,2,2500,2500,'observations');j:Touch();tick()
            local function checkEntry(id)
                assert(shell:IsSectionShown('bestiary'))
                local b=AzerothFieldbookBestiarySection
                assert(b.detail:IsShown())
                for _,r in ipairs(b.rows) do
                    if r.id==id and r.selected:IsShown() then return end
                end
                error('Bestiary did not select creature '..id)
            end
            eq(table.concat(row(43).clicks,','),'LeftButtonUp,RightButtonUp')
            pick(42);search:SetFocus();pick(43,'RightButton');checkEntry(43)
            assert(not search.focus and focusedWindow==shell:GetFrame())
            assert(map:IsShown() and drawer.open and layer:IsVisible() and row(42).selected:IsShown())
            local b=AzerothFieldbookBestiarySection
            b.search:SetText('Timber')
            pick(42,'RightButton');checkEntry(42);eq(b.search:GetText(),'')
            assert(layer:IsVisible() and row(42).selected:IsShown())
            shell:ShowSection('bestiary',{zone='Test zone'})
            pick(43,'RightButton');checkEntry(43)
            j:SetCloseMapOnJournalOpen(true)
            pick(42,'RightButton');checkEntry(42)
            assert(not map:IsShown() and not drawer.open and not layer:IsShown())
            showMap()
            assert(drawer.open and layer:IsVisible() and row(42).selected:IsShown())
            checkEntry(42)
        ''')

    def test_right_click_uses_the_recycled_row_and_ignores_unavailable_entries(self):
        self.open_drawer()
        self.lua.execute('''
            local first=row(42)
            local other=j:Ensure(43,false,'Timber Wolf');other.locations['Test zone']=true
            j:Touch();tick();search:SetText('wolf');eq(first,row(43))
            pick(43,'RightButton')
            local b=AzerothFieldbookBestiarySection
            assert(b.rows[2].id==43 and b.rows[2].selected:IsShown())
            shell:Hide();j:SetCloseMapOnJournalOpen(true)
            ns.InitializationBlocked=true;pick(43,'RightButton');ns.InitializationBlocked=nil
            assert(map:IsShown() and drawer.open and not shell:IsSectionShown('bestiary'))
            j:DeleteEntry(43);pick(43,'RightButton')
            assert(map:IsShown() and drawer.open and not shell:IsSectionShown('bestiary'))
            tick();assert(not row(43))
        ''')

    def test_drawer_matches_locations_geometry_switches_and_toggles_off(self):
        self.open_drawer()
        self.lua.execute('''
            e.killLocations=nil
            for _,p in ipairs({{1000,1200},{1100,1200},{1000,1300},{8000,7500}}) do
                record(e,2,p[1],p[2],'observations')
            end
            local other=j:Ensure(43,false,'Second creature') -- Map evidence alone is sufficient.
            record(other,2,7000,6000,'kills');record(other,2,3500,4000,'observations')
            j:Touch();tick()
            window:Open(42);local bookMap=window:GetFrame().map.canvas
            canvas:SetSize(bookMap:GetWidth(),bookMap:GetHeight())
            local function shape(parent)
                local parts={}
                for _,f in ipairs(objects) do
                    if f.parent==parent and f:IsShown() then
                        if f.vertices then
                            local v={f.point[4],f.point[5],f:GetWidth(),f:GetHeight(),unpack(f.rgba)}
                            for i=1,4 do v[#v+1]=f.vertices[i][1];v[#v+1]=f.vertices[i][2] end
                            parts[#parts+1]=table.concat(v,',')
                        elseif f.location then
                            parts[#parts+1]=table.concat({f.point[4],f.point[5],unpack(f.texture.rgba)},',')
                            eq(f:IsMouseEnabled()==true,parent==bookMap,'native map points pass mouse input through')
                        end
                    end
                end
                table.sort(parts);return table.concat(parts,'/'),#parts
            end
            local reference,n=shape(bookMap);eq(n,11,'one fill, nine outlines and an outlying marker')
            local rev=j.revision
            pick(42)
            assert(row(42).selected:IsShown() and visibleText('4 positions') and layer:IsVisible())
            eq(layer:GetParent(),canvas);eq(layer.anchor,canvas);assert(not layer:IsMouseEnabled())
            eq(shape(layer),reference,'same positions, vertices and colours as Locations')
            local allocations=#objects
            pick(43);assert(visibleText('1 position') and visibleText('Tracking: Observations'))
            local function dot()
                for _,f in ipairs(objects) do if f.parent==layer and f.location and f:IsVisible() then return f end end
            end
            eq(dot().texture.rgba[1],0.05,'honours the active Locations layer when both have positions')
            j:SetLocationTrackingMode('kills');tick();assert(visibleText('Tracking: Kills'))
            j:SetLocationTrackingMode('observations');tick()
            local mode=visibleText('Tracking: Observations');mode.scripts.OnClick(mode)
            eq(dot().texture.rgba[1],0.9);eq(dot().point[4],0.7*canvas:GetWidth())
            mode.scripts.OnClick(mode)
            eq(dot().texture.rgba[1],0.05);eq(dot().point[4],0.35*canvas:GetWidth())
            canvas:SetSize(800,500);layer.scripts.OnSizeChanged(layer)
            eq(dot().point[4],280);eq(dot().point[5],-200)
            pick(43);assert(drawer.open and not layer:IsVisible() and not row(43).selected:IsShown())
            pick(42);toggleDrawer()
            assert(not drawer.open and not layer:IsVisible(),'left-click clears the overlay immediately')
            drawer.scripts.OnUpdate(drawer,0.2);assert(not drawer:IsShown())
            toggleDrawer();assert(drawer.open and not layer:IsVisible() and not row(42).selected:IsShown())
            eq(#objects,allocations,'reuse the drawer and its map textures')
            eq(j.revision,rev);eq(j:GetLocationTrackingMode(),'observations')
        ''')

    def test_reopening_the_map_restores_the_drawer_selection_search_and_tracking_mode(self):
        self.open_drawer()
        self.lua.execute('''
            record(e,2,2500,2500,'observations');record(e,2,5500,5500,'kills')
            j:SetLocationTrackingMode('observations')
            j:Touch();tick();search:SetText('creat');pick(42)
            local mode=visibleText('Tracking: Observations');mode.scripts.OnClick(mode)
            search:SetFocus()
            for i=1,2 do
                map:Hide()
                assert(not drawer:IsShown() and not drawer.open and not layer:IsShown() and not search.focus)
                showMap()
                assert(drawer.open and drawer:IsVisible() and layer:IsVisible() and not search.focus)
                assert(row(42).selected:IsShown() and visibleText('Tracking: Kills'))
                eq(search:GetText(),'creat');eq(panel.point[4],0)
            end
            toggleDrawer();map:Hide();showMap();tick()
            assert(not drawer.open and not drawer:IsShown() and not layer:IsVisible())
            toggleDrawer();assert(drawer.open and not row(42).selected:IsShown() and not layer:IsVisible())
        ''')

    def test_restore_preserves_scroll_and_rechecks_the_viewed_zone_and_journal(self):
        self.open_drawer()
        self.lua.execute('''
            for i=1,25 do
                local item=j:Ensure(100+i,false,string.format('Zone creature %02d',i))
                item.locations['Test zone']=true
            end
            local last=j.entries[125];record(last,2,2500,2500,'observations')
            local other=j:Ensure(44,false,'Other zone creature');record(other,3,6000,6000,'observations')
            j:Touch();tick();panel.scripts.OnMouseWheel(panel,-100);pick(125)
            map:Hide();showMap()
            assert(not row(42) and row(125).selected:IsShown() and layer:IsVisible())
            map:Hide();j:DeleteEntry(125);showMap()
            assert(drawer.open and row(124) and not row(125) and not layer:IsVisible())
            pick(124);map:Hide();browse(1)
            assert(not drawer:IsShown() and not layer:IsVisible())
            browse(3)
            assert(drawer.open and row(44) and not row(124) and not row(44).selected:IsShown())
            assert(not layer:IsVisible() and not visibleText('Tracking: Observations'))
            pick(44);assert(layer:IsVisible());map:Hide();browse(2)
            assert(drawer.open and row(42) and not row(44) and not layer:IsVisible())
            map:Hide();j:SetWorldMapBestiaryButton(false);showMap()
            assert(not drawer:IsShown() and not icon:IsShown())
            j:SetWorldMapBestiaryButton(true);assert(icon:IsShown() and not drawer.open)
        ''')

    def test_drawer_uses_viewed_map_and_cleans_up_on_navigation_and_hide(self):
        self.open_drawer()
        self.lua.execute('''
            pick(42);assert(visibleText('No positions on this map.') and not layer,'player map 37 is not viewed map 2')
            record(e,2,2500,2500,'observations')
            local other=j:Ensure(44,false,'Other zone creature');other.locations['Unknown zone']=true
            record(other,3,6000,6000,'observations')
            j:Touch();tick();assert(layer:IsVisible(),'newly recorded positions appear for the selected creature')
            browse(4);assert(drawer.open and row(42) and not row(44) and not layer:IsVisible())
            pick(42);assert(visibleText('No positions on this map.'),'parent points are never painted on a child map')
            browse(3);assert(row(44) and not row(42) and not layer:IsVisible())
            pick(44);assert(layer:IsVisible())
            browse(1);assert(not drawer:IsShown() and not layer:IsVisible())
            for _,hide in ipairs({function() j:SetWorldMapBestiaryButton(false) end,
                function() shell:SetSectionEnabled('bestiary',false) end}) do
                browse(3);toggleDrawer();pick(44);assert(layer:IsVisible())
                hide();assert(not drawer:IsShown() and not layer:IsVisible())
                j:SetWorldMapBestiaryButton(true);shell:SetSectionEnabled('bestiary',true)
            end
        ''')

    def test_zoom_and_unrelated_updates_reuse_geometry_and_deletion_clears_it(self):
        self.open_drawer()
        self.lua.execute('''
            local builds,build=0,ns.LocationGeometry.Build
            function ns.LocationGeometry.Build(...) builds=builds+1;return build(...) end
            function map:GetPinFrameLevelsManager()
                return {GetValidFrameLevel=function(_,name) eq(name,'PIN_FRAME_LEVEL_QUEST_BLOB');return 2008 end}
            end
            record(e,2,2500,3000,'observations');j:Touch();tick();pick(42)
            eq(builds,1);eq(layer:GetFrameLevel(),2008)
            canvas:SetScale(2);j:Ensure(77,false,'Elsewhere');tick();tick()
            eq(builds,1);eq(layer:GetEffectiveScale(),canvas:GetEffectiveScale())
            record(e,2,2600,3200,'observations');j:Touch();tick()
            eq(builds,2);assert(visibleText('2 positions'))
            canvas:Hide();canvas=CreateFrame('Frame',nil,view);canvas:SetSize(700,400)
            function map:GetCanvas() return canvas end
            tick();eq(layer:GetParent(),canvas);eq(layer.anchor,canvas);eq(builds,3)
            j:DeleteEntry(42);tick()
            assert(not row(42) and not layer:IsVisible() and visibleText('No creatures recorded in Test zone.'))
        ''')

    def test_drawer_filters_combine_reset_and_leave_journal_filters_alone(self):
        self.open_drawer()
        self.lua.execute('''
            e.category='Beast';e.rank='Elite';record(e,2,2200,2500,'observations')
            local rare=j:Ensure(43,false,'Rare beast');rare.category='Beast';rare.rank='Rare'
            rare.locations['Test zone']=true;rare.confirmed=true
            local demon=j:Ensure(44,false,'Elite demon');demon.category='Demon';demon.rank='Elite'
            demon.locations['Test zone']=true
            local remote=j:Ensure(45,false,'Distant beast');remote.category='Beast';remote.rank='Elite'
            remote.locations['Unknown zone']=true
            j:Touch();tick()
            shell:ShowSection('bestiary',{zone='Unknown zone'})
            local book=AzerothFieldbookBestiarySection
            book.search:SetText('Distant')
            filter.scripts.OnClick(filter,'LeftButton')
            assert(not options.Locations and options.Pending and options.Ranks and options['Creature type'])
            for _,name in ipairs(ns.BestiaryFilterTypes) do assert(options['Creature type'][name]) end
            for _,name in ipairs(ns.BestiaryFilterRanks) do assert(options.Ranks[name]) end
            options['Creature type'].Beast.click()
            assert(row(42) and row(43) and not row(44) and not row(45))
            map:Hide();showMap()
            assert(drawer.open and options['Creature type'].Beast.checked() and not row(44))
            search:SetText('rare');assert(row(43) and not row(42))
            search.clearButton.scripts.OnClick()
            assert(row(42) and row(43) and not row(44),'clearing the name keeps the type filter')
            pick(42);assert(layer:IsVisible())
            options.Ranks.Rare.click()
            assert(row(43) and not row(42) and not layer:IsVisible())
            options.Ranks.Elite.click();assert(row(42) and row(43))
            options.Pending.click();assert(row(42) and not row(43))
            options['Creature type'].Demon.click();assert(row(44) and not row(42))
            options.Ranks.Elite.click();assert(visibleText('No creatures match these filters.'))
            search:SetText('demon')
            filter.scripts.OnClick(filter,'RightButton');assert(row(42) and row(43) and row(44) and not row(45))
            eq(search:GetText(),'')
            assert(options['Creature type']['All creatures'].checked() and not options.Pending.checked())
            eq(book.search:GetText(),'Distant');eq(book.rows[1].id,45)
        ''')

    def test_drawer_search_uses_only_names_in_the_viewed_zone_and_clears_hidden_selection(self):
        self.open_drawer()
        self.lua.execute('''
            e.category='Beast';record(e,2,2500,2500,'observations')
            local nearby=j:Ensure(43,false,'Beastmaster K.');nearby.locations['Test zone']=true
            local distant=j:Ensure(44,false,'Distant Beastmaster');distant.locations['Unknown zone']=true
            j:Touch();tick()
            eq(search.point[3],filter.point[3])
            assert(search.point[2]+search:GetWidth()<panel:GetWidth()+filter.point[2]-filter:GetWidth())
            local scans,original=0,j.List
            function j:List(...) scans=scans+1;return original(self,...) end
            pick(42);search:SetText('  CReaT  ')
            assert(row(42) and not row(43) and layer:IsVisible() and not search.placeholder:IsShown())
            search:SetText('BeAsT')
            assert(row(43) and not row(42) and not row(44) and not layer:IsVisible())
            search:SetText('.');assert(row(43) and not row(42),'plain substring, not a Lua pattern')
            search:SetText('[');assert(visibleText('No creatures match this search.'))
            search:SetText('master');eq(scans,0,'typing filters the cached zone')
            browse(3);assert(row(44) and not row(43) and not row(42))
            eq(search:GetText(),'master');eq(scans,1)
            search.clearButton.scripts.OnClick();assert(search.placeholder:IsShown() and search.focus)
            pick(44);assert(not search.focus)
            search:SetFocus();toggleDrawer();assert(not search.focus)
        ''')

    def test_drawer_parchment_follows_brightness_and_dark_mode_while_open(self):
        self.lua.execute("j:SetDarkMode(true);j:SetBackgroundBrightness(1.25)")
        self.open_drawer()
        self.lua.execute('''
            local paper
            for _,f in ipairs(objects) do
                if f.parent==panel and type(f.textureID)=='string' and f.textureID:find('ParchmentBook.png',1,true) then paper=f end
            end
            assert(paper and paper.desaturated)
            eq(paper.tint[1],0.504*(1.25*0.34));eq(paper.tint[1],paper.tint[3])
            j:SetDarkMode(false);tick()
            assert(not paper.desaturated);eq(paper.tint[1],0.504*1.25);eq(paper.tint[3],0.48888*1.25)
            j:SetBackgroundBrightness(0.5);tick();eq(paper.tint[1],0.504*0.5)
            assert(row(42).text.textColor[1]>0.8,'light text remains visible on dim parchment')
            j:SetDarkMode(true);tick();assert(paper.desaturated);eq(paper.tint[3],0.504*(0.5*0.34))
        ''')

    def test_drawer_colours_each_level_and_refreshes_when_the_player_levels(self):
        self.lua.execute('''
            playerLevel=20;calls=0
            function UnitEffectiveLevel(unit) eq(unit,'player');return playerLevel end
            function GetCreatureDifficultyColor(level)
                calls=calls+1
                if level>playerLevel then return {r=1,g=0,b=0} end
                if level<playerLevel then return {r=0,g=1,b=0} end
                return {r=1,g=1,b=0}
            end
            e.levelMin=20;e.levelMax=57
            e.levelsByZone={['Test zone']={[20]=true,[25]=true}}
        ''')
        self.open_drawer()
        self.lua.execute('''
            local r=row(42)
            eq(r.levels:GetText(),'|cffffff0020|r-|cffff000025|r')
            eq(calls,2);tick();eq(calls,2)
            pick(42);local revision=j.revision
            playerLevel=25;tick()
            eq(r.levels:GetText(),'|cff00ff0020|r-|cffffff0025|r')
            eq(calls,4);eq(j.revision,revision);assert(r.selected:IsShown())
            e.levelsByZone['Test zone'][25]=nil;j:Touch();tick()
            eq(r.levels:GetText(),'|cff00ff0020|r');eq(calls,5)
            GetCreatureDifficultyColor=nil;e.levelsByZone['Test zone'][22]=true;j:Touch();tick()
            eq(r.levels:GetText(),'20-22')
        ''')

    def test_drawer_uses_only_zone_levels_and_distinguishes_skulls_from_unknown_levels(self):
        self.lua.execute((locations.ROOT / 'SharingReport.lua').read_text(encoding='utf-8'),
                         'AzerothFieldbook', self.lua.globals().ns)
        self.lua.execute('''
            ns.InstallSharingRecords(j)
            e.levelMin=17;e.levelMax=57;j:SetEntryConfirmed(42,true)
            e.levelsByZone={['Test zone']={[17]=true},['Other zone']={[57]=true}}
            e.levelMin=12;e.levelMax=13
        ''')
        self.open_drawer()
        self.lua.execute('''
            local r=row(42);eq(r.levels:GetText(),'17')
            e.levelsByZone['Test zone']=nil;j:Touch();tick();eq(r.levels:GetText(),'?')
            e.levelsByZone['Test zone']={[17]=true};j:Touch();tick()
            local other=j:Ensure(43,true,'Unknown creature');other.locations['Test zone']=true
            j:Touch();tick();search:SetText('Unknown');eq(row(43),r);eq(r.levels:GetText(),'?')
            other.sharedReports={{levelMin=18,levelMax=21,locations={'Test zone'}}}
            j:Touch();tick();eq(r.levels:GetText(),'?')
            other.sharedReports=nil
            j:Ensure(43,false,'Unknown creature');tick()
            assert(r.levels:GetText():find('UI-TargetingFrame-Skull',1,true))
            eq(r.text:GetWidth(),r:GetWidth()-7-5-18-6)
            search:SetText('');eq(row(42),r);eq(r.levels:GetText(),'17')
        ''')

    def test_critter_badge_uses_the_book_category_and_resets_on_reused_rows(self):
        self.lua.execute((locations.ROOT / 'SharingReport.lua').read_text(encoding='utf-8'),
                         'AzerothFieldbook', self.lua.globals().ns)
        self.lua.execute('''
            ns.InstallSharingRecords(j)
            e.category='Critter';e.levelMin=1;e.levelMax=1;j:SetEntryConfirmed(42,true)
            e.levelsByZone={['Test zone']={[1]=true}}
            e.category='Beast'
        ''')
        self.open_drawer()
        self.lua.execute('''
            local r=row(42);local badge=r.critterIcon
            assert(badge:IsShown() and badge.textureID:find('PetBattles\\\\PetIcon-Critter',1,true))
            eq(badge:GetWidth(),16);eq(badge:GetHeight(),16)
            for i,v in ipairs({102/128,63/128,129/256,168/256}) do eq(badge.texCoord[i],v) end
            local inset=5+r.levels:GetStringWidth()+6
            eq(badge.point[4],-inset);eq(r.text:GetWidth(),r:GetWidth()-7-inset-19)
            e.rank='Rare';j:Touch();tick()
            assert(r.rankIcon:IsShown() and badge:IsShown())
            eq(badge.point[4],r.rankIcon.point[4]-19)
            local wolf=j:Ensure(43,false,'Wolf');wolf.category='Beast';wolf.locations['Test zone']=true
            j:Touch();tick();search:SetText('wolf');eq(row(43),r);assert(not badge:IsShown())
            search:SetText('');eq(row(42),r);assert(badge:IsShown())
            local m=contact('Vendor','merchant',2,2500,5000)
            toggleDrawer(coin);eq(row(m.id),r);assert(not badge:IsShown() and r.icon:IsShown())
        ''')

    def test_drawer_instructions_are_grey_and_position_results_stay_bright(self):
        self.open_drawer()
        self.lua.execute('''
            local click='Left-click for locations.\\nRight-click to open the entry.'
            local function checkHint(text,id)
                local status=assert(visibleText(text))
                for i=1,3 do eq(status.textColor[i],0.6) end
                pick(id);assert(status:GetText()~=text and status.textColor[1]>0.8)
                pick(id);eq(status:GetText(),text);eq(status.textColor[1],0.6)
            end
            checkHint(click,42)
            local m=contact('Vendor','merchant',2,2500,5000)
            toggleDrawer(coin);checkHint(click,m.id)
            local herb=gather('herb','Silverleaf',2,2400,6000)
            toggleDrawer(leaf);checkHint('Select one or more resources.',herb)
        ''')

    def test_drawer_faction_and_rank_icons_share_space_and_reset_on_row_reuse(self):
        self.open_drawer()
        self.lua.execute('''
            local horde=j:Ensure(3732,false,'Forsaken Seeker')
            horde.locations['Test zone']=true;horde.rank='Rare';horde.levelMin=52;horde.levelMax=53
            horde.levelsByZone={['Test zone']={[52]=true,[53]=true}}
            local ally=j:Ensure(43,false,'Alliance scout')
            ally.locations['Test zone']=true;ally.rank='Rare Elite';j:MarkFactionAffiliation(43,'Alliance',73)
            local elite=j:Ensure(44,false,'Elite wolf');elite.locations['Test zone']=true;elite.rank='Elite'
            j:Touch();tick()
            local first=row(43);local rare=row(3732)
            assert(rare.factionIcon:IsShown() and rare.factionIcon.textureID:find('PVP-Currency-Horde',1,true))
            eq(rare.levels:GetText(),'52-53')
            local inset=5+rare.levels:GetStringWidth()+6
            eq(rare.factionIcon.point[4],-inset);eq(rare.rankIcon.point[4],-inset-19)
            eq(rare.rankIcon.atlas,'nameplates-icon-elite-silver')
            eq(rare.text:GetWidth(),rare:GetWidth()-7-inset-38)
            assert(first.factionIcon.textureID:find('PVP-Currency-Alliance',1,true))
            eq(first.rankIcon.atlas,'nameplates-icon-elite-silver')
            eq(row(44).rankIcon.atlas,'nameplates-icon-elite-gold');assert(not row(44).factionIcon:IsShown())
            search:SetText('Creature');eq(row(42),first)
            assert(not first.factionIcon:IsShown() and not first.rankIcon:IsShown())
            eq(first.text:GetWidth(),first:GetWidth()-7-5-18-6)
            search:SetText('wolf');eq(row(44),first);eq(first.rankIcon.atlas,'nameplates-icon-elite-gold')
        ''')

    def test_drawer_spans_header_divider_to_bottom_border_as_map_resizes(self):
        self.open_drawer('coin')
        self.lua.execute('''
            local function checkEdges()
                local top=drawer.point[5]
                local artwork=view:GetHeight()*view:GetEffectiveScale()/map:GetEffectiveScale()
                -- The backdrop has four units of transparent padding on each edge.
                eq(top-4,2,'visible top matches the header divider')
                eq(top-drawer:GetHeight()+4,-artwork-2,'visible bottom matches the map border')
                eq(panel:GetHeight(),drawer:GetHeight())
                eq(drawer.clampInsets[4],4,'allow the transparent edge past the bottom of the screen')
            end
            for i=1,24 do contact(string.format('Merchant %02d',i),'merchant',2,1200,3600) end
            view:SetHeight(465);tick();checkEdges()
            local function visibleRows()
                local count=0
                for _,r in ipairs({panel:GetChildren()}) do
                    if r.id and r:IsVisible() then count=count+1 end
                end
                return count
            end
            eq(visibleRows(),14,'the list uses the full height of the windowed map')
            left,right=0,1920;view:SetHeight(700);tick();checkEdges()
            eq(visibleRows(),24,'a maximized map has room for more rows')
            view:SetScale(0.75);tick();checkEdges()
            eq(visibleRows(),17)
            left,right=500,900;view:SetScale(1);view:SetHeight(300);tick();checkEdges()
            eq(visibleRows(),7,'shrinking the map hides surplus rows')
            toggleDrawer(leaf);checkEdges()
            toggleDrawer(icon);checkEdges()
        ''')

    def test_drawer_docks_left_animates_scrolls_and_reuses_visible_rows(self):
        self.open_drawer()
        self.lua.execute('''
            eq(drawer.point[1],'TOPRIGHT');eq(drawer.point[2],view);eq(drawer.point[3],'TOPLEFT')
            eq(drawer.point[4],0);eq(drawer.point[5],6)
            eq(drawer.strata,'LOW');assert(drawer:GetFrameLevel()>map.BlackoutFrame:GetFrameLevel())
            eq(panel.point[4],drawer:GetWidth())
            drawer.scripts.OnUpdate(drawer,0.09);assert(panel.point[4]>0 and panel.point[4]<drawer:GetWidth())
            drawer.scripts.OnUpdate(drawer,0.09);eq(panel.point[4],0)
            for i=1,35 do local item=j:Ensure(100+i,false,string.format('Zone creature %02d',i));item.locations['Test zone']=true end
            j:Touch();tick();local size=#objects;assert(row(42) and not row(135))
            panel.scripts.OnMouseWheel(panel,-100);assert(row(135) and not row(42))
            panel.scripts.OnMouseWheel(panel,100);assert(row(42) and not row(135))
            eq(#objects,size,'scrolling recycles rows')
            left,right=220,620;tick();eq(drawer.point[3],'TOPLEFT');eq(drawer:GetWidth(),220)
            function map:GetPinFrameLevelsManager()
                return {GetValidFrameLevel=function(_,name) eq(name,'PIN_FRAME_LEVEL_TOPMOST');return 3200 end}
            end
            left,right=100,500;tick();eq(drawer.point[2],view);eq(drawer.point[3],'TOPLEFT')
            eq(drawer.point[1],'TOPLEFT');eq(drawer.point[5],6)
            eq(drawer.strata,'MEDIUM');eq(drawer:GetFrameLevel(),3201)
            assert(drawer.point[4]>=icon:GetWidth()+icon.point[4],'keep the shortcuts accessible')
            left,right=0,1920;tick();eq(drawer.point[2],view);eq(drawer.point[3],'TOPLEFT')
            assert(drawer:GetWidth()<view:GetWidth() and icon:IsVisible())
            eq(search.placeholder:GetWidth(),search:GetWidth()-22)
            j:SetCloseMapOnJournalOpen(true);toggleDrawer();drawer.scripts.OnUpdate(drawer,0.2);toggleDrawer()
            eq(panel.point[4],-drawer:GetWidth())
            assert(map:IsShown() and drawer.open and not shell:IsSectionShown('bestiary'))
            left,right=500,900;tick();eq(drawer.strata,'LOW')
            eq(drawer.point[2],view);eq(drawer.point[5],6)
            eq(drawer:GetFrameLevel(),map.BlackoutFrame:GetFrameLevel()+1)
        ''')

    def test_bestiary_welcome_heading_uses_the_empty_portrait_and_counter_space(self):
        self.lua.execute('''
            browse(3);clickJournal(icon)
            local b=AzerothFieldbookBestiarySection
            local function checkLayout(x,limit)
                eq(b.title.points[1][1],'TOPLEFT')
                eq(b.title.points[1][2],x+1/b:GetEffectiveScale())
                eq(b.summaryArea.point[2],x)
                eq(b.title.point[1],'TOPRIGHT');eq(b.title.point[2],limit)
                eq(b.title.point[3],'LEFT');eq(b.title.point[4],-8)
            end
            eq(b.title:GetText(),'A field guide of your own');checkLayout(342,b.creatureNotesButton)
            browse(2);clickJournal(icon);assert(b.detail:IsShown());checkLayout(406,b.killStar)
            browse(3);clickJournal(icon);checkLayout(342,b.creatureNotesButton)
        ''')

    def test_browsed_zone_replaces_filters_and_unrecorded_zone_stays_empty(self):
        self.lua.execute('''
            local other=j:Ensure(43,false,'Other creature');other.locations.Elsewhere=true
            shell:ShowSection('bestiary',{creatureID=43})
            local b=AzerothFieldbookBestiarySection
            b.search:SetText('Other');b.review.scripts.OnClick()
            browse(4);icon.scripts.OnEnter(icon)
            assert(GameTooltip.line:find('Test zone',1,true))
            clickJournal(icon)
            assert(map:IsShown() and shell.active=='bestiary')
            eq(b.search:GetText(),'');eq(b.rows[1].id,42);eq(b.rows[2].id,nil)
            assert(not b.review.afbSelected and b.detail:IsShown())
            browse(3);clickJournal(icon)
            eq(b.rows[1].id,nil);assert(not b.detail:IsShown())
            assert(b.empty:GetText():find('Unknown zone',1,true))
            shell:ShowSection('bestiary');eq(b.rows[1].id,nil)
            b.locationFrame:Refresh()
            local found=false
            for _,row in ipairs(b.locationFrame.rows) do
                if row.value=='Unknown zone' then found=row:GetChecked() end
            end
            assert(found and not e.locations['Unknown zone'])
            b.listFilterButton.scripts.OnClick(b.listFilterButton,'RightButton')
            assert(b.rows[1].id and b.rows[2].id)
            browse(1);assert(not icon:IsShown());browse(999);assert(not icon:IsShown())
        ''')

    def test_same_zone_toggles_and_different_journal_or_zone_opens(self):
        self.lua.execute('''
            local frame
            for _,button in ipairs({icon,coin,leaf}) do
                browse(2);clickJournal(button)
                frame=shell:GetFrame();assert(frame:IsShown())
                browse(3);clickJournal(button);assert(frame:IsShown())
                button.scripts.OnEnter(button);assert(GameTooltip.line:find('Already showing Unknown zone',1,true))
                clickJournal(button);assert(not frame:IsShown() and map:IsShown())
                clickJournal(button);assert(frame:IsShown())
                shell:Hide()
            end
            browse(2);clickJournal(icon);clickJournal(coin)
            assert(frame:IsShown() and shell.active=='merchants' and ledger.state.zone=='Test zone')
            clickJournal(icon);assert(frame:IsShown() and shell.active=='bestiary')
            local b=AzerothFieldbookBestiarySection
            b.listFilterButton.ResetFilters()
            clickJournal(icon);assert(frame:IsShown() and b.locationsButton:GetText()=='Locations (1)')
            browse(4);clickJournal(icon);assert(not frame:IsShown(),'Child map uses the same zone filter')
            j:SetCloseMapOnJournalOpen(true);clickJournal(coin)
            assert(frame:IsShown() and not map:IsShown())
            browse(2);clickJournal(coin);assert(not frame:IsShown() and map:IsShown())
        ''')

    def test_reflows_around_scaled_and_late_controls_and_yields_a_full_edge(self):
        self.lua.execute('''
            local first=CreateFrame('Button',nil,map)
            function first:GetRect() return 100,368,32,32 end
            local second=CreateFrame('Button',nil,view);second:SetScale(2)
            function second:GetRect() return 50,168,16,16 end
            local function tick()
                for _,f in ipairs(objects) do
                    if f.parent==view and f:IsVisible() and f.scripts.OnUpdate then f.scripts.OnUpdate(f,0.5) end
                end
            end
            tick();eq(icon.point[5],-68);eq(coin.point[5],-102);eq(leaf.point[5],-136)
            second:Hide();tick();eq(icon.point[5],-36)
            function first:GetRect() return 100,100,32,300 end
            tick();assert(not icon:IsShown() and not coin:IsShown() and not leaf:IsShown())
            function first:GetRect() return 100,100,32,260 end
            tick();assert(icon:IsShown() and not coin:IsShown() and not leaf:IsShown())
            function first:GetRect() return 100,100,32,225 end
            tick();assert(icon:IsShown() and coin:IsShown() and not leaf:IsShown())
            first:Hide();tick();assert(icon:IsShown() and coin:IsShown() and leaf:IsShown())
            eq(icon.point[5],-4);eq(coin.point[5],-38);eq(leaf.point[5],-72)
            assert(not first.point and not second.point)
        ''')

    def test_follower_moves_up_when_shortcuts_hide_and_back_down_when_they_return(self):
        self.lua.execute('''
            local above=CreateFrame('Button',nil,view)
            function above:GetRect() return 104,268,30,132 end
            browse(2)
            -- OneForAll keeps this anchor while browsing other maps.
            local follower=CreateFrame('Button',nil,view)
            follower:SetPoint('TOP',leaf,'BOTTOM',2,-3)
            function follower:GetRect()
                local _,anchor,_,_,dy=self:GetPoint()
                return 108,400+anchor.point[5]-anchor:GetHeight()+dy-27,27,27
            end
            local function check(top)
                local _,bottom,_,height=follower:GetRect()
                eq(bottom+height,top)
                eq(select(2,follower:GetPoint()),leaf)
            end
            check(163)
            browse(1)
            assert(not icon:IsShown() and not coin:IsShown() and not leaf:IsShown())
            check(265)
            browse(2);check(163)
            j:SetWorldMapGatheringButton(false);check(197)
            shell:SetSectionEnabled('merchants',false);check(231)
            j:SetWorldMapBestiaryButton(false);check(265)
            above:Hide();browse(1);check(397)
            j:SetWorldMapGatheringButton(true);browse(2);check(363)
        ''')

    def test_shortcuts_stay_put_when_another_button_follows_the_lowest(self):
        self.lua.execute('''
            local follower=CreateFrame('Button',nil,view)
            follower:SetSize(27,27)
            function follower:GetRect()
                local _,anchor=self:GetPoint()
                return 108,400-anchor.lastTop-30-3-27,27,27
            end
            for _,settings in ipairs({{true,true,true},{true,false,true},{false,true,true},{false,false,true},
                    {true,true,false},{true,false,false},{false,true,false}}) do
                follower:Hide()
                j:SetWorldMapBestiaryButton(settings[1])
                j:SetWorldMapMerchantButton(settings[2])
                j:SetWorldMapGatheringButton(settings[3])
                local lowest=settings[3] and leaf or settings[2] and coin or icon
                local count=0
                for _,enabled in ipairs(settings) do if enabled then count=count+1 end end
                follower:SetPoint('TOP',lowest,'BOTTOM',2,-3)
                follower:Show()
                for i=1,4 do
                    for _,f in ipairs(objects) do
                        if f.parent==view and f:IsVisible() and f.scripts.OnUpdate then
                            f.scripts.OnUpdate(f,0.5)
                        end
                    end
                    if settings[1] then eq(icon.lastTop,4) end
                    eq(lowest.lastTop,4+(count-1)*34)
                end
            end
        ''')

    def test_general_appearance_option_and_section_visibility(self):
        self.lua.execute('''
            shell:ShowSection('bestiary');shell:TogglePage('options')
            local o=shell.sections.bestiary.pages.options
            local toggle=o.showWorldMapBestiaryButton
            o.scripts.OnShow(o)
            assert(o.activeTab=='General' and toggle:IsShown() and toggle:GetChecked())
            eq(toggle.point[5],o.showMinimapButton.point[5])
            toggle:SetChecked(false);toggle.scripts.OnClick(toggle)
            assert(db.showWorldMapBestiaryButton==false and not icon:IsShown())
            browse(2);assert(not icon:IsShown())
            o.tabs.Journals.scripts.OnClick();assert(not toggle:IsShown())
            o.tabs.General.scripts.OnClick();toggle:SetChecked(true);toggle.scripts.OnClick(toggle)
            assert(icon:IsShown())
            shell:SetSectionEnabled('bestiary',false);assert(not icon:IsShown())
            shell:SetSectionEnabled('bestiary',true);assert(icon:IsShown())
        ''')

    def test_merchant_zone_and_independent_switches(self):
        self.lua.execute('''
            browse(4);coin.scripts.OnEnter(coin)
            assert(GameTooltip.line:find('Merchant’s Ledger for Test zone',1,true))
            clickJournal(coin)
            assert(shell.active=='merchants' and ledger.state.zone=='Test zone' and map:IsShown())
            browse(1);assert(not coin:IsShown());browse(3);assert(coin:IsShown())
            shell:ShowSection('bestiary');shell:TogglePage('options')
            local o=shell.sections.bestiary.pages.options
            o.scripts.OnShow(o)
            local toggle=o.showWorldMapMerchantButton
            assert(o.activeTab=='General' and toggle:IsShown() and toggle:GetChecked())
            toggle:SetChecked(false);toggle.scripts.OnClick(toggle)
            assert(db.showWorldMapMerchantButton==false and not coin:IsShown() and icon:IsShown())
            toggle:SetChecked(true);toggle.scripts.OnClick(toggle)
            shell:SetSectionEnabled('merchants',false);assert(not coin:IsShown() and icon:IsShown())
            shell:SetSectionEnabled('merchants',true);assert(coin:IsShown())
            j:SetWorldMapBestiaryButton(false);assert(not icon:IsShown());eq(coin.point[5],-4)
        ''')


    def test_close_map_preference_applies_to_all_successful_shortcuts(self):
        self.lua.execute('''
            shell:ShowSection('bestiary');shell:TogglePage('options')
            local o=shell.sections.bestiary.pages.options
            local toggle=o.closeMapOnJournalOpen
            o.scripts.OnShow(o)
            assert(o.activeTab=='General' and toggle:IsShown() and not toggle:GetChecked())
            toggle:SetChecked(true);toggle.scripts.OnClick(toggle)
            assert(db.closeMapOnJournalOpen==true and map:IsShown())
            o.scripts.OnShow(o);assert(toggle:GetChecked())
            for _,button in ipairs({icon,coin,leaf}) do
                browse(3);clickJournal(button);assert(not map:IsShown())
            end
            browse(1);clickJournal(icon);assert(map:IsShown())
            toggle:SetChecked(false);toggle.scripts.OnClick(toggle)
            for _,button in ipairs({icon,coin,leaf}) do
                browse(2);clickJournal(button);assert(map:IsShown() and map:GetMapID()==2)
            end
        ''')


if __name__ == '__main__':
    unittest.main()
