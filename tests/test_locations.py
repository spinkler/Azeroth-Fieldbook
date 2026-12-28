"""Credited kill locations, bounded location data, geometry and native-widget calls."""
import unittest
from kill_test_harness import new_client, ROOT
from ui_test_harness import new_ui_client

MAP_API = '''
    mapID=37;mapName='Test zone';px=0.2;py=0.3;nx=0.4;ny=0.5
    stamp=1790300000
    function time() return stamp end
    function CreateVector2D(x,y) return {x=x,y=y} end
    function UnitPosition(unit) return nx,ny,0,0 end
    C_Map={
        GetBestMapForUnit=function(unit) assert(unit=='player');return mapID end,
        GetMapInfo=function(id) return {name=mapName,mapID=id} end,
        GetMapWorldSize=function() return 4000,3000 end,
        GetPlayerMapPosition=function(id,unit) assert(unit=='player');return {x=px,y=py} end,
        GetMapPosFromWorldPos=function(world,v,id)
            assert(not issecretvalue(v.x) and not issecretvalue(v.y));return id,v
        end,
    }
    function count(t) local n=0;for _ in pairs(t or {}) do n=n+1 end;return n end
    function publicTree(t)
        assert(not issecretvalue(t))
        if type(t)=='table' then for k,v in pairs(t) do publicTree(k);publicTree(v) end end
    end
'''


def kills_client(tracking=False):
    lua = new_client(tracking=tracking)
    lua.execute((ROOT/'CreatureLocations.lua').read_text(encoding='utf-8'), 'AzerothFieldbook', lua.globals().ns)
    lua.execute(MAP_API)
    lua.execute('''
        function entry() return (AzerothFieldbookAccountDB or AzerothFieldbookDB).bestiary.entries[42] end
        function pointsIn(id) local maps=entry().killLocations;return maps and maps[id or 37] and maps[id or 37].points end
    ''')
    return lua


def geometry_client():
    lua = new_ui_client(['CreatureLocations.lua', 'LocationGeometry.lua'])
    lua.execute('''
        function shape(coords,w,h)
            local map={width=w or 10000,height=h or 10000,points={}}
            for i,p in ipairs(coords) do map.points[i]={x=p[1],y=p[2],approximate=false} end
            return ns.LocationGeometry.Build(map)
        end
        function area(p,t)
            local total=0
            for _,v in ipairs(t) do
                local a,b,c=p[v[1]],p[v[2]],p[v[3]]
                total=total+math.abs((b.x-a.x)*(c.y-a.y)-(b.y-a.y)*(c.x-a.x))/2
                for i=1,3 do
                    local l,r=p[v[i]],p[v[i%3+1]]
                    assert((l.x-r.x)^2+(l.y-r.y)^2<=180^2+0.001,'every edge is bounded')
                end
            end
            return total
        end
    ''')
    return lua


class LocationStorageTests(unittest.TestCase):
    def test_credited_kills_only_add_violet_points_even_while_viewing_observations(self):
        lua=kills_client()
        lua.execute("""
            function GetSubZoneText() return 'Small settlement' end
            beginKill('1');assert(not next(entry().locations))
            local guid=finishKill('Pet-0-1-2-3-9-1')
            assert(kills()==1 and points()==1)
            local p=pointsIn()[1+4000*10001+5000]
            assert(not p.approximate and p.seenAt==stamp and entry().killLocations[37].width==4000)
            nx=0.6;stamp=stamp+1
            fire('UNIT_DIED',guid);tick();tick()
            beginKill('2');units.target.denied=true;finishKill()
            assert(kills()==1 and count(pointsIn())==1 and p.seenAt==stamp-1)
            beginKill('3');nx=0.41;finishKill()
            assert(kills()==2 and count(pointsIn())==2 and pointsIn()[1+4100*10001+5000])
            assert(not next(entry().locations) and not next(entry().subzones or {}))
            assert(not entry().observationLocations and not entry().levelsByZone)
            publicTree(AzerothFieldbookDB)
        """)

    def test_map_changes_do_not_relocate_a_kill_or_prevent_the_next_sample(self):
        lua=kills_client()
        lua.execute("""
            beginKill('border');mapID=38;mapName='Other zone';finishKill()
            assert(kills()==1 and not entry().killLocations)
            beginKill('denied');units.target.denied=true;finishKill()
            assert(not entry().killLocations)
            beginKill('credited');finishKill()
            assert(kills()==2 and count(pointsIn(38))==1 and not next(entry().locations))
            beginKill('moving')
            UnitPosition=function() mapID=39;return .6,.7,0,0 end
            finishKill()
            assert(kills()==3 and count(pointsIn(38))==1 and not pointsIn(39))
        """)

    def test_account_kill_markers_follow_credit_through_auto_lock_and_reload(self):
        lua=kills_client(tracking=True)
        lua.execute("""
            local guid
            for i=1,25 do
                beginKill('account'..i);nx=i/100
                guid=finishKill()
            end
            local e=entry()
            assert(e.kills==25 and e.confirmed and e.autoLocked and count(pointsIn())==25)
            assert(AzerothFieldbookAccountDB.bestiary.points.earned==2)
            assert(not AzerothFieldbookDB.bestiary.entries[42])
            fire('ADDON_LOADED','AzerothFieldbook')
            nx=0.9;fire('UNIT_DIED',guid);tick()
            assert(entry().kills==25 and count(pointsIn())==25 and not pointsIn()[1+9000*10001+5000])
        """)

    def test_approximate_position_survives_target_loss_and_delayed_credit(self):
        lua=kills_client()
        lua.execute("""
            nx=secret;local guid=beginKill('player')
            fire('PARTY_KILL','Player-1-1',guid)
            assert(kills()==0 and not pointsIn())
            units.target=nil;px=0.9;stamp=stamp+1
            fire('UNIT_DIED',guid)
            local p=pointsIn()[1+2000*10001+3000]
            assert(p.approximate and p.seenAt==stamp-1)

            -- Pet finish with no PARTY_KILL or target. Eligibility arrives on hover.
            guid=beginKill('pet');units.target=nil;px=0.35
            fire('UNIT_DIED',guid);assert(kills()==1 and count(pointsIn())==1)
            px=0.8;units.mouseover=spawn('pet',true)
            fire('UPDATE_MOUSEOVER_UNIT');tick()
            assert(kills()==2 and count(pointsIn())==2 and pointsIn()[1+3500*10001+3000].approximate)
            publicTree(AzerothFieldbookDB)
        """)

    def test_matching_corpse_can_improve_a_pending_approximation(self):
        lua=kills_client()
        lua.execute("""
            local guid=beginKill('pet')
            units.target=spawn('other',false)
            fire('UNIT_DIED',guid)
            assert(not pointsIn())
            nx=0.6;units.mouseover=spawn('pet',true)
            fire('UPDATE_MOUSEOVER_UNIT');tick()
            assert(kills()==1 and count(pointsIn())==1 and not pointsIn()[1+6000*10001+5000].approximate)
        """)

    def test_watched_death_alone_uses_player_fallback_when_unit_position_fails(self):
        lua=kills_client()
        lua.execute("""
            UnitPosition=function() error('blocked') end
            beginKill('health');units.target.dead=true;fire('UNIT_HEALTH','target')
            assert(kills()==1 and pointsIn()[1+2000*10001+3000].approximate)
        """)

    def test_secret_or_missing_coordinates_do_not_affect_kill_credit(self):
        lua=kills_client()
        lua.execute("""
            nx=secret;px=secret;beginKill('1');finishKill()
            mapID=secret;beginKill('2');finishKill()
            mapID=37
            UnitPosition=function() error('not available') end
            C_Map.GetPlayerMapPosition=function() error('blocked') end
            beginKill('3');finishKill()
            C_Map.GetPlayerMapPosition=function() return {x=0,y=0} end
            beginKill('4');finishKill()
            assert(kills()==4 and points()==1 and not next(entry().locations) and not entry().killLocations)
            publicTree(AzerothFieldbookDB)
        """)

    def test_sampler_rejects_identity_and_map_changes(self):
        lua=kills_client()
        lua.execute("""
            local guid=beginKill('1')
            UnitPosition=function() units.target=spawn('other',false);return 0.8,0.8,0,0 end
            assert(not ns.CreatureLocations.Sample('target',guid,37))
            mapID=52;mapName='Other zone'
            assert(not ns.CreatureLocations.Sample(nil,nil,37))
        """)

    def test_locked_kills_preserve_history_and_add_new_maps_through_reload(self):
        lua=kills_client()
        lua.execute("""
            beginKill('1')
            ns.CreatureLocations.Record(entry(),{mapID=37,name='Test zone',
                point={x=4000,y=5000,seenAt=stamp,approximate=false}})
            entry().locations['Test zone']=true;entry().subzones={['Test zone']={Old=true}}
            entry().confirmed=true
            finishKill();mapID=52;mapName='Other zone';beginKill('2');finishKill()
            assert(kills()==2 and count(entry().killLocations)==2 and count(pointsIn())==1)
            assert(not entry().locations['Other zone'] and count(entry().subzones['Test zone'])==1)
            local j=ns.CreateBestiaryJournal(AzerothFieldbookDB,function() return 42 end)
            assert(j.entries[42].killLocations[37].points[1+4000*10001+5000])
            assert(j.entries[42].killLocations[52].points[1+4000*10001+5000])
            assert(#ns.CreatureLocations.Zones(j.entries[42])==2)
            j:DeleteEntry(42);assert(not j.entries[42])
        """)

    def test_living_reset_discards_pending_position(self):
        lua=kills_client()
        lua.execute("""
            nx=nil;local guid=beginKill('1');fire('PARTY_KILL','Player-1-1',guid)
            px=0.9;py=0.9;units.target.combat=false;tick()
            assert(not pointsIn() and kills()==0)
            px=0.7;units.target.combat=true;finishKill()
            assert(kills()==1 and count(pointsIn())==1 and pointsIn()[1+7000*10001+9000].approximate)
        """)

    def test_legacy_zone_name_resolution_rejects_ambiguous_and_secret_maps(self):
        lua=geometry_client()
        lua.execute(MAP_API)
        lua.execute('''
            C_Map.GetMapInfo=function(id)
                return {name=id==37 and 'Test zone' or 'World',parentMapID=id==37 and 1 or 0}
            end
            local calls=0
            C_Map.GetMapChildrenInfo=function(root,kind,recursive)
                assert(root==1 and recursive and kind==nil);calls=calls+1
                return {{name='Other zone',mapID=52},{name='Same name',mapID=53},
                    {name='Same name',mapID=54},secret,{name='Secret map',mapID=secret}}
            end
            local e={locations={['Test zone']=true,['Other zone']=true,['Same name']=true,['Secret map']=true}}
            local zones=ns.CreatureLocations.Zones(e);local byName={}
            for _,z in ipairs(zones) do byName[z.name]=z end
            eq(byName['Test zone'].mapID,37);eq(byName['Other zone'].mapID,52)
            assert(not byName['Same name'].mapID and not byName['Secret map'].mapID)
            ns.CreatureLocations.Zones(e);eq(calls,1,'reuse map-name index')
        ''')

    def test_bounded_history_and_exact_upgrade(self):
        lua=geometry_client()
        lua.execute('''
            local e={};local L=ns.CreatureLocations
            for i=1,300 do L.Record(e,{mapID=37,name='Elwynn',point={x=i,y=i,seenAt=i,approximate=true}}) end
            local n=0;for _ in pairs(e.killLocations[37].points) do n=n+1 end
            eq(n,256);assert(not e.killLocations[37].points[1+10001+1])
            local key=1+300*10001+300
            L.Record(e,{mapID=37,name='Elwynn',point={x=300,y=300,seenAt=301,approximate=false}})
            L.Record(e,{mapID=37,name='Elwynn',point={x=300,y=300,seenAt=302,approximate=true}})
            assert(not e.killLocations[37].points[key].approximate)
            for id=1,100 do L.RememberMap(e,{mapID=id,name='Zone '..id}) end
            n=0;for _ in pairs(e.killLocations) do n=n+1 end;eq(n,64)
        ''')

    def test_backup_roundtrip_validation_tracking_merge_and_sharing_isolation(self):
        lua=new_ui_client(['CreatureLocations.lua','SharingReport.lua','BestiaryBackups.lua','BestiaryJournal.lua','Tracking.lua'])
        lua.execute('''
            db={accountWideTracking=false};local j=ns.CreateBestiaryJournal(db,function() return 42 end)
            local e=j:Ensure(42,false,'Creature');e.category='Beast';e.locations.Elwynn=true
            local L=ns.CreatureLocations
            L.Record(e,{mapID=37,name='Elwynn',width=4000,height=3000,point={x=4321,y=6789,seenAt=now,approximate=true}})
            local backup=assert(j:CreateBackup())
            local decoded=assert(ns.BestiaryBackups.Decode(assert(ns.BestiaryBackups.Encode(backup))))
            local key=1+4321*10001+6789
            eq(decoded.bestiary.entries[42].killLocations[37].points[key].x,4321)
            assert(j:RestoreBackup(decoded))
            assert(not ns.SharingReport.Capture(j,42).killLocations,'coordinates remain personal')
            decoded.bestiary.entries[42].killLocations[37].points[key].x=10001
            assert(not ns.BestiaryBackups.Validate(decoded,true))
            db.accountWideTracking=true
            local account=ns.InitializeTracking(db)
            local other={accountWideTracking=false};local j2=ns.CreateBestiaryJournal(other,function() return 42 end)
            local e2=j2:Ensure(42,false,'Creature')
            L.Record(e2,{mapID=37,name='Elwynn',point={x=1000,y=2000,seenAt=now,approximate=false}})
            L.Record(e2,{mapID=37,name='Elwynn',point={x=4321,y=6789,seenAt=now,approximate=false}})
            other.accountWideTracking=true;ns.InitializeTracking(other)
            local p=account.bestiary.entries[42].killLocations[37].points
            assert(p[key] and not p[key].approximate and p[1+1000*10001+2000])
            assert(db.bestiary.entries[42].killLocations[37].points[key].approximate,'character source preserved')
        ''')


class LocationGeometryTests(unittest.TestCase):
    def test_one_two_collinear_and_unknown_scale_remain_dots(self):
        lua=geometry_client()
        lua.execute('''
            for _,coords in ipairs({{{100,100}},{{100,100},{120,120}},{{100,100},{150,150},{200,200}}}) do
                local p,t,c=shape(coords);eq(#p,#coords);eq(#t,0);assert(not next(c))
            end
            local p,t,c=ns.LocationGeometry.Build({points={{x=100,y=100},{x=150,y=100},{x=100,y=150}}})
            eq(#p,3);eq(#t,0);assert(not next(c))
        ''')

    def test_close_triangles_separate_populations_and_distant_outlier(self):
        lua=geometry_client()
        lua.execute('''
            local p,t,c=shape({{100,100},{150,100},{100,150},{1000,1000},{1050,1000},{1000,1050},{5000,5000}})
            eq(#t,2);eq(area(p,t),2500);assert(not c[7])
            local n=0;for _ in pairs(c) do n=n+1 end;eq(n,6)
            local p2,t2=shape({{100,100},{250,100},{100,250}})
            eq(#t2,0,'two short edges do not permit a long diagonal')
        ''')

    def test_square_ties_determinism_and_nonoverlapping_grid(self):
        lua=geometry_client()
        lua.execute('''
            local p,t=shape({{100,100},{200,100},{200,200},{100,200}})
            eq(#t,2);eq(area(p,t),10000)
            local p2,t2=shape({{100,200},{200,100},{100,100},{200,200}})
            eq(#t2,2);eq(area(p2,t2),10000)
            for i,v in ipairs(t) do for j=1,3 do eq(v[j],t2[i][j]) end end
            local coords={}
            for y=1,16 do for x=1,16 do coords[#coords+1]={x*50,y*50} end end
            local p3,t3=shape(coords)
            eq(#p3,256);eq(#t3,450);assert(math.abs(area(p3,t3)-750^2)<0.001)
        ''')

    def test_yard_scale_respects_map_aspect_and_no_sparse_hull_fill(self):
        lua=geometry_client()
        lua.execute('''
            local p,t=shape({{100,100},{300,100},{100,150}},10000,1000)
            eq(#t,0,'200 yard horizontal edge excluded')
            local p2,t2=shape({{100,100},{300,100},{100,150}},1000,10000)
            eq(#t2,1);eq(area(p2,t2),500)
            local p3,t3=shape({{100,100},{100,150},{150,100},{250,100},{400,100},{550,100},{600,100},{600,150}})
            assert(area(p3,t3)<10000,'a line of samples does not fill the whole cluster hull')
        ''')


class LocationsWindowTests(unittest.TestCase):
    def client(self, book=False):
        modules=['CreatureLocations.lua','LocationGeometry.lua','WindowFocus.lua','WindowPositions.lua','UIScale.lua',
                 'BestiaryJournal.lua','CreatureLocationOverlay.lua','CreatureLocationsWindow.lua','FieldbookShell.lua','Scrollbars.lua']
        if book: modules+=['ActionButtons.lua','BestiaryPages.lua','BestiaryBook.lua']
        lua=new_ui_client(modules)
        lua.execute(MAP_API)
        lua.execute('''
            local create=CreateFrame
            function CreateFrame(...)
                local object=create(...)
                if object.kind=='Texture' then
                    function object:SetTexture(id) self.textureID=id end
                    function object:GetTexture() return self.textureID end
                    function object:SetColorTexture(...) self.rgba={...} end
                    function object:SetVertexColor(...) self.tint={...} end
                    function object:SetDesaturated(value) self.desaturated=value end
                    function object:SetRotation(value) self.rotation=value end
                    function object:SetVertexOffset(i,x,y)
                        self.vertices=self.vertices or {};self.vertices[i]={x,y}
                    end
                elseif object.template=='BackdropTemplate' then
                    function object:SetBackdrop(value) self.backdrop=value end
                    function object:SetBackdropBorderColor(...) self.borderColor={...} end
                end
                return object
            end
            db={};ns.UIScale:Initialize(db)
            j=ns.CreateBestiaryJournal(db,function() return 42 end)
            e=j:Ensure(42,false,'Creature');e.locations['Test zone']=true
            local L=ns.CreatureLocations
            L.Record(e,{mapID=37,name='Test zone',width=4000,height=3000,point={x=1000,y=1000,seenAt=now,approximate=true}})
            C_Map.GetMapArtLayers=function() return {{layerWidth=1000,layerHeight=668,tileWidth=256,tileHeight=256}} end
            C_Map.GetMapArtLayerTextures=function() return {1,2,3,4,5,6,7,8,9,10,11,12} end
            C_MapExplorationInfo={GetExploredMapTextures=function() return {{textureWidth=280,textureHeight=290,
                offsetX=30,offsetY=40,fileDataIDs={101,102,103,104},isShownByMouseOver=false}} end}
            window=ns.CreateCreatureLocationsWindow(j)
        ''')
        return lua

    def test_atlas_level_links_open_exact_creature_and_viewed_map(self):
        from atlas_test_harness import ATLAS_MODULES
        lua=self.client(book=True)
        for name in ATLAS_MODULES:
            lua.execute((ROOT/name).read_text(encoding='utf-8'),'AzerothFieldbook',lua.globals().ns)
        lua.execute('''
            local shell=ns.CreateBestiaryBook(j):GetShell()
            local atlas=ns.InitializeAtlas(shell,j)
            C_Map.GetMapInfo=function(id)
                return {mapID=id,mapType=3,name=id==38 and 'Other zone' or 'Test zone'}
            end
            local other=j:Ensure(43,false,'Creature')
            local middle=j:Ensure(44,false,'Creature')
            middle.locations['Other zone']=true
            middle.levelsByZone={['Other zone']={[55]=true}}
            for _,entry in ipairs({e,other}) do
                entry.locations['Other zone']=true
                entry.levelsByZone={['Other zone']={[entry.id==42 and 50 or 60]=true}}
            end
            ns.CreatureLocations.Record(e,{mapID=38,name='Other zone',width=4000,height=3000,
                point={x=1200,y=1600,seenAt=now,approximate=false}},'observations')
            local function graph()
                shell:ShowSection('atlas');atlas:SetZone(38,'Other zone')
                local hover=atlas.main.map.levelHover
                hover.scripts.OnEnter(hover);hover.scripts.OnLeave(hover)
                local panel=hover.chart
                panel.scripts.OnEnter(panel)
                return panel
            end
            local panel=graph()
            local function clickName(label,button)
                local link=assert(label:GetText():match('|H([^|]+)|hCreature|h'))
                local frame=label:GetParent()
                frame.scripts.OnHyperlinkClick(frame,link,nil,button or 'LeftButton')
            end
            clickName(panel.low,'RightButton')
            assert(panel:IsShown() and shell.active=='atlas')
            clickName(panel.low)
            local locations=AzerothFieldbookCreatureLocations
            assert(not panel:IsShown() and shell.active=='bestiary')
            assert(AzerothFieldbookBestiarySection.titleHover.id==42 and locations:IsShown())
            assert(AzerothFieldbookBestiarySection.dataTabs.locations.afbSelected)
            assert(AzerothFieldbookBestiarySection.lootScroll:IsVisible())
            eq(locations.activeZone.caption:GetText(),'Other zone')
            eq(locations.status:GetText(),'1 observation position')
            assert(graph()==panel)
            clickName(panel.high)
            assert(AzerothFieldbookBestiarySection.titleHover.id==43 and locations:IsShown())
            eq(locations.activeZone.caption:GetText(),'Other zone')
            eq(locations.activeZone.zone.mapID,38)
            assert(not locations.zoneButtons[2]:IsShown(),'Atlas resolves the name-only zone without repeating it')
            assert(not locations.empty:IsShown(),'Use the viewed map even without saved coordinates')
            graph()
            local bar=panel.plot.bars[6]
            bar.scripts.OnEnter(bar)
            clickName(panel.list.names)
            assert(AzerothFieldbookBestiarySection.titleHover.id==44 and locations:IsShown())
            eq(locations.activeZone.caption:GetText(),'Other zone')
            graph();j.entries[43]=nil
            clickName(panel.high)
            assert(shell.active=='atlas','Do not open a deleted creature')
        ''')

    def test_locations_defaults_to_observations_and_remembers_the_selected_layer(self):
        lua=self.client()
        lua.execute('''
            eq(j:GetLocationTrackingMode(),'observations')
            window:Open(42,{mapID=37,name='Test zone'})
            eq(window:GetFrame().status.text,'No mapped observations.')
            e.observationLocations=e.killLocations;e.killLocations={}
            window:Open(42);local f=window:GetFrame()
            eq(j:GetLocationTrackingMode(),'observations')
            eq(f.status.text,'1 observation position')
            f.trackingMode.scripts.OnClick();window:Refresh()
            eq(j:GetLocationTrackingMode(),'kills','manual selection survives refresh')
            window:Hide();window:Open(42)
            eq(j:GetLocationTrackingMode(),'kills','reopening keeps the selected layer')
            assert(f.trackingMode.halo[1]:IsVisible())
            ns.CreatureLocations.Record(e,{mapID=37,name='Test zone',point={x=1200,y=1000,seenAt=now}})
            window:Hide();window:Open(42)
            eq(j:GetLocationTrackingMode(),'kills')
            assert(f.status.text:find('1 mapped position •',1,true))
            local other=j:Ensure(43,false,'Observed creature')
            other.observationLocations=e.observationLocations
            window:SetCreature(43);eq(j:GetLocationTrackingMode(),'kills')
            eq(f.status.text,'No mapped kills.')
            assert(f.trackingMode.halo[1]:IsVisible() and f.mapBorder:IsVisible())
            j:Ensure(44,false,'Unmapped creature')
            window:SetCreature(44);eq(j:GetLocationTrackingMode(),'kills')
            assert(not f.trackingMode:IsVisible() and not f.mapBorder:IsVisible())
            assert(not f.paper:IsVisible() and not f.status:IsVisible() and not f.legend:IsVisible())
            window:Open(42,{mapID=37,name='Test zone'})
            assert(f.paper:IsVisible() and f.status:IsVisible() and f.legend:IsVisible())
            assert(f.trackingMode.halo[1]:IsVisible() and not f.trackingMode.sword.desaturated)
            eq(ns.CreateBestiaryJournal(db,function() end):GetLocationTrackingMode(),'kills')
            f.trackingMode.scripts.OnClick()
            window:SetCreature(43);eq(j:GetLocationTrackingMode(),'observations')
            assert(f.trackingMode.sword.desaturated and not f.trackingMode.halo[1]:IsVisible())
        ''')

    def test_older_kill_total_starts_empty_then_the_open_sword_view_gets_a_marker(self):
        lua=self.client()
        lua.execute('''
            e.kills=42;e.killLocations=nil
            window:Open(42)
            local f=window:GetFrame()
            f.trackingMode.scripts.OnClick()
            eq(f.status.text,'No mapped kills.')
            assert(f.legend.text:find('Older kills',1,true))
            function GetTime() return 100 end
            function UnitExists(unit) return unit=='target' end
            function UnitPlayerControlled() return false end
            function UnitIsTapDenied() return false end
            j:Observe('target')
            assert(not e.killLocations)
            function UnitIsDead() return true end
            assert(j:RecordKill('target'))
            window:Refresh()
            eq(e.kills,43)
            eq(f.status.text,'1 mapped position • 0 approximate')
            assert(f.legend.text:find('Violet',1,true))
            assert(f.activeZone.zone.data==e.killLocations[37])
            f.trackingMode.scripts.OnClick()
            eq(f.status.text,'No mapped observations.')
            f.trackingMode.scripts.OnClick()
            eq(f.status.text,'1 mapped position • 0 approximate')
        ''')

    def test_location_map_native_highlight_and_one_level_navigation(self):
        lua=self.client()
        lua.execute("""
            window:Open(42);local f=window:GetFrame();local map=f.map
            local revision=j.revision
            local infos={[37]={mapID=37,name='Zone',parentMapID=12},
                [12]={mapID=12,name='Continent',parentMapID=0},
                [38]={mapID=38,name='Child',parentMapID=37},
                [39]={mapID=39,name='Deeper child',parentMapID=38}}
            C_Map.GetMapInfo=function(id) return infos[id] end
            C_Map.GetMapInfoAtPosition=function(id,x,y)
                assert(x==0.5 and y==0.5);return infos[39]
            end
            map.GetLeft=function() return 0 end;map.GetTop=function() return map:GetHeight() end
            map.GetEffectiveScale=function() return 1 end;map.IsMouseOver=function() return true end
            GetCursorPosition=function() return map:GetWidth()/2,map:GetHeight()/2 end
            C_Map.GetMapHighlightInfoAtPosition=function() return 123,nil,1,1,.4,.3,.2,.1 end
            map:UpdateRegionHighlight();assert(map.regionHighlight:IsShown())
            map:Navigate('LeftButton');eq(f.activeZone.caption:GetText(),'Child','zoom in only one level')
            assert(f.zoneButtons[2].zone.name=='Test zone','unrecorded map keeps recorded zones available')
            assert(not map.regionHighlight:IsShown())
            map:Navigate('RightButton');eq(f.activeZone.caption:GetText(),'Test zone','recorded zone data reused')
            map:Navigate('RightButton');eq(f.activeZone.caption:GetText(),'Continent')
            map:Navigate('RightButton');eq(f.activeZone.caption:GetText(),'Continent','root stops navigation')
            eq(j.revision,revision,'browsing never records locations')
            C_Map.GetMapHighlightInfoAtPosition=function() error('unavailable') end
            map:UpdateRegionHighlight();assert(not map.regionHighlight:IsShown())
            C_Map.GetMapInfoAtPosition=function() return {mapID=99,parentMapID=99,name='Cycle'} end
            map:Navigate('LeftButton');eq(f.activeZone.caption:GetText(),'Continent')
        """)

    def test_locations_wheel_zoom_pan_and_transformed_map_click(self):
        lua=self.client()
        lua.execute("""
            window:Open(42);local f=window:GetFrame();local m=f.map;local c=m.canvas
            f.trackingMode.scripts.OnClick()
            local x,y=.25,.5
            m.GetLeft=function() return 0 end;m.GetTop=function() return m:GetHeight() end
            m.GetEffectiveScale=function() return 2 end;m.IsMouseOver=function() return true end
            GetCursorPosition=function() return 2*x*m:GetWidth(),2*(1-y)*m:GetHeight() end
            local function near(a,b) assert(math.abs(a-b)<1e-6) end
            local hits=0
            C_Map.GetMapInfoAtPosition=function(id,u,v)
                hits=hits+1;near(u,.25);near(v,.5)
                return {mapID=38,parentMapID=id,name='Child'}
            end
            local dot
            for _,o in ipairs(objects) do if o.parent==c and o.location and o:IsShown() then dot=o end end
            dot.scripts.OnMouseWheel(dot,1)
            near(c:GetScale(),1.25);near(c.panX,.0625);near(c.panY,.125)
            assert(f.playerArrow.parent==c and m.regionHighlight.parent==c)
            near(f.playerArrow:GetWidth()*c:GetScale(),27)
            dot.scripts.OnMouseDown(dot,'LeftButton')
            x,y=.15,.6;f.scripts.OnUpdate(f,.01)
            near(c.panX,.1625);near(c.panY,.025)
            dot.scripts.OnMouseUp(dot,'LeftButton');eq(hits,0)
            m.scripts.OnMouseDown(m,'LeftButton');m.scripts.OnMouseUp(m,'LeftButton')
            eq(hits,1);eq(c:GetScale(),1);eq(c.panX,0);eq(c.panY,0)
            m.scripts.OnMouseWheel(m,20);eq(c:GetScale(),4)
            m.scripts.OnMouseDown(m,'LeftButton')
            x,y=5,-5;m.scripts.OnMouseUp(m,'LeftButton')
            eq(c.panX,0);eq(c.panY,3);eq(hits,1)
            x,y=.5,.5;m.scripts.OnMouseWheel(m,-20)
            eq(c:GetScale(),1);eq(c.panX,0);eq(c.panY,0)
        """)

    def test_direct_zone_buttons_scroll_reuse_and_unavailable_map(self):
        lua=self.client()
        lua.execute('''
            window:Open(42);f=window:GetFrame()
            f.trackingMode.scripts.OnClick()
            assert(f:IsShown() and not f.zoneName and not f.zoneButton and not f.menu and not f.currentZone)
            assert(f.zoneButtons[1]==f.activeZone and f.activeZone.selected:IsShown())
            assert(f.currentMarker:IsVisible() and f.currentMarker.button==f.activeZone)
            eq(f.activeZone.caption:GetText(),'Test zone')
            assert(not f.zoneScroll.ScrollBar:IsShown())
            assert(f.status.text:find('1 approximate',1,true) and not f.empty:IsShown())
            local size=#objects;window:Refresh();window:Open(42);eq(#objects,size,'reuse textures and controls')
            for id=1,10 do ns.CreatureLocations.RememberMap(e,{mapID=id,name='Zone '..id}) end;j:Touch();window:Refresh()
            assert(f.zoneScroll.ScrollBar:IsShown() and f.zoneBody:GetHeight()>f.zoneScroll:GetHeight())
            local row=f.zoneButtons[11];row.scripts.OnClick(row)
            assert(f.activeZone==row and row.selected:IsShown() and not f.zoneButtons[1].selected:IsShown())
            assert(f.zoneScroll:GetVerticalScroll()>0)
            assert(not f.empty:IsShown())
            eq(f.status.text,'No mapped kills.')
            assert(f.currentMarker.button==f.zoneButtons[1] and f.currentMarker.button~=row)
            f.zoneButtons[1].scripts.OnClick(f.zoneButtons[1]);assert(f.status.text:find('1 approximate',1,true))
            eq(f.zoneScroll:GetVerticalScroll(),0)
            assert(f.activeZone==f.zoneButtons[1] and not row.selected:IsShown())
            local getLayers=C_Map.GetMapArtLayers
            C_Map.GetMapArtLayers=function() return secret end
            window:Open(42);assert(f.empty:IsShown() and f.empty.text:find('map unavailable',1,true))
            assert(f.emptyGuide:IsShown() and not f.emptyGuide.text:find('40 yards',1,true))
            assert(not f.paper:IsVisible() and not f.mapBorder:IsVisible())
            assert(not f.status:IsVisible() and not f.legend:IsVisible())
            assert(f.zoneScroll:IsVisible() and f.activeZone:IsVisible() and f.empty.point[2]==f.map)
            C_Map.GetMapArtLayers=getLayers
            row.scripts.OnClick(row)
            assert(f.paper:IsVisible() and f.mapBorder:IsVisible() and not f.empty:IsVisible())
            assert(f.status:IsVisible() and f.legend:IsVisible())
            j:DeleteEntry(42);window:Refresh()
            assert(not f.activeZone and not f.zoneScroll.ScrollBar:IsShown())
            assert(not f.currentMarker:IsShown() and not f.currentMarker.button)
            for _,button in ipairs(f.zoneButtons) do assert(not button:IsShown() and not button.zone) end
            eq(f.empty.text,'No locations recorded yet.')
        ''')

    def test_empty_map_explains_observation_requirements_until_a_zone_is_recorded(self):
        lua=self.client(book=True)
        lua.execute('''
            local book=ns.CreateBestiaryBook(j)
            book:OpenAtUnit('target')
            e.locations={};e.killLocations=nil;e.observationLocations=nil;j:Touch()
            AzerothFieldbookBestiarySection.dataTabs.locations.scripts.OnClick()
            local f=AzerothFieldbookCreatureLocations
            local function checkEmpty()
                eq(f.empty:GetText(),'No locations recorded yet.')
                assert(f.empty:IsVisible() and f.emptyGuide:IsVisible())
                assert(not f.paper:IsShown() and not f.map:IsVisible() and not f.zoneScroll:IsVisible())
                assert(not f.status:IsVisible() and not f.legend:IsVisible())
                assert(not f.expandButton:IsVisible() and not f.trackingMode:IsVisible() and not f.mapBorder:IsVisible())
                assert(not f.brightness.panel:IsVisible() and not f.playerCoordinates:IsVisible())
                for _,phrase in ipairs({'instances','nameplates','soft targets','target','mouse over','living','40 yards','out of combat',
                    'seen it fighting','25 map checks','42 yards','zone borders'}) do
                    assert(f.emptyGuide:GetText():find(phrase,1,true),phrase)
                end
                eq(f.empty.justifyH,'CENTER');eq(f.emptyGuide.justifyH,'CENTER')
                eq(f.empty.point[1],'TOP');eq(f.empty.point[2],f);eq(f.empty.point[3],'TOP');eq(f.empty.point[4],0)
                eq(f.emptyGuide.point[2],f.empty);eq(f.emptyGuide.point[4],0)
                eq(f.emptyGuide:GetWidth(),f:GetWidth()-48)
                local top=-f.empty.point[5]
                local bottom=top+f.empty:GetStringHeight()-f.emptyGuide.point[5]+f.emptyGuide:GetStringHeight()
                assert(top>0 and math.abs(f:GetHeight()-bottom-top)<0.01)
            end
            checkEmpty()
            for _,dt in ipairs({0.08,0.16,0.3}) do
                ns.CreatureLocations.RememberMap(e,{mapID=37,name='Test zone'},'observations')
                j:Touch();book:Refresh()
                assert(not f.empty:IsVisible() and not f.emptyGuide:IsVisible())
                assert(f.paper:IsVisible() and f.map:IsVisible() and f.zoneScroll:IsVisible())
                assert(f.status:IsVisible() and f.legend:IsVisible())
                assert(f.brightness.panel:IsVisible() and f.playerCoordinates:IsVisible())
                assert(f.expandButton:IsVisible() and f.trackingMode:IsVisible() and f.mapBorder:IsVisible())
                f.expandButton.scripts.OnClick()
                f.scripts.OnUpdate(f,dt)
                e.observationLocations=nil;j:Touch();book:Refresh()
                f.scripts.OnUpdate(f,0.3)
                checkEmpty()
                local b=AzerothFieldbookBestiarySection
                assert(not f.expanded and b.modelBorder:IsVisible() and b.lootScroll:IsVisible())
                eq(f.map:GetScale(),1);eq(b.detail.alpha,1)
            end
        ''')

    def test_current_zone_follows_player_without_switching_the_view_or_adding_zones(self):
        lua=self.client()
        lua.execute('''
            local calls=0
            function SetPortraitTexture(texture,unit)
                assert(unit=='player')
                calls=calls+1
                texture:SetTexture(901)
            end
            ns.CreatureLocations.RememberMap(e,{mapID=38,name='Other zone'})
            window:Open(42)
            local f=window:GetFrame()
            local other,here=unpack(f.zoneButtons)
            local marker=f.currentMarker
            eq(here.zone.mapID,37)
            assert(f.activeZone==here and marker:IsVisible() and marker.button==here and marker.point[2]==here)
            assert(marker.portrait:IsVisible() and not marker.star:IsShown() and not marker:IsMouseEnabled())
            eq(marker.portrait.textureID,901)
            assert(f.playerArrow.textureID:find('MinimapArrow',1,true))
            assert(here.caption:GetWidth()+marker:GetWidth()<here:GetWidth())
            local revision=j.revision
            C_Map.GetMapInfo=function(id)
                if id==39 then return {mapID=id,mapType=5,name='Town',parentMapID=38} end
                return {mapID=id,mapType=3,name='Other zone'}
            end
            for _,id in ipairs({38,39,99,secret}) do
                mapID=id;f.scripts.OnUpdate(f,0.51)
                assert(f.activeZone==here and here.selected:IsShown() and marker.button~=here)
                eq(marker:IsShown(),id==38 or id==39)
                if marker:IsShown() then assert(marker.button==other and marker.point[2]==other) end
                eq(#f.zoneButtons,2)
            end
            eq(calls,1,'moving the portrait reuses the existing player texture')
            eq(j.revision,revision)
        ''')

    def test_current_zone_star_until_player_portrait_is_ready(self):
        lua=self.client()
        lua.execute('''
            window:Open(42)
            local marker=window:GetFrame().currentMarker
            local function updated()
                marker.scripts.OnEvent(marker,'UNIT_PORTRAIT_UPDATE','player')
            end
            assert(marker.star:IsVisible() and marker.star.textureID:find('RewardStar.png',1,true))
            assert(not marker.portrait:IsShown())
            function SetPortraitTexture(texture,unit) texture:SetTexture(902) end
            updated()
            assert(marker.portrait:IsVisible() and not marker.star:IsShown())
            for _,setter in ipairs({function() end,function() error('loading') end,
                function(t) t:SetTexture(secret) end}) do
                SetPortraitTexture=setter
                updated()
                assert(marker.star:IsVisible() and not marker.portrait:IsShown())
            end
            function SetPortraitTexture(texture,unit) texture:SetTexture('Player portrait') end
            updated()
            assert(marker.portrait:IsVisible() and not marker.star:IsShown())
        ''')

    def test_direct_zone_buttons_disambiguate_maps_and_wrap_long_names(self):
        lua=self.client()
        lua.execute('''
            local L=ns.CreatureLocations
            L.RememberMap(e,{mapID=38,name='Test zone'},'observations')
            L.RememberMap(e,{mapID=39,name='This zone has a name longer than the side panel'})
            window:Open(42)
            local f=window:GetFrame()
            local first,second,third=unpack(f.zoneButtons)
            assert(first.caption:GetText()~=second.caption:GetText())
            assert(f.currentMarker.button==first and f.currentMarker.button~=second)
            assert(third:GetHeight()>first:GetHeight() and third:GetHeight()>third.caption:GetStringHeight())
            second.scripts.OnClick(second)
            eq(f.activeZone.zone.mapID,38)
            eq(f.activeZone.zone.data,e.observationLocations[38])
            f.trackingMode.scripts.OnClick()
            eq(f.activeZone.zone.mapID,38)
            eq(f.status.text,'No mapped kills.')
            assert(f.status.point[2]==f.zoneScroll and f.legend.point[2]==f.status)
        ''')

    def test_expanded_map_keeps_the_index_and_redraws_the_selected_zone(self):
        lua=self.client(book=True)
        lua.execute('''
            function GetPlayerFacing() return 0.8 end
            local L=ns.CreatureLocations
            L.Record(e,{mapID=38,name='Other zone',width=4000,height=3000,
                point={x=2000,y=3000,seenAt=now}},'observations')
            local book=ns.CreateBestiaryBook(j)
            book:OpenAtUnit('target')
            local b=AzerothFieldbookBestiarySection
            b.dataTabs.locations.scripts.OnClick()
            local f=AzerothFieldbookCreatureLocations
            local other=f.zoneButtons[1]
            other.scripts.OnClick(other)
            mapID=38;mapName='Other zone'
            local width,height=f.map:GetWidth(),f.map:GetHeight()
            local arrow=f.expandButton.arrow
            assert(arrow.textureID:find('Artwork',1,true) and arrow.textureID:find('MapExpandArrow.png',1,true))
            eq(arrow:GetWidth(),16);eq(arrow:GetHeight(),16)
            local dot
            for _,child in ipairs(objects) do
                if child.parent==f.map.canvas and child.location then dot=child end
            end
            assert(dot and dot:IsVisible())
            local function checkMap()
                eq(f.activeZone.zone.mapID,38)
                assert(f.currentMarker:IsVisible() and f.currentMarker.button==other)
                assert(f.map:IsVisible() and f.expandButton:IsVisible() and f.trackingMode:IsVisible())
                assert(f.expandButton.parent==f.map and f.expandButton:GetFrameLevel()>f.map:GetFrameLevel())
                eq(f.expandButton.afbSelected,f.expanded,'only the minimise button has a yellow bevel')
                local border=f.mapBorder
                assert(border:IsVisible() and not border:IsMouseEnabled() and border.parent==f)
                eq(border.backdrop.edgeFile,b.modelBorder.backdrop.edgeFile)
                eq(border.backdrop.edgeSize,b.modelBorder.backdrop.edgeSize)
                for i=1,4 do eq(border.borderColor[i],b.modelBorder.borderColor[i]) end
                local tl,br=unpack(border.points)
                assert(tl[2]==f.map and tl[4]==-2 and tl[5]==2)
                assert(br[2]==f.map and br[4]==2 and br[5]==-2)
                local panel=f.brightness.panel
                assert(panel.parent==f and panel.point[2]==b.dataArea and panel.point[3]=='BOTTOMLEFT')
                assert(panel.point[4]==0 and panel.point[5]<0,'brightness stays under the left edge of the data area')
                local point=f.expandButton.point
                assert(point[1]=='TOPRIGHT' and point[2]==f.map and point[3]=='TOPRIGHT' and point[4]<0 and point[5]<0)
                eq(j:GetLocationTrackingMode(),'observations')
                eq(j:GetBestiaryDataTab(),'locations')
                assert(math.abs(f.map:GetWidth()/f.map:GetHeight()-1000/668)<0.00001)
                eq(dot.point[4],0.2*f.map:GetWidth());eq(dot.point[5],-0.3*f.map:GetHeight())
                eq(f.playerArrow.point[4],px*f.map:GetWidth());eq(f.playerArrow.point[5],-py*f.map:GetHeight())
                assert(f.playerArrow:IsVisible() and f.brightness:IsVisible() and f.status:IsVisible())
                assert(b.rows[1]:IsVisible() and b.search:IsVisible() and b.listFilterButton:IsVisible())
                eq(arrow.texCoord[1],0);eq(arrow.texCoord[2],1)
                eq(arrow.texCoord[3],f.expanded and 1 or 0)
                eq(arrow.texCoord[4],f.expanded and 0 or 1)
                local listBottom=-f.zoneScroll.point[3]+f.zoneScroll:GetHeight()
                local statusTop=f.expanded and -f.status.point[3] or listBottom+12
                assert(listBottom<=f:GetHeight())
                assert(statusTop+f.status:GetStringHeight()+8+f.legend:GetStringHeight()<=f:GetHeight())
                local first,second=unpack(f.zoneButtons)
                eq(first.point[2],second.point[2])
                assert(-second.point[3]>=-first.point[3]+first:GetHeight(),'zones form a vertical list')
            end
            local function toggle()
                f.expandButton.scripts.OnClick(f.expandButton)
                f.scripts.OnUpdate(f,0.3)
            end
            local revision=j.revision
            toggle();checkMap()
            assert(f.expanded and not f.creature,'the creature name is already in the header')
            assert(f:GetWidth()>600 and f.map:GetWidth()>width*1.4 and f.map:GetHeight()>height*1.4)
            local function checkHeader(id)
                assert(b.title:IsVisible() and b.titleHover.id==id and b.portraitFrame:IsVisible())
                assert(b.summaryArea:IsVisible() and b.killCount:IsVisible())
                assert(b.creatureNotesButton:IsVisible() and not b.rumoursButton:IsShown())
                local x,y=b.dataArea.point[2]+f.point[4],b.dataArea.point[3]+f.point[5]
                assert(f.point[2]==b.dataArea and x>306 and x+f:GetWidth()<=b:GetWidth())
                eq(y,b.modelBorder.point[3],'map starts at the model')
                eq(y,b.lootBorder.point[3],'map starts at the loot panel')
                eq(f:GetHeight()-y,b.dataArea:GetHeight()-b.dataArea.point[3],'preserve footer')
                assert(-b.detail.point[3]-y>=-b.summaryArea.point[3]+b.summaryArea:GetHeight()+5)
                assert(not b.lootScroll:IsVisible() and not b.modelBorder:IsVisible())
                assert(not b.confirm:IsVisible() and not b.dataTabs.locations:IsVisible())
            end
            checkHeader(42)
            eq(-f.zoneScroll.point[3],12+f.paper:GetHeight())
            assert(f.status.point[2]>f.zoneScroll:GetWidth() and f.legend.point[2]==f.status)
            toggle();checkMap()
            assert(not f.expanded and b.lootScroll:IsVisible() and b.confirm:IsVisible() and b.title:IsVisible())
            eq(f.point[2],b.dataArea)
            eq(f.zoneScroll.point[3],f.paper.point[3],'first zone aligns with the terrain')
            eq(f.paper.point[3],0,'no space reserved for a header')
            eq(f.map:GetWidth(),width);eq(f.map:GetHeight(),height)
            assert(f.zoneScroll.point[2]>=width and b.dataTabs.locations.afbSelected)
            local objectsBefore=#objects
            toggle();toggle();eq(#objects,objectsBefore,'resizing reuses map and zone controls')
            eq(j.revision,revision,'resizing only changes presentation')
            toggle()
            local named=j:Ensure(43,false,'Another creature')
            for i=1,10 do named.locations['Unresolved zone '..i]=true end
            book:Refresh()
            checkHeader(42)
            local row=b.rows[1].id==43 and b.rows[1] or b.rows[2]
            row.scripts.OnClick(row)
            assert(f.expanded and f:IsVisible() and f.empty:IsVisible() and not dot:IsVisible())
            assert(b.detail.point[3]<0,'a long summary moves the whole map down')
            checkHeader(43)
            toggle()
            assert(b.title:IsVisible() and b.modelBorder:IsVisible() and b.titleHover.id==43)
        ''')

    def test_map_resize_eases_reverses_and_resets_without_rebuilding_each_frame(self):
        lua=self.client(book=True)
        lua.execute('''
            function GetPlayerFacing() return 1.2 end
            local book=ns.CreateBestiaryBook(j)
            book:OpenAtUnit('target')
            local b=AzerothFieldbookBestiarySection
            b.dataTabs.locations.scripts.OnClick()
            local f=AzerothFieldbookCreatureLocations
            f.trackingMode.scripts.OnClick()
            assert(f.trackingMode.glow:IsVisible())
            local draw,redraws=C_Map.GetMapArtLayerTextures,0
            C_Map.GetMapArtLayerTextures=function(...) redraws=redraws+1;return draw(...) end
            local dot
            for _,o in ipairs(objects) do if o.parent==f.map.canvas and o.location then dot=o end end
            local function width() return f.map:GetWidth()*f.map:GetScale() end
            local function tick(dt) f.scripts.OnUpdate(f,dt) end
            local function click() f.expandButton.scripts.OnClick() end
            local function near(x,y) assert(math.abs(x-y)<0.0001) end
            local function settled()
                eq(f.map:GetScale(),1);eq(f.expandButton:GetScale(),1)
                eq(f.paper.point[2],0);eq(f.paper.point[3],0)
                eq(f.zoneScroll.alpha,1);eq(f.legend.alpha,1);eq(b.detail.alpha,1)
            end
            local initial,prior,priorY=width(),width(),0
            local firstStep,middleStep
            local count=#objects
            click()
            for i=1,24 do
                tick(0.01)
                local y=f.point[5]+f.paper.point[3]
                assert(width()>prior and y>priorY,'continuous travel, including when the layout changes')
                if i==1 then firstStep=width()-prior end
                if i==12 then middleStep=width()-prior;near(f.zoneScroll.alpha,0) end
                assert(b.title:IsVisible() and b.summaryArea:IsVisible() and f.trackingMode:IsVisible())
                eq(f.brightness.panel.alpha or 1,1,'the footer stays opaque during resizing')
                eq(f.brightness.panel:GetEffectiveScale(),b:GetEffectiveScale())
                eq(f.mapBorder:GetEffectiveScale(),b:GetEffectiveScale())
                assert(dot:IsVisible() and f.playerArrow:IsVisible())
                near(dot.point[4]*f.map:GetScale(),width()*0.1)
                near(f.playerArrow.point[4]*f.map:GetScale(),width()*px)
                near(f.playerArrow:GetWidth()*f.map:GetScale(),27)
                near(f.expandButton:GetScale()*f.map:GetScale(),1)
                near(f.trackingMode:GetScale()*f.map:GetScale(),1)
                assert(f.trackingMode.glow:IsVisible() and f.trackingMode.halo[1]:IsVisible())
                prior,priorY=width(),y
            end
            tick(0.01);settled()
            assert(f.expanded and middleStep>firstStep*3)
            eq(redraws,1);eq(#objects,count)
            local full=width()
            click();tick(0.07)
            local partial=width()
            assert(partial>initial and partial<full and f.zoneScroll.alpha<1)
            click();near(width(),partial);tick(0.015)
            assert(width()>partial and width()<full,'reverse from the current position')
            tick(0.3);settled();near(width(),full)
            eq(redraws,1,'a reversal before the halfway point reuses the layout')
            click();tick(0.19)
            assert(b.detail.alpha>0 and b.detail.alpha<1)
            b.dataTabs.damage.scripts.OnClick()
            assert(b.damagePanel:IsVisible() and not f:IsVisible())
            b.dataTabs.locations.scripts.OnClick()
            tick(0.3);settled();near(width(),initial)
            assert(f.trackingMode.glow:IsVisible() and f.trackingMode.halo[1]:IsVisible())
            eq(j:GetLocationTrackingMode(),'kills')
            assert(not f.expanded and b.lootScroll:IsVisible())
        ''')

    def test_long_zone_list_keeps_the_selection_visible_in_both_sizes(self):
        lua=self.client(book=True)
        lua.execute('''
            for i=1,15 do ns.CreatureLocations.RememberMap(e,{mapID=100+i,name='Zone '..i}) end
            local book=ns.CreateBestiaryBook(j)
            book:OpenAtUnit('target')
            AzerothFieldbookBestiarySection.dataTabs.locations.scripts.OnClick()
            local f=AzerothFieldbookCreatureLocations
            local last=f.zoneButtons[16]
            last.scripts.OnClick(last)
            for i=1,3 do
                local scroll=f.zoneScroll
                assert(scroll.ScrollBar:IsVisible() and f.activeZone==last)
                assert(last.top>=scroll:GetVerticalScroll())
                assert(last.top+last:GetHeight()<=scroll:GetVerticalScroll()+scroll:GetHeight())
                for index,button in ipairs(f.zoneButtons) do
                    eq(button.point[2],0)
                    if index>1 then
                        local previous=f.zoneButtons[index-1]
                        assert(button.top>previous.top+previous:GetHeight())
                    end
                end
                f.expandButton.scripts.OnClick()
                f.scripts.OnUpdate(f,0.3)
            end
            f.zoneButtons[1].scripts.OnClick(f.zoneButtons[1])
            eq(f.zoneScroll:GetVerticalScroll(),0)
            eq(f.activeZone.zone.mapID,37)
        ''')

    def test_expanded_map_fits_square_and_wide_art_above_the_footer(self):
        lua=self.client(book=True)
        lua.execute('''
            local side=768
            C_Map.GetMapArtLayers=function()
                return {{layerWidth=768,layerHeight=side,tileWidth=256,tileHeight=256}}
            end
            local book=ns.CreateBestiaryBook(j)
            book:OpenAtUnit('target')
            local b=AzerothFieldbookBestiarySection
            b.dataTabs.locations.scripts.OnClick()
            local f=AzerothFieldbookCreatureLocations
            f.expandButton.scripts.OnClick()
            f.scripts.OnUpdate(f,0.3)
            eq(f.map:GetWidth(),f.map:GetHeight())
            assert(f.map:GetHeight()>f:GetWidth()*2/3)
            assert(f:GetHeight()+f.zoneScroll.point[3]>=4*f.zoneButtons[1]:GetHeight())
            side=384
            f.scripts.OnEvent(f,'MAP_EXPLORATION_UPDATED')
            eq(f.map:GetWidth(),f:GetWidth())
            eq(f.map:GetHeight(),f:GetWidth()/2)
            assert(-f.zoneScroll.point[3]>=f.map:GetHeight()+12)
            b.dataTabs.offenses.scripts.OnClick()
            assert(not f.expandButton.afbSelected and not f.brightness:IsVisible())
            assert(not f:IsVisible() and not f.expanded and b.offensePicker:IsVisible() and b.lootScroll:IsVisible())
        ''')

    def test_player_arrow_tracks_position_facing_and_hides_when_unavailable(self):
        lua=self.client()
        lua.execute('''
            facing=0;function GetPlayerFacing() return facing end
            window:Open(42);local f=window:GetFrame();local a=f.playerArrow
            assert(a:IsShown());eq(a.rotation,0)
            eq(a.point[4],px*f.map:GetWidth());eq(a.point[5],-py*f.map:GetHeight())
            px=0.8;py=0.6;facing=1.2;f.scripts.OnUpdate(f,0.05)
            eq(a.point[4],px*f.map:GetWidth());eq(a.rotation,1.2)
            eq(f.playerCoordinates:GetText(),'Player: 80.00, 60.00')
            f.brightness.scripts.OnValueChanged(f.brightness,0.2)
            assert(a:IsShown() and not a.tint,'terrain brightness does not dim player')
            mapID=38;f.scripts.OnUpdate(f,0.05);assert(not a:IsShown())
            assert(not f.playerCoordinates:IsVisible() and f.playerCoordinates:GetText()=='')
            mapID=37;f.scripts.OnUpdate(f,0.05);assert(a:IsShown())
            for _,bad in ipairs({secret,-0.1,1.1,0/0}) do
                px=bad;f.scripts.OnUpdate(f,0.05);assert(not a:IsShown())
                assert(not f.playerCoordinates:IsVisible())
            end
            px=0;py=1;f.scripts.OnUpdate(f,0.05);assert(a:IsShown())
            facing=secret;f.scripts.OnUpdate(f,0.05);assert(not a:IsShown())
            assert(f.playerCoordinates:IsVisible() and f.playerCoordinates:GetText()=='Player: 0.00, 100.00')
            facing=0;C_Map.GetPlayerMapPosition=function() error('unavailable') end
            f.scripts.OnUpdate(f,0.05);assert(not a:IsShown())
            assert(not f.playerCoordinates:IsVisible())
            C_Map.GetPlayerMapPosition=function() return {x=0.5,y=0.5} end
            f.scripts.OnUpdate(f,0.05);assert(a:IsShown())
            C_Map.GetMapArtLayers=function() return nil end
            window:Open(42);assert(not a:IsShown())
        ''')

    def test_close_scale_focus_book_button_selection_and_lifecycle(self):
        lua=self.client(book=True)
        lua.execute('''
            book=ns.CreateBestiaryBook(j);book:OpenAtUnit('target')
            local content=AzerothFieldbookBestiarySection
            assert(content.creatureLocationsButton.enabled)
            eq(content.creatureLocationsButton.parent,content.detail)
            content.creatureLocationsButton.scripts.OnClick()
            local map=AzerothFieldbookCreatureLocations
            assert(map:IsVisible() and content.creatureLocationsButton.afbSelected)
            eq(map:GetWidth(),content.dataArea:GetWidth());eq(map:GetHeight(),content.dataArea:GetHeight())
            eq(map.point[1],'TOPLEFT');eq(map.point[2],content.dataArea)
            eq(map.point[3],'TOPLEFT');eq(map.point[4],0);eq(map.point[5],0)
            assert(map.expandButton.arrow and map.expandButton:IsVisible())
            assert(map.map:GetWidth()>390 and map.map:GetWidth()+12<=map.zoneScroll.point[2])
            assert(map.map:GetHeight()>260 and map.map:GetHeight()<=map:GetHeight())
            assert(content.modelBorder:IsVisible() and content.lootScroll:IsVisible())
            content:Hide();assert(not map:IsVisible())
            content:Show();assert(map:IsVisible() and content.creatureLocationsButton.afbSelected)
            content.creatureLocationsButton.scripts.OnClick();assert(map:IsShown(),'active tab remains open')
            content.dataTabs.abilities.scripts.OnClick();assert(not map:IsShown())
        ''')

    def test_three_nearby_kills_replace_dots_with_translucent_triangle(self):
        lua=self.client()
        lua.execute('''
            ns.CreatureLocations.Record(e,{mapID=37,name='Test zone',point={x=1200,y=1000,seenAt=now,approximate=false}})
            ns.CreatureLocations.Record(e,{mapID=37,name='Test zone',point={x=1000,y=1200,seenAt=now,approximate=false}})
            window:Open(42)
            local f=window:GetFrame();local dots=0
            f.trackingMode.scripts.OnClick()
            for _,o in ipairs(objects) do if o.parent==f.map.canvas and o.location and o:IsShown() then dots=dots+1 end end
            eq(dots,0);assert(f.status.text:find('nearby groups shaded',1,true))
            ns.CreatureLocations.Record(e,{mapID=37,name='Test zone',point={x=9000,y=9000,seenAt=now,approximate=false}})
            j:Touch();window:Refresh();dots=0
            for _,o in ipairs(objects) do if o.parent==f.map.canvas and o.location and o:IsShown() then dots=dots+1 end end
            eq(dots,1,'distant fourth sample remains a dot')
        ''')

    def test_compact_notes_and_overflow_heading_hover_scroll(self):
        lua=self.client(book=True)
        lua.execute('''
            book=ns.CreateBestiaryBook(j);book:OpenAtUnit('target')
            local content=AzerothFieldbookBestiarySection
            eq(content.creatureNotesButton:GetWidth(),58)
            local hover=content.titleHover
            assert(not hover:IsMouseClickEnabled() and hover:IsMouseMotionEnabled())
            j.entries[42].name='Stonesplinter Skullthumper with an exceptionally long creature name'
            j:Touch();book:Refresh();content.title:SetWidth(180)
            hover.scripts.OnEnter(hover)
            assert(hover.nameViewport:IsShown() and not content.title:IsShown())
            hover.scripts.OnUpdate(hover,1.5)
            assert(hover.nameViewport.horizontalScroll>0)
            hover.scripts.OnLeave(hover)
            assert(content.title:IsShown() and not hover.nameViewport:IsShown())
            eq(hover.nameViewport.horizontalScroll,0);assert(not hover.scripts.OnUpdate)
            hover.scripts.OnEnter(hover);hover.scripts.OnUpdate(hover,1.5)
            j.entries[42].name='Wolf';j:Touch();book:Refresh()
            assert(not hover.scripts.OnUpdate and content.title:IsShown())
            hover.scripts.OnEnter(hover);assert(not hover.scripts.OnUpdate,'short headings stay stationary')
        ''')

    def test_map_tile_crops_exploration_padding_and_triangle_vertices(self):
        lua=self.client()
        lua.execute('''
            ns.CreatureLocations.Record(e,{mapID=37,name='Test zone',point={x=1200,y=1000,seenAt=now,approximate=false}})
            ns.CreatureLocations.Record(e,{mapID=37,name='Test zone',point={x=1000,y=1200,seenAt=now,approximate=false}})
            window:Open(42)
            local tile,overlay,triangle
            window:GetFrame().trackingMode.scripts.OnClick()
            for _,o in ipairs(objects) do
                if o.textureID==12 then tile=o end
                if o.textureID==104 then overlay=o end
                if o.parent==window:GetFrame().map.canvas and o.vertices and o.rgba[4]==0.46 then triangle=o end
            end
            assert(tile and overlay and triangle)
            eq(tile.texCoord[2],232/256);eq(tile.texCoord[4],156/256)
            eq(overlay.texCoord[2],24/32);eq(overlay.texCoord[4],34/64)
            eq(triangle.rgba[4],0.46)
            local w,h=triangle:GetWidth(),triangle:GetHeight()
            local base={{0,0},{0,-h},{w,0},{w,-h}}
            local actual={}
            for i=1,4 do actual[i]={base[i][1]+triangle.vertices[i][1],base[i][2]+triangle.vertices[i][2]} end
            assert(math.abs(actual[2][1]-actual[4][1])<0.000001 and math.abs(actual[2][2]-actual[4][2])<0.000001,
                'fourth vertex collapses onto the second, rather than leaving a rectangle')
            for _,p in ipairs(actual) do assert(p[1]>=-0.000001 and p[1]<=w+0.000001 and p[2]>=-h-0.000001 and p[2]<=0.000001) end
        ''')

    def test_boundary_glow_and_brightness_are_independent_and_persist(self):
        lua=self.client()
        lua.execute('''
            for _,p in ipairs({{1200,1000},{1000,1200},{1200,1200}}) do
                ns.CreatureLocations.Record(e,{mapID=37,name='Test zone',point={x=p[1],y=p[2],seenAt=now,approximate=false}})
            end
            window:Open(42);local f=window:GetFrame()
            f.trackingMode.scripts.OnClick()
            assert(f.paper.textureID:find('ParchmentBook.png',1,true))
            j:SetBackgroundBrightness(1.2);window:Refresh()
            eq(f.paper.tint[1],0.504*1.2*0.34);eq(f.paper.tint[3],f.paper.tint[1])
            assert(f.paper.desaturated)
            local glows,fillCount=0,0
            for _,o in ipairs(objects) do
                if o.parent==f.map.canvas and o.vertices and o:IsShown() then
                    if o.rgba[4]==0.46 then fillCount=fillCount+1 else glows=glows+1 end
                end
            end
            eq(fillCount,2);eq(glows,12,'three glow strips per exposed edge; no internal diagonal')
            eq(f.brightnessValue.text,'80%')
            local revision=j.revision
            f.brightness.scripts.OnValueChanged(f.brightness,0.35)
            eq(j.revision,revision,'dragging brightness does not retriangulate')
            eq(f.brightnessValue.text,'35%');eq(db.locationMapBrightness,0.35)
            eq(f.paper.tint[1],0.504*1.2*0.34,'map brightness does not dim the parchment')
            for _,o in ipairs(objects) do
                if o.textureID and type(o.textureID)=='number' then eq(o.tint[1],0.35)
                elseif o.parent==f.map.canvas and o.vertices then assert(not o.tint,'fill and glow are not dimmed') end
            end
            local reloaded=ns.CreateBestiaryJournal(db,function() return 42 end)
            eq(reloaded:GetLocationMapBrightness(),0.35)
            window:Hide();window:Open(42);eq(f.brightnessValue.text,'35%')
            j:SetLocationMapBrightness(-10);eq(j:GetLocationMapBrightness(),0.2)
            j:SetLocationMapBrightness(10);eq(j:GetLocationMapBrightness(),1)
            C_Map.GetMapArtLayers=function() return nil end
            window:Open(42)
            for _,o in ipairs(objects) do
                if o.parent==f.map.canvas and o.vertices then assert(not o:IsShown(),'no stale glow on missing map') end
            end
        ''')


if __name__=='__main__':
    unittest.main(verbosity=2)
