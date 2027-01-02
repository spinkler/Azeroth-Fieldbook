"""Treasure Journal controls and historical pins outside the book."""
import unittest

from test_world_map_layers import MENU
from atlas_test_harness import ICON_MENU
from treasure_test_harness import new_treasure


class TreasureMapPinsTests(unittest.TestCase):
    def setUp(self):
        self.lua = new_treasure(ui=True)
        self.lua.execute('''
            WorldMapFrame=CreateFrame('Frame');canvas=CreateFrame('Frame',nil,WorldMapFrame)
            canvas:SetSize(1000,600);shownMap=101
            function WorldMapFrame:GetCanvas() return canvas end
            function WorldMapFrame:GetMapID() return shownMap end
            Minimap=CreateFrame('Frame');Minimap:SetSize(200,200)
            C_Map.GetMapWorldSize=function() return 4000,3000 end
            C_Minimap={GetViewRadius=function() return 100 end}
            pins=c.mapPins
            function tick() pins.frame.scripts.OnUpdate(pins.frame,0.1) end
            function toggle(view,on)
                local check=m.mapOptions[view]
                check:SetChecked(on);click(check)
            end
        ''')

    def test_manual_icon_is_private_to_the_kind_and_updates_catalogue_and_both_maps(self):
        self.lua.execute(ICON_MENU)
        self.lua.execute('''
            c:Manual();local p=c.panels.manual
            assert(p.iconButton:IsVisible() and icons(p).Automatic.checked())
            p.name:SetText('My find');click(p.current);icons(p).Windstone.choose()
            assert(not next(j.kinds) and icons(p).Windstone.checked())
            click(p.save);flush();local e=j:Get(c.state.selected)
            assert(e.mapIcon=='windstone' and ns.CreateTreasureJournal(saved):Get(e.id).mapIcon=='windstone')
            assert(not snapshot(assert(R.Build(j,e.id))):find('mapIcon',1,true))
            local before=snapshot(saved.encounters)
            toggle('worldMap',true)
            local function check(texture)
                flush();tick()
                eq(m.rows[1].icon.texture,texture);eq(m.icon.texture,texture)
                eq(m.map.pins[1].icon.texture,texture);eq(pins.worldPins[1].texture.texture,texture)
            end
            check(5172975)
            c:Notes();local notes=c.panels.notes
            assert(icons(notes).Windstone.checked());icons(notes)['Ley Line'].choose()
            assert(e.mapIcon=='windstone');click(notes.save);check(236219)
            assert(not j:Annotate(e.id,{mapIcon='bad/path'}) and e.mapIcon=='leyline')
            c:Notes();icons(notes).Automatic.choose();click(notes.save);check(T.WORLD_ICON)
            assert(e.mapIcon==nil and snapshot(saved.encounters)==before)
            c:Manual();assert(not p.iconButton:IsShown())
            click(p.kind);choices['New provisional kind'].choose()
            assert(p.iconButton:IsShown() and icons(p).Automatic.checked())
        ''')

    def test_automatic_windstone_icon_and_grouped_selection(self):
        self.lua.execute('''
            local chest,first=record('Other chest')
            loot={lootrow(255663,1,'GameObject-0-1-2-3-616907-ABC')}
            fire('LOOT_READY');fire('LOOT_OPENED',false,false);flush()
            local v=j.encounters[t.active.id]
            c.state.allZone=true;c:Select(v.kindID);c:Encounter(v.id)
            eq(m.icon.texture,5172975);eq(m.map.pins[1].icon.texture,5172975)
            assert(#m.map.pins[1].group==2)
            c:Encounter(first.id);eq(m.map.pins[1].icon.texture,T.WORLD_ICON)
        ''')

    def test_controls_are_independent_persistent_and_available_without_a_selection(self):
        self.lua.execute('''
            local world,mini=m.mapOptions.worldMap,m.mapOptions.minimap
            eq(mini.label:GetText(),'Show treasure on minimap')
            assert(world:IsVisible() and mini:IsVisible() and not world:GetChecked() and not mini:GetChecked())
            assert(-m.list.point[3]+m.list:GetHeight()<-world.point[3])
            assert(-world.point[3]+world:GetHeight()<-mini.point[3])
            assert(-mini.point[3]+mini:GetHeight()<-m.manual.point[3])
            click(m.map.expandButton);m.mapArea.scripts.OnUpdate(m.mapArea,.25)
            assert(world:IsVisible() and mini:IsVisible())
            click(m.expand);m.notesOverlay.scripts.OnUpdate(m.notesOverlay,.2)
            assert(world:IsVisible() and mini:IsVisible())
            record();tick();eq(#pins.worldPins,0);eq(#pins.miniPins,0)
            local before=snapshot(saved.encounters)
            toggle('minimap',true)
            assert(pins.miniPins[1]:IsVisible() and #pins.worldPins==0)
            local savedAgain=ns.CreateTreasureJournal(saved)
            assert(savedAgain:ShowNodesOn('minimap') and not savedAgain:ShowNodesOn('worldMap'))
            toggle('worldMap',true);toggle('minimap',false)
            assert(pins.worldPins[1]:IsVisible() and not pins.miniPins[1]:IsShown())
            local after=ns.CreateTreasureJournal(saved)
            assert(not after:ShowNodesOn('minimap') and after:ShowNodesOn('worldMap'))
            eq(snapshot(saved.encounters),before)
            local future={schema=999,minimap=true}
            local readonly=ns.CreateTreasureJournal(future)
            readonly:SetShowNodesOn('worldMap',true)
            assert(readonly.readOnly and not future.worldMap and not readonly:ShowNodesOn('minimap'))
        ''')

    def test_historical_locations_only_while_closed_and_live_edits_invalidate_the_cache(self):
        self.lua.execute('''
            local e,first=record('Hidden chest')
            px=.255;record('Open here',nil,'portable','opened')
            px=.26;record('Carried here',nil,'portable','carried')
            assert(j:Record(e.id,nil,{context='world',location={mapID=101},facts={},capture='missing'}))
            local _,acquired=record('Found box',nil,'portable','acquired')
            m.search:SetText('No match');c:Select(e.id)
            shell:Hide();assert(not shell:GetFrame():IsVisible())
            local scans=0;local markers=j.Markers
            function j:Markers(...) scans=scans+1;return markers(self,...) end
            j:SetShowNodesOn('worldMap',true);j:SetShowNodesOn('minimap',true)
            px=.25;tick();eq(#pins.miniPins,2);eq(#pins.worldPins,2)
            local ring=pins.miniPins[1]
            eq(ring.markerKind,'treasure');eq(ring.alpha,0.65)
            eq(ring:GetFrameLevel(),Minimap:GetFrameLevel());assert(not ring:IsMouseEnabled())
            eq(ring.node.encounter.id,first.id)
            assert(math.abs(pins.miniPins[2].point[4]-40)<0.001)
            for i=1,12 do tick() end
            eq(scans,1,'Static positions should be shared across both views')
            local function worldAt(id)
                for _,p in ipairs(pins.worldPins) do if p.node and p.node.encounter.id==id then return p end end
            end
            local chest,box=worldAt(first.id),worldAt(acquired.id)
            eq(chest.texture.texture,T.WORLD_ICON);eq(box.texture.texture,T.ICON)
            eq(chest.point[4],250);eq(chest.point[5],-450)
            box.scripts.OnEnter(box)
            assert(GameTooltip.lines[1].text:find('Acquisition') and GameTooltip.lines[3].text:find('availability unknown'))
            function ns.GetMinimapNodeOpacity() return 0.25 end
            px=.26;tick();eq(ring.node.encounter.id,acquired.id);eq(ring.alpha,0.25)
            local edit=T.Copy(acquired);edit.location.x=8000
            assert(j:EditEncounter(acquired.id,edit));tick()
            assert(not pins.miniPins[2]:IsShown() and not GameTooltip:IsShown())
            eq(worldAt(acquired.id).point[4],800)
            assert(j:Remove(first.id,true));tick()
            assert(not ring:IsShown() and not ring.node and not worldAt(first.id))
            shownMap=102;tick();assert(not pins.worldPins[1]:IsShown())
            shownMap=101;mapID=102;tick()
            assert(pins.worldPins[1]:IsShown() and not ring:IsShown())
        ''')

    def test_repeat_finds_share_one_ring_and_keep_individual_history(self):
        self.lua.execute('''
            local e,first=record('Old chest')
            now=now+20;local newer,last=record('New chest')
            toggle('worldMap',true);toggle('minimap',true)
            eq(#pins.worldPins,1);eq(#pins.miniPins,1)
            local p=pins.worldPins[1]
            eq(p.node.count,2);eq(p.node.encounter.id,last.id)
            p.scripts.OnEnter(p);eq(GameTooltip:GetText(),'New chest')
            assert(GameTooltip.lines[3].text:find('2 recorded finds'))
            eq(#j:Markers(nil,mapID,true),2)
            assert(j:Remove(last.id,true));tick()
            eq(p.node.count,1);eq(p.node.encounter.id,first.id)
        ''')

    def test_world_map_filter_syncs_without_changing_minimap(self):
        self.lua.execute(MENU)
        self.lua.execute('''
            ns.RegisterWorldMapLayer('Nodes',function() return false end,function() end)
            modifier(nil,root);record();toggle('minimap',true)
            local option=entries.Treasure
            assert(option.selectionIgnored and not option.selected())
            option.toggle();assert(option.selected() and #pins.worldPins==0)
            nextFrame()
            assert(m.mapOptions.worldMap:GetChecked() and pins.worldPins[1]:IsVisible())
            assert(not entries.Nodes.selected() and j:ShowNodesOn('minimap'))
            toggle('worldMap',false)
            assert(not option.selected() and not pins.worldPins[1]:IsShown() and pins.miniPins[1]:IsVisible())
        ''')


if __name__ == '__main__':
    unittest.main()
