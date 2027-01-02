"""Atlas discoveries from live evidence and the private map icon picker."""
import unittest

from atlas_test_harness import ICON_MENU, new_atlas
from ui_test_harness import ROOT


class LeyLineTests(unittest.TestCase):
    def setUp(self):
        self.lua = new_atlas()
        self.lua.execute('''
            function GetTime() return now end
            C_Map.GetMapWorldSize=function() return 1000,2000 end
            C_UnitAuras={GetPlayerAuraBySpellID=function(id) assert(id==1259691);return buff end}
            Enum.TooltipDataType={Object=4}
            C_TooltipInfo={GetWorldCursor=function() return cursor end}
            TooltipDataProcessor={AddTooltipPostCall=function(kind,fn) assert(kind==4);hover=fn end}
            notices={};chat={};discoveries={}
            DEFAULT_CHAT_FRAME={AddMessage=function(_,message) chat[#chat+1]=message end}
            eventJournal.RecordEvent=function(_,message,details) notices[#notices+1]=details end
            ns.RecordFieldbookDiscovery=function(section,e)
                assert(section=='atlas');discoveries[#discoveries+1]=e.id
            end
            function loadAtlas()
                AzerothFieldbookAtlasDB=saved;shell=ns.CreateFieldbookShell()
                c=ns.InitializeAtlas(shell,eventJournal);j=c.journal
                observer=assert(c.leyLineObserver)
            end
            function event(...) observer.scripts.OnEvent(observer,...) end
            function aura(id) event('UNIT_AURA','player',{addedAuras={{spellId=id}}}) end
            function cast() event('UNIT_SPELLCAST_SUCCEEDED','player','cast',1259705) end
            loadAtlas()
        ''')

    def test_mouseover_and_proximity_never_discover_a_site(self):
        self.lua.execute('''
            discoveryChat=true
            cursor={type=4,id=460002,lines={{leftText='|cff00ffffLey Line|r'}}}
            if hover then hover(GameTooltip) end
            assert(not next(j.records) and not hover)
            TooltipDataProcessor=nil
            function GameTooltip:SetWorldCursor() end
            function hooksecurefunc(frame,key,fn)
                if frame==GameTooltip and key=='SetWorldCursor' then hover=fn end
            end
            loadAtlas()
            if hover then hover(GameTooltip) end
            assert(not next(j.records) and not hover)
            aura(1271952)
            cast();aura(1271952)
            assert(not next(j.records) and #notices==0 and #chat==0 and #discoveries==0)
        ''')

    def test_attunement_creates_one_editable_discovery_even_when_closed(self):
        self.lua.execute('''
            j.state.automaticMapping=false;j:SetLayer('leyline',false)
            discoveryChat=true;aura(1259691)
            local id=assert(next(j.records));local e=j:Get(id)
            assert(not c.main and not shell:GetFrame() and not next(j.entrances.records))
            assert(e.name=='Ley Line' and e.category=='leyline' and A.IsAutomatic(e))
            assert(j:List('leylines',101)[1].id==id and j:List('Ley Lines',101)[1].id==id)
            assert(e.mapID==101 and e.x==2500 and e.y==7500 and not e.explored)
            assert(e.provenance.source=='Attuned (approximate player position)')
            assert(notices[1].kind=='atlas-recorded' and notices[1].recordID==id and notices[1].automatic)
            assert(chat[1]:find('Ley Line |cff80d0ff[A]',1,true) and discoveries[1]==id)
            e.name='Blue rift';e.notes='Bring a friend';e.mapIcon='ruins';e.category='landmark'
            assert(j:Save(e,id));loadAtlas()
            px=.27;now=now+120;aura(1259691)
            assert(A.Count(j.records)==1 and #chat==1 and #discoveries==1 and #notices==1)
            e=j:Get(id);assert(e.x==2500 and e.notes=='Bring a friend' and e.mapIcon=='ruins' and e.leyLine)
            discoveryChat=false;px=.65;aura(1259691)
            mapID=102;aura(1259691)
            assert(A.Count(j.records)==3 and #chat==1 and #notices==3 and #discoveries==3)
        ''')

    def test_fresh_attunements_and_refreshes_within_40_yards_share_a_pin(self):
        self.lua.execute('''
            discoveryChat=true
            local fresh={spellId=1259691,duration=3600,expirationTime=now+3599.8}
            event('UNIT_AURA','player',{isFullUpdate=true,addedAuras={fresh}})
            assert(not next(j.records))
            event('UNIT_AURA','player',{addedAuras={{spellId=1271952},fresh}})
            local id=assert(next(j.records));local before=snapshot(j.records[id])
            assert(j:Get(id).provenance.source:find('Attuned',1,true))
            -- The map is 1000 by 2000 yards. 24 east and 32 north is exactly 40 yards.
            px=.274;py=.734;now=now+120;cast()
            buff={spellId=1259691,duration=3600,expirationTime=now+3600}
            event('UNIT_AURA','player',{updatedAuraInstanceIDs={5}})
            px=.21;py=.75;now=now+120;aura(1259691)
            assert(A.Count(j.records)==1 and before==snapshot(j.records[id]))
            assert(#chat==1 and #notices==1 and #discoveries==1)
            px=.25;py=.771;now=now+120;aura(1259691)
            assert(A.Count(j.records)==2 and #chat==2 and #notices==2 and #discoveries==2)
        ''')

    def test_cast_alone_old_auras_and_restricted_or_nonplayer_data_do_not_count(self):
        self.lua.execute('''
            cast()
            buff={spellId=1259691,duration=3600,expirationTime=now+3000}
            cast();event('UNIT_AURA','player',{updatedAuraInstanceIDs={5}})
            event('UNIT_AURA','player',{isFullUpdate=true,addedAuras={buff}})
            event('UNIT_AURA','player',{addedAuras={buff}})
            event('UNIT_AURA','target',{addedAuras={{spellId=1259691}}})
            event('UNIT_AURA',secret,{});event('UNIT_AURA','player',secret)
            event('UNIT_AURA','player',{addedAuras=secret})
            aura(secret);aura(1259705);aura(123)
            buff={spellId=1259691,duration=3600,expirationTime=secret}
            cast()
            buff.expirationTime=now+3600
            event('PLAYER_ENTERING_WORLD');event('UNIT_AURA','player',{updatedAuraInstanceIDs={5}})
            assert(not next(j.records))
            cast();assert(A.Count(j.records)==1)
            px=.75;now=now+120;cast()
            buff.expirationTime=now+3600
            event('UNIT_AURA','player',{updatedAuraInstanceIDs={5}})
            assert(A.Count(j.records)==2)
            now=now+120;px=.05;cast();now=now+4;buff.expirationTime=now+3600
            event('UNIT_AURA','player',{updatedAuraInstanceIDs={5}})
            assert(A.Count(j.records)==2)
        ''')

    def test_attunement_requires_valid_location_and_active_section(self):
        self.lua.execute('''
            ns.IsFieldbookSectionEnabled=function(id) return id~='atlas' end
            aura(1259691)
            ns.IsFieldbookSectionEnabled=nil;ns.InitializationBlocked=true;aura(1259691)
            ns.InitializationBlocked=nil;j.readOnly=true;aura(1259691);j.readOnly=false
            px=0;py=0;aura(1259691)
            assert(not next(j.records))
            px=.25;py=.75;aura(1259691)
            assert(A.Count(j.records)==1)
        ''')

    def test_existing_personal_places_are_respected_without_promoting_reports(self):
        self.lua.execute('''
            local id=j:Save(fixture('Ley Lines','other'))
            local before=snapshot(j.records[id]);aura(1259691)
            assert(A.Count(j.records)==1 and before==snapshot(j.records[id]))
            local report=fixture('Ley Line','leyline',101,6000,7500)
            report.provenance={kind='reported',source='Visitor'}
            local reportID=j:Save(report);px=.60;aura(1259691)
            assert(j:Get(reportID).provenance.kind=='reported' and A.Count(j.records)==3)
            shell:ShowSection('atlas');m=c.main;c:SetListFilter('leyline','automatic')
            local automatic=c:ListRows();assert(#automatic==1 and automatic[1].leyLine)
            assert(m.rows[1].icon.texture==A.category.leyline.icon and m.rows[1].name:GetText():find('[A]',1,true))
            c:Select(automatic[1].id);assert(m.details.text:GetText():find('approximate player position',1,true))
            c:SetListFilter(nil,'deliberate');assert(#c:ListRows()==2)
            c:SetListFilter('leyline','automatic');px=.82;aura(1259691)
            assert(m.rows[2].id and #c:ListRows()==2 and j.state.selected==automatic[1].id)
        ''')

    def test_world_coordinates_keep_nearby_attunements_together_without_map_dimensions(self):
        self.lua.execute('''
            C_Map.GetMapWorldSize=nil
            function CreateVector2D(x,y) return {x=x,y=y} end
            C_Map.GetWorldPosFromMapPos=function(id,p) return 7,{x=p.x*1000,y=p.y*2000} end
            C_Map.GetMapPosFromWorldPos=function(world,p,id) return id,{x=p.x/1000,y=p.y/2000} end
            aura(1259691);px=.285;aura(1259691)
            assert(A.Count(j.records)==1)
            px=.31;aura(1259691)
            assert(A.Count(j.records)==2)
        ''')

    def test_fallback_distance_and_deletion_without_map_dimensions(self):
        self.lua.execute('''
            C_Map.GetMapWorldSize=nil
            aura(1259691);local id=assert(next(j.records))
            px=.259;aura(1259691);assert(A.Count(j.records)==1)
            assert(j:Delete(id));aura(1259691)
            assert(A.Count(j.records)==1 and not j:Get(id))
            px=.36;aura(1259691);assert(A.Count(j.records)==2)
            A.MAX_RECORDS=2;px=.75;aura(1259691)
            assert(#notices==3 and #discoveries==3)
        ''')


class DiscoveryIconTests(unittest.TestCase):
    def setUp(self):
        self.lua = new_atlas(ui=True)
        for name in ('LedgerJournal.lua', 'LedgerIcons.lua', 'TreasureJournal.lua'):
            self.lua.execute((ROOT / name).read_text(encoding='utf-8'), 'AzerothFieldbook', self.lua.globals().ns)
        self.lua.execute(ICON_MENU)

    def test_create_edit_cancel_reload_and_restore_category_icon(self):
        self.lua.execute('''
            c:OpenEditor(nil,false,A.CurrentLocation());local p=c.editor
            p.name:SetText('My container');p.notes:SetText('Keep this draft')
            local list=icons()
            assert(list.Automatic.checked() and list['Generic Entrances'] and list['Treasure chest'])
            for _,category in ipairs(A.categories) do assert(list[category.label]) end
            for _,group in ipairs(ns.Ledger.mapIconGroups) do
                for _,item in ipairs(group[2]) do assert(list[group[1]][item[2]]) end
            end
            list.Windstone.choose()
            assert(not next(j.records) and p.iconButton:GetText():find('Windstone',1,true))
            click(p.category);click(p.categoryMenu.rows[1])
            assert(icons().Windstone.checked() and p.notes:GetText()=='Keep this draft')
            click(p.save)
            local id=j.state.selected;local e=ns.CreateAtlasJournal(saved):Get(id)
            assert(e.mapIcon=='windstone' and e.category=='cave' and e.name=='My container')
            assert(m.rows[1].icon.texture==5172975 and m.map.pins[1].icon.texture==5172975)
            j:SetLayer('cave',false);c:Refresh();assert(not m.map.pins[1]:IsShown())
            j:SetLayer('cave',true);c:OpenEditor(id,false);icons().Trades.Fishing.choose()
            click(p.back);assert(j:Get(id).mapIcon=='windstone')
            c:OpenEditor(id,false);local old=icons().Windstone
            icons().Automatic.choose();click(p.save)
            assert(not j:Get(id).mapIcon and m.rows[1].icon.texture==A.category.cave.icon)
            assert(m.map.pins[1].icon.texture==A.category.cave.icon)
            c:OpenEditor(nil,false);old.choose();assert(icons().Automatic.checked())
            c:OpenEditor(nil,true);assert(not p.iconButton:IsShown())
        ''')

    def test_route_icon_belongs_to_itinerary_and_private_keys_stay_out_of_reports(self):
        self.lua.execute('''
            local stop=fixture('Place','camp');stop.mapIcon='ruins';local a=j:Save(stop)
            local route=fixture('Route','route');route.mapIcon='fishing'
            route.stops={{recordID=a,name='Place'},{name='Finish',mapID=101,x=7700,y=8800}}
            local r=j:Save(route);c:Select(r)
            local n=0
            for _,pin in ipairs(m.map.pins) do
                if pin.selected==r and pin:IsShown() then
                    n=n+1;assert(pin.icon.texture==ns.Ledger.mapIcons.fishing[3])
                end
            end
            assert(n==2 and j:Get(a).mapIcon=='ruins')
            local draft={title='Test',region={kind='selection',name='Area'},records={[r]=true,[a]=true}}
            local report=assert(R.Build(j,draft,'Test'))
            assert(not snapshot(report):find('mapIcon',1,true))
            j.records[a].mapIcon='arbitrary/path';assert(not j:Get(a).mapIcon)
            c:Select(a)
            for _,pin in ipairs(m.map.pins) do
                if pin:IsShown() then assert(pin.icon.texture==A.category.camp.icon) end
            end
        ''')


if __name__ == '__main__':
    unittest.main()
