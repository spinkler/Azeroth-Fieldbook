"""GatherMate2 API boundary, independent map layer and per-sample confirmation."""
import unittest

from test_gathering import client
from test_addon_settings import settings_client
from test_account_sections import account
from test_fieldbook_backups import client as backup_client, reload_client
from test_world_map_layers import MENU


SOURCE = r'''
    -- Only the two supported databases may be read. No raw SavedVariables,
    -- visibility filters or GM2 modifying methods are available to the importer.
    local herb,mine='Herb Gathering','Mining'
    function packed(x,y) return x*1000000+y*100 end
    function key(x,y) return 1+x*10001+y end
    herbs={[37]={[packed(2000,3000)]=402,[packed(2020,3000)]=402,[packed(7000,8000)]=401},
           [38]={[packed(2000,3000)]=402}}
    mines={[37]={[packed(2000,3000)]=201}}
    local names={[herb]={[401]='Peacebloom',[402]='Silverleaf'},[mine]={[201]='Copper Vein'}}
    GatherMate2={HBD={GetAllMapIDs=function() return {37,38,39} end},
        nodeIDs={[herb]={Silverleaf=402,['Stunted Silverleaf']=402,Peacebloom=401},
                 [mine]={['Copper Vein']=201,['Poor Copper Vein']=201}}}
    function GatherMate2:GetNodesForZone(map,db,all)
        assert(all and (db==herb or db==mine))
        return pairs((db==herb and herbs or mines)[map] or {})
    end
    function GatherMate2:GetNameForNode(db,id) return names[db][id] end
    function GatherMate2:GetIDForNode(db,name) return self.nodeIDs[db][name] end
    function GatherMate2:DecodeLoc(n)
        return math.floor(n/1000000)/10000,math.floor((n%1000000)/100)/10000
    end
    C_Map=C_Map or {}
    C_Map.GetMapInfo=function(id) if id~=39 then return {name='Zone '..id,mapID=id} end end
    C_Map.GetMapWorldSize=function() return 4000,3000 end
    function begin(g)
        local before=#objects
        g:StartPreview()
        assert(g.busy)
        if #objects>before then worker=objects[#objects] end
    end
    function finishScan(g)
        local ticks=0
        while g.busy do
            assert(worker:IsShown() and ticks<500)
            worker.scripts.OnUpdate(worker,0.016);ticks=ticks+1
        end
        return ticks
    end
    function preview(g)
        begin(g);finishScan(g);assert(g.preview,g:Message());return g.preview
    end
    function loadOverlay(g) preview(g);g:Import() end
'''


class GatherMate2Tests(unittest.TestCase):
    def setup_client(self, ui=False):
        lua=client(ui=ui)
        lua.execute(SOURCE)
        lua.execute('g=journal.gatherMate2')
        return lua

    def test_detached_preview_no_discoveries_and_persistence_without_source(self):
        lua=self.setup_client()
        lua.execute('''
            local announcements=0
            ns.RecordFieldbookDiscovery=function() announcements=announcements+1 end
            journal.onDiscovery=ns.RecordFieldbookDiscovery
            assert(not saved.gatherMate2 and not next(saved.entries))
            local p=preview(g)
            assert(p.herb==4 and p.mineral==1 and p.skipped==0)
            assert(not saved.gatherMate2 and journal.revision==0)
            g:Cancel();g:Import();assert(not saved.gatherMate2)
            loadOverlay(g)
            assert(g.count==5 and #journal:List()==0 and saved.referenceSerial==0)
            assert(announcements==0 and positionReads==0)
            assert(not journal:ShowNodesOn('worldMap') and not journal:ShowNodesOn('minimap'))
            assert(g:ShowOn('worldMap') and g:ShowOn('minimap'))
            herbs[37]={};GatherMate2=nil
            local again=ns.CreateGatheringJournal(saved).gatherMate2
            assert(not again:CanPreview() and again.count==5)
            local nodes={};again:AppendNodes(nodes,37)
            assert(#nodes==4 and nodes[1].imported and not nodes[1].point.seenAt)
            assert(not next(saved.entries))
            gather('Poor Copper Vein','ore',2575)
            local e=entry('mineral:poor copper vein')
            assert(e.completed==1 and not entry('mineral:copper vein') and g.count==4)
            assert(mines[37][packed(2000,3000)]==201,'source database untouched')
            g:Clear()
            assert(not saved.gatherMate2 and g.count==0 and count(e.locations[37].points)==1)
        ''')

    def test_world_events_retire_one_nearest_marker_only(self):
        lua=self.setup_client()
        lua.execute('''
            loadOverlay(g)
            hover('Silverleaf');discover();clickNode()
            skillError('Out of range')
            assert(entry() and entry().interactions==0 and not journal:HasPositionsOnMap(entry().id,37))
            assert(g.count==5)
            sent('Silverleaf','fail');fire('UNIT_SPELLCAST_FAILED','player','fail',2366)
            assert(g.count==5)
            px=0.2018;sent('Silverleaf','real');start('real')
            local p=saved.gatherMate2.herb[402].maps[37]
            assert(g.count==4 and p[key(2000,3000)] and p[key(2020,3000)]==false)
            assert(points()[key(2018,3000)] and not points()[key(2020,3000)])
            fire('UNIT_SPELLCAST_INTERRUPTED','player','real',2366)
            assert(entry().completed==0 and entry().interactions==1)
            gather('Silverleaf','repeat')
            assert(g.count==4 and p[key(2000,3000)],'repeat does not walk adjacent imports')
            px=0.2;hover('Stunted Silverleaf');clickNode();skillError()
            assert(entry('herb:stunted silverleaf').completed==0 and g.count==3)
            assert(saved.gatherMate2.herb[402].maps[38][key(2000,3000)])
            assert(saved.gatherMate2.mineral[201].maps[37][key(2000,3000)])
            mapID=38;sent('Silverleaf','instant');finish('instant')
            assert(g.count==2 and count(points(nil,38))==1)
            local q=preview(g)
            assert(q.known==5 and q.herb+q.mineral==0)
            herbs[37][packed(6500,1000)]=401
            loadOverlay(g)
            assert(g.count==3 and not saved.gatherMate2.herb[402].maps[37][key(2020,3000)])
        ''')

    def test_filtered_import_existing_points_invalid_input_and_missing_positions(self):
        lua=self.setup_client()
        lua.execute('''
            px=0.1975;gather('Silverleaf','edge') -- exactly ten yards
            local old=entry()
            herbs[37][-1]=401;herbs[37][packed(5000,7000)]=9000
            herbs[39]={[packed(1000,4000)]=402}
            herbs[37][packed(307,6000)]=401
            g.selected.mineral=false
            local q=preview(g)
            assert(q.retired==1 and q.herb==5 and q.mineral==0 and q.skipped==3)
            g:Import()
            assert(g.count==4 and not next(saved.gatherMate2.mineral))
            assert(saved.gatherMate2.herb[401].maps[37][key(307,6000)])
            assert(entry()==old and old.interactions==1 and count(points())==1)
            px=0.699;py=0.8;gather('Other','other')
            gather('Peacebloom','wrong',2575)
            px=0.6974;gather('Peacebloom','outside')
            C_Map.GetPlayerMapPosition=function() return nil end
            gather('Peacebloom','blind')
            assert(g.count==4)
            local reloaded=ns.CreateGatheringJournal(saved)
            assert(reloaded.gatherMate2.count==4)
            assert(reloaded:DeleteEntry(old.id))
            assert(preview(reloaded.gatherMate2).herb==0,'tombstone survives loss of personal history')
        ''')

    def test_sliced_preview_cancel_concurrent_interaction_and_source_error(self):
        lua=self.setup_client()
        lua.execute('''
            loadOverlay(g)
            local original=saved.gatherMate2
            for i=1,4500 do herbs[37][packed(i,500)]=401 end
            begin(g);worker.scripts.OnUpdate(worker,0.1)
            assert(g.busy and g.count==5 and original==saved.gatherMate2)
            g:Cancel();assert(not g.busy and not worker:IsShown())
            begin(g);assert(finishScan(g)>2 and g.preview.herb==4500)
            gather('Silverleaf','race')
            assert(not g.preview and g.count==4)
            g:Import();assert(saved.gatherMate2==original and g.count==4)
            local decode=GatherMate2.DecodeLoc
            GatherMate2.DecodeLoc=function() error('unavailable') end
            begin(g);finishScan(g)
            assert(not g.preview and saved.gatherMate2==original and g.count==4)
            GatherMate2.DecodeLoc=decode
            loadOverlay(g);assert(g.count==4504)
            assert(not saved.gatherMate2.herb[402].maps[37][key(2000,3000)])
        ''')

    def test_ambiguous_distances_localized_variants_and_missing_map_size(self):
        lua=self.setup_client()
        lua.execute('''
            GatherMate2.nodeIDs['Herb Gathering']['Silberblatt']=402
            loadOverlay(g);GatherMate2=nil
            px=0.201;gather('Silberblatt','tie')
            assert(g.count==5,'do not guess between two equally close markers')
            px=0.202;gather('Silberblatt','second')
            assert(g.count==4 and entry('herb:silberblatt').interactions==2)
            C_Map.GetMapWorldSize=nil;mapID=38
            px=0.2001;gather('Silverleaf','unknown')
            assert(g.count==4,'unknown distance cannot retire a nearby marker')
            px=0.2;gather('Silverleaf','exact')
            assert(g.count==3)
        ''')

    def test_large_preview_does_not_compare_every_point_with_every_sample(self):
        lua=self.setup_client()
        lua.execute('''
            herbs[37]={}
            for i=1,10000 do herbs[37][packed(i-1,(i*341)%10000)]=402 end
            for i=1,256 do
                journal:RecordInteraction('herb','Silverleaf',{mapID=37,name='Zone',
                    point={x=i*31,y=i*31,seenAt=i}},'Zone',i)
            end
            begin(g)
            assert(finishScan(g)<100)
            assert(g.preview.herb==10001 and g.preview.retired==59)
            g:Import()
            assert(count(points())==256 and entry().interactions==256)
            assert(g.count==9943)
            assert(ns.CreateGatheringJournal(saved).gatherMate2.count==g.count)
        ''')

    def test_pins_filters_priority_tooltips_and_reuse(self):
        lua=self.setup_client(ui=True)
        lua.execute(MENU)
        lua.execute('''
            WorldMapFrame=CreateFrame('Frame');canvas=CreateFrame('Frame',nil,WorldMapFrame)
            canvas:SetSize(1000,600)
            function WorldMapFrame:GetCanvas() return canvas end
            function WorldMapFrame:GetMapID() return 37 end
            Minimap=CreateFrame('Frame');Minimap:SetSize(200,200)
            C_Minimap={GetViewRadius=function() return 100 end}
            local pins=gathering.mapPins
            loadOverlay(g);pins:Refresh()
            assert(#pins.worldPins==4 and #pins.miniPins==3)
            local world,mini=pins.worldPins[1],pins.miniPins[1]
            local lines={}
            function GameTooltip:AddLine(text) table.insert(lines,text) end
            world.scripts.OnEnter(world)
            assert(lines[1]:find('GatherMate2') and lines[2]:find('Unconfirmed'))
            assert(world.imported and world:GetWidth()==9 and mini.imported)
            assert(world.border:IsShown() and world.texture.vertexColor[1]<0.1)
            local icons=true
            function ns.UseWorldMapGatheringIcons() return icons end
            function world.texture:SetDesaturated(v) self.desaturated=v end
            pins:Refresh()
            assert(world.texture.desaturated and world.texture.vertexColor[1]<1 and mini:GetWidth()==16)
            assert(mini.texture.texture:find('MinimapRings.png',1,true) and mini.texture.texCoord[1]==0.5)
            assert(mini:GetFrameLevel()==Minimap:GetFrameLevel() and not mini:IsMouseEnabled())
            ns.RegisterWorldMapLayer('Points',function() return false end,function() end)
            modifier(nil,root);assert(entries.GatherMate2.selected() and not entries.Nodes.selected())
            entries.GatherMate2.toggle();nextFrame()
            assert(not world:IsShown() and mini:IsShown() and g:ShowOn('minimap'))
            journal:SetShowNodesOn('worldMap',true)
            journal:SetShowNodesOn('minimap',true)
            gather('Silverleaf','live');pins:Refresh()
            assert(not world.imported and not world.texture.desaturated and world.texture.vertexColor[1]==1)
            assert(not mini.imported and mini:GetWidth()==16 and mini.texture.texCoord[1]==0)
            eq(mini:GetFrameLevel(),Minimap:GetFrameLevel())
            assert(mini.texture.subLevel>pins.miniPins[2].texture.subLevel)
            eq(pins.miniPins[2].alpha,mini.alpha)
            entries.GatherMate2.toggle();nextFrame()
            assert(not world.imported and pins.worldPins[2].imported and pins.visibleCount==4)
            pins:SetDrawerSelection({['herb:silverleaf']=true},37)
            assert(pins.visibleCount==1 and pins.miniPins[2].imported)
            pins:SetDrawerSelection(nil)
            icons=false
            for i=1,1000 do herbs[37][packed(1900+i%200,3000+math.floor(i/200))]=401 end
            loadOverlay(g);pins:Refresh()
            assert(#pins.worldPins==512 and #pins.miniPins==128)
            assert(not world.imported and not mini.imported and world:GetWidth()==6)
            local kinds={}
            for i=2,4 do
                local p=pins.worldPins[i]
                assert(p.imported and p:GetFrameLevel()<world:GetFrameLevel())
                kinds[p.node.entry.name]=true
            end
            assert(kinds.Peacebloom and kinds.Silverleaf and kinds['Copper Vein'])
            g:Clear();pins:Refresh()
            assert(pins.visibleCount==1 and not pins.miniPins[2]:IsShown())
        ''')

    def test_compendium_switches_follow_pending_pins_and_map_filters_without_source(self):
        lua=self.setup_client(ui=True)
        lua.execute(MENU)
        lua.execute('''
            ns.CreateGatheringMapPins(journal)
            shell:ShowSection('gathering')
            local page=gathering.frame
            local world,mini=page.gatherMate2Options.worldMap,page.gatherMate2Options.minimap
            assert(not world:IsShown() and not mini:IsShown())
            g.selected.herb=false
            preview(g)
            assert(not world:IsShown() and not mini:IsShown())
            g:Import();GatherMate2=nil
            assert(not next(journal.entries) and g.count==1)
            for key,box in pairs(page.gatherMate2Options) do
                local personal=page.mapOptions[key]
                assert(box:IsVisible() and box:GetChecked() and not personal:GetChecked())
                assert(box.point[2]==personal.point[2])
                assert(-personal.point[3]>=-page.saveNote.point[3]+page.saveNote:GetHeight())
                assert(-box.point[3]>=-personal.point[3]+personal:GetHeight())
                assert(-box.point[3]+box:GetHeight()<=714)
            end
            eq(world.label:GetText(),'Show GatherMate2 nodes on world map')
            eq(mini.label:GetText(),'Show GatherMate2 nodes on minimap')
            modifier(nil,root)
            world:SetChecked(false);world.scripts.OnClick(world)
            assert(not entries.GatherMate2.selected() and mini:GetChecked())
            mini:SetChecked(false);mini.scripts.OnClick(mini)
            assert(world:IsShown() and mini:IsShown() and not g:ShowOn('minimap'))
            entries.GatherMate2.toggle();nextFrame()
            assert(world:GetChecked() and not mini:GetChecked())
            assert(not journal:ShowNodesOn('worldMap') and not journal:ShowNodesOn('minimap'))
            gather('Silverleaf','herb')
            page.scripts.OnUpdate(page,0.25)
            page.locations.scripts.OnClick()
            local overlay=gathering.locations:GetFrame()
            overlay.scripts.OnShow(overlay)
            g:Refresh()
            assert(not world:IsShown() and not mini:IsShown() and not page.mapOptions.worldMap:IsShown())
            page.locations.scripts.OnClick()
            assert(world:IsShown() and mini:IsShown() and page.mapOptions.worldMap:IsShown())
            gather('Copper Vein','last',2575)
            assert(g.count==0 and not world:IsShown() and not mini:IsShown())
            assert(page.mapOptions.worldMap:IsShown() and page.mapOptions.minimap:IsShown())
        ''')

    def test_settings_views_selection_and_removal_confirmation(self):
        lua=settings_client()
        lua.execute('''
            data=openPage('Data');book=openBookOptions();book.tabs.Data.scripts.OnClick()
            g=shell.gatherMate2
            assert(not data.gmPreview:IsEnabled() and not book.gmImport:IsEnabled())
        ''')
        lua.execute(SOURCE)
        lua.execute('''
            data:RefreshValues()
            click(data.gmHerbs,false)
            assert(not book.gmHerbs:GetChecked() and book.gmMining:GetChecked())
            book.gmPreview.scripts.OnClick()
            worker=objects[#objects];finishScan(g)
            assert(data.gmImport:IsEnabled() and g.count==0 and g.preview.mineral==1)
            data.gmImport.scripts.OnClick()
            assert(g.count==1 and book.gmMini:GetChecked() and data.gmWorld:GetChecked())
            shell:ShowSection('gathering')
            local switches=shell.sections.gathering.frame.gatherMate2Options
            assert(switches.minimap:GetChecked() and switches.worldMap:GetChecked())
            click(book.gmMini,false);assert(not data.gmMini:GetChecked())
            assert(not switches.minimap:GetChecked() and switches.worldMap:GetChecked())
            click(switches.worldMap,false)
            assert(not book.gmWorld:GetChecked() and not data.gmWorld:GetChecked())
            click(data.gmWorld,true);assert(switches.worldMap:GetChecked())
            click(switches.minimap,true)
            assert(book.gmMini:GetChecked() and data.gmMini:GetChecked())
            function StaticPopup_Show(id) popup=StaticPopupDialogs[id] end
            data.gmClear.scripts.OnClick();assert(g.count==1 and popup)
            popup.OnAccept()
            assert(g.count==0 and not book.gmClear:IsEnabled())
            assert(not switches.minimap:IsShown() and not switches.worldMap:IsShown())
            click(data.gmMining,false);assert(not data.gmPreview:IsEnabled())
            click(book.gmHerbs,true);assert(data.gmPreview:IsEnabled())
            ns.SetFieldbookSectionEnabled('gathering',false)
            assert(not data.gmPreview:IsEnabled())
            ns.SetFieldbookSectionEnabled('gathering',true)
            assert(data.gmPreview:IsEnabled())
        ''')

    def test_account_merge_preserves_local_overlay_and_explicit_retirements(self):
        lua=self.setup_client()
        account(lua)
        lua.execute('''
            loadOverlay(g)
            local dest=ns.SelectSectionStorage('gathering',saved)
            assert(dest.gatherMate2~=saved.gatherMate2)
            local b={};local second=ns.CreateGatheringJournal(b)
            loadOverlay(second.gatherMate2)
            second:RecordInteraction('herb','Silverleaf',{mapID=37,name='Test',
                point={x=2000,y=3000,seenAt=10}},'Test',10)
            second:DeleteEntry('herb:silverleaf')
            scope(2);local both=ns.SelectSectionStorage('gathering',b)
            local shared=ns.CreateGatheringJournal(both)
            assert(shared.gatherMate2.count==4 and not next(shared.entries))
            shared.gatherMate2:Clear()
            scope(2);assert(not ns.SelectSectionStorage('gathering',b).gatherMate2)
            scope(2,false);assert(ns.SelectSectionStorage('gathering',b)==b and b.gatherMate2)
            assert(ns.CreateGatheringJournal(saved).gatherMate2.count==5)
        ''')

    def test_whole_backup_roundtrip_and_malformed_overlay(self):
        lua=backup_client(account=True)
        lua.execute(SOURCE)
        lua.execute('''
            local j=journals(true).gathering
            loadOverlay(j.gatherMate2)
            j:RecordInteraction('mineral','Copper Vein',{mapID=37,name='Zone',
                point={x=2000,y=3000,seenAt=10}},'Zone',10)
            local snapshot=assert(B.Decode(assert(B.Capture())))
            assert(B.CanRestore(snapshot))
            local overlay=snapshot.stores.AzerothFieldbookAccountDB.sections.gathering.gatherMate2
            assert(overlay.mineral[201].maps[37][key(2000,3000)]==false)
            overlay.herb[401].maps[37][0]=true
            assert(not B.CanRestore(snapshot))
        ''')
        fresh=reload_client(lua)
        fresh.execute('''
            local j=journals(true).gathering
            assert(j.gatherMate2.count==4 and not j.gatherMate2:CanPreview())
            assert(j.entries['mineral:copper vein'].interactions==1)
            local bad={gatherMate2={version=42}}
            local readonly=ns.CreateGatheringJournal(bad).gatherMate2
            readonly:Clear();assert(not readonly:Enabled() and bad.gatherMate2.version==42)
        ''')


if __name__ == '__main__':
    unittest.main()
