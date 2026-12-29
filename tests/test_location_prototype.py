"""Automatic live-test observations: <=40-yard proximity and a fixed 42-yard circle."""
import unittest
from test_observation_tracking import observation_client
from kill_test_harness import ROOT


def prototype_client():
    lua = observation_client()
    lua.execute(r'''
        item40Range=true;itemRange=false;interactRange=false
        mapCalls=0;loadRequests=0;borderX=.8
        C_Item={
            IsItemInRange=function(id,unit)
                if id==4945 then return item40Range end
                assert(id==18904);return itemRange
            end,
            RequestLoadItemDataByID=function(id)
                assert(id==4945 or id==18904);loadRequests=loadRequests+1
            end,
        }
        function CheckInteractDistance(unit,index) assert(index==4);return interactRange end
        C_Map.GetMapInfo=function(id)
            if id==13 then return {mapID=id,name='Continent',mapType=2,parentMapID=0} end
            if id==3737 then return {mapID=id,name='Small area',mapType=5,parentMapID=37} end
            if id==37 or id==38 then
                return {mapID=id,name=id==37 and 'Test zone' or 'Adjacent zone',mapType=3,parentMapID=13}
            end
        end
        C_Map.GetMapWorldSize=function(id)
            if id==13 then return 40000,30000 end
            return 4000,3000
        end
        C_Map.GetPlayerMapPosition=function(id,unit)
            assert(unit=='player')
            if id==13 then return {x=.1+px*.1,y=.1+py*.1} end
            return {x=px,y=py}
        end
        C_Map.GetMapInfoAtPosition=function(id,x,y)
            mapCalls=mapCalls+1
            if id==13 then x=(x-.1)/.1;y=(y-.1)/.1 end
            return C_Map.GetMapInfo(x>=borderX and 38 or 37)
        end
        units.target=mob(5)
        L=ns.CreatureLocations
        function captureTick() clock=clock+1;tick() end
        function check(force) return L.CheckObservation('target',units.target.guid,force) end
        function entry() return journal.entries[42] end
        function report()
            local lines={};L.ReportPrototype(function(s) lines[#lines+1]=s end,journal)
            return table.concat(lines,'\n')
        end
    ''')
    return lua


def zephras_client():
    lua=prototype_client()
    lua.execute('''
        mapID,mapName,px,py=2521,'Zephras Isle',.5828,.2677
        function IsInInstance() return false,'none' end
        local info=C_Map.GetMapInfo
        function C_Map.GetMapInfo(id)
            if id==2521 then return {mapID=id,name='Zephras Isle',mapType=3,parentMapID=947} end
            return info(id)
        end
        function C_Map.GetMapWorldSize() return 5562.5,3708.3 end
        function C_Map.GetMapInfoAtPosition() mapCalls=mapCalls+1;return nil end
    ''')
    return lua


class LocationPrototypeTests(unittest.TestCase):
    def test_default_requires_personal_discovery_then_allows_background_locations(self):
        for unit,event in (('target','PLAYER_TARGET_CHANGED'),('mouseover','UPDATE_MOUSEOVER_UNIT')):
            with self.subTest(unit=unit):
                lua=prototype_client()
                lua.globals().interaction=unit
                lua.globals().discover=event
                lua.execute('''
                    assert(not journal:GetNameplateDiscoveries())
                    units.nameplate1=units.target;units.target=nil
                    units.softenemy=units.nameplate1;units.softinteract=units.nameplate1
                    fire('NAME_PLATE_UNIT_ADDED','nameplate1');tick();captureTick()
                    assert(not entry() and mapCalls==0 and #journal:GetEventLog().entries==0)
                    assert(not journal:HasMappedGUID(units.nameplate1.guid))
                    local text=report()
                    assert(text:find('nameplate discoveries off',1,true))
                    assert(text:find('soft targets only map personally discovered creatures',1,true))
                    units[interaction]=units.nameplate1;fire(discover)
                    assert(entry().personalEncountered and observations())
                    assert(#journal:GetEventLog().entries==1 and journal:GetEventLog().entries[1].details.title=='New discovery!')
                    units[interaction]=nil;units.softenemy=nil;units.softinteract=nil
                    units.nameplate1=mob(6);units.nameplate1.guid='Creature-0-1-2-3-42-next'
                    px=.4;captureTick()
                    assert(observations().points[1+4000*10001+3000])
                    assert(entry().levelsByZone['Test zone'][6] and #journal:GetEventLog().entries==1)
                ''')

    def test_shared_page_is_not_a_personal_discovery_and_opt_in_is_nameplate_only(self):
        lua=prototype_client()
        lua.execute('''
            units.nameplate1=units.target;units.target=nil
            local shared=journal:Ensure(42,true,'Test creature')
            fire('NAME_PLATE_UNIT_ADDED','nameplate1');tick()
            assert(not shared.personalEncountered and not observations() and not shared.firstEncounteredAt)
            journal:SetNameplateDiscoveries(true)
            units.softenemy=units.nameplate1;fire('PLAYER_SOFT_ENEMY_CHANGED')
            assert(not shared.personalEncountered and not observations())
            captureTick()
            assert(shared.personalEncountered and observations() and #journal:GetEventLog().entries==1)
            assert(journal:GetEventLog().entries[1].details.title=='New discovery!')
            journal:SetNameplateDiscoveries(false)
            units.nameplate1.guid='Creature-0-1-2-3-43-other';px=.4;captureTick()
            assert(not journal.entries[43])
        ''')

    def test_debug_locations_shows_actual_passive_results_without_observing(self):
        lua=prototype_client()
        lua.execute('''
            units.target=nil
            ns.ShowDebugReport=function(text) copiedReport=text end
            GetCVar=function(key) if key=='nameplateShowEnemies' then return '1' end end
            local function snapshot()
                SlashCmdList.AZEROTHFIELDBOOK('debug locations')
                return copiedReport
            end
            local empty=snapshot()
            assert(empty:find('Nameplates: 0',1,true) and empty:find('softenemy: no unit',1,true))
            units.nameplate1=mob(5);units.nameplate1.name='Timber Wolf'
            fire('NAME_PLATE_UNIT_ADDED','nameplate1')
            assert(snapshot():find('nameplate1: Timber Wolf (#42) - WAITING: pending scan',1,true))
            assert(not entry())
            journal:Ensure(42,false,'Timber Wolf')
            units.softenemy=units.nameplate1
            fire('PLAYER_SOFT_ENEMY_CHANGED')
            units.softinteract=mob(6);units.softinteract.guid='GameObject-0-1-2-3-42-book'
            tick()
            local revision=journal.revision
            local calls=mapCalls
            local rangeCalls=0
            C_Item.IsItemInRange=function() rangeCalls=rangeCalls+1;return false end
            local text=snapshot()
            assert(text:find('nameplateShowEnemies=1',1,true))
            assert(text:find('softenemy: Timber Wolf (#42) - RECORDED: new point in Test zone',1,true))
            assert(text:find('via softenemy',1,true))
            assert(text:find('softinteract: SKIP: not a creature',1,true))
            assert(text:find('nameplate1: Timber Wolf (#42) - SKIP: already mapped this individual',1,true))
            assert(not text:find(units.softenemy.guid,1,true))
            assert(rangeCalls==0 and mapCalls==calls+25 and journal.revision==revision and journal.prototypeLocationStats.added==1)
            captureTick();text=snapshot()
            assert(text:find('earlier: RECORDED: new point in Test zone',1,true))
            assert(not AzerothFieldbookDB.nearbyChecks and not entry().nearbyChecks)
        ''')

    def test_passive_report_tracks_rejections_pauses_and_token_reuse(self):
        lua=prototype_client()
        lua.execute('''
            journal:SetNameplateDiscoveries(true)
            units.nameplate2=units.target;units.target=nil
            fire('NAME_PLATE_UNIT_ADDED','nameplate2')
            item40Range=false;itemRange=secret;tick()
            local text=report()
            assert(text:find('SKIP: no positive proximity check',1,true))
            assert(text:find('40 yd: out of range, 35 yd: secret',1,true))
            item40Range=true;px=.799;captureTick()
            local expected=L.CheckObservation('nameplate2',units.nameplate2.guid).reason
            assert(report():find('SKIP: '..expected,1,true) and not entry())
            L.SetPrototypeEnabled(false)
            assert(report():find('PAUSED: location recording off',1,true))
            L.SetPrototypeEnabled(true);px=.2;units.nameplate2.combat=true;captureTick()
            assert(report():find('SKIP: creature in combat',1,true))
            units.nameplate2.combat=false;captureTick()
            assert(report():find('SKIP: previously seen in combat',1,true))
            units.nameplate2.guid='Creature-0-1-2-3-43-reused';units.nameplate2.name='Bear'
            assert(report():find('Bear (#43) - WAITING: pending scan',1,true))
            units.nameplate2.guid=secret;units.nameplate2.name=secret
            assert(report():find('nameplate2: SKIP: identity unavailable or restricted',1,true))
            fire('NAME_PLATE_UNIT_REMOVED','nameplate2')
            assert(not journal.nearbyChecks.nameplate2 and not report():find('nameplate2:',1,true))
            assert(not next(journal.entries))
        ''')

    def test_passive_report_explains_eligibility_cooldown_and_movement(self):
        lua=prototype_client()
        lua.execute('''
            journal:SetNameplateDiscoveries(true)
            units.nameplate1=units.target;units.target=nil
            fire('NAME_PLATE_UNIT_ADDED','nameplate1')
            flying=true;tick()
            assert(report():find('Passive discovery excluded while flying',1,true))
            flying=false;units.nameplate1.controlled=true;captureTick()
            assert(report():find('UnitPlayerControlled',1,true) and not entry())
            units.nameplate1.controlled=false;captureTick()
            assert(report():find('nameplate1: Test creature (#42) - RECORDED:',1,true))
            units.softenemy=mob(5);units.softenemy.guid='Creature-0-1-2-3-42-second'
            fire('PLAYER_SOFT_ENEMY_CHANGED')
            assert(report():find('one-second capture cooldown',1,true))
            captureTick();assert(report():find('less than 10 yards',1,true))
            fire('PLAYER_LEAVING_WORLD')
            assert(not next(journal.nearbyChecks) and report():find('Nameplates: 0',1,true))
        ''')

    def test_soft_targets_map_without_nameplates_mouseover_or_target(self):
        for token,event in (('softenemy','PLAYER_SOFT_ENEMY_CHANGED'),
                            ('softinteract','PLAYER_SOFT_INTERACT_CHANGED')):
            with self.subTest(token=token):
                lua=prototype_client()
                lua.globals().token=token
                lua.globals().event=event
                lua.execute('''
                    units[token]=units.target;units.target=nil
                    journal:Ensure(42,false,'Test creature')
                    local writes=0
                    GetCVar=function() return '0' end
                    SetCVar=function() writes=writes+1 end
                    item40Range=false
                    fire(event,secret,secret);assert(not observations())
                    item40Range=true;captureTick()
                    assert(entry().personalEncountered and observations().points[1+2000*10001+3000])
                    assert(entry().levelsByZone['Test zone'][5] and journal:HasMappedGUID(units[token].guid))
                    px=.4;units.nameplate1=units[token]
                    fire('NAME_PLATE_UNIT_ADDED','nameplate1');captureTick()
                    assert(journal.prototypeLocationStats.added==1 and writes==0)
                    assert(not units.target and not units.mouseover)
                ''')

    def test_soft_target_changes_use_live_creatures_and_skip_ineligible_units(self):
        lua=prototype_client()
        lua.execute('''
            units.target=nil
            units.softinteract=mob(5)
            units.softinteract.guid='GameObject-0-1-2-3-42-book'
            fire('PLAYER_SOFT_INTERACT_CHANGED',secret,secret);assert(not entry())
            units.softenemy=mob(5);units.softenemy.guid=secret
            fire('PLAYER_SOFT_ENEMY_CHANGED');assert(not entry())
            units.softenemy=mob(5);flying=true
            fire('PLAYER_SOFT_ENEMY_CHANGED');assert(not entry())
            flying=false;units.softenemy.combat=true
            fire('PLAYER_SOFT_ENEMY_CHANGED');assert(not entry())
            units.softenemy.combat=false;captureTick();assert(not entry())
            units.softenemy.guid='Creature-0-1-2-3-42-new'
            fire('PLAYER_SOFT_ENEMY_CHANGED')
            assert(not entry(),'a new soft target cannot discover a creature')
            journal:Ensure(42,false,'Test creature');captureTick()
            assert(observations() and journal:HasMappedGUID(units.softenemy.guid))
            units.softenemy=nil;fire('PLAYER_SOFT_ENEMY_CHANGED');captureTick()
            assert(journal.prototypeLocationStats.added==1)
        ''')

    def test_existing_soft_enemy_is_detected_without_a_change_event(self):
        lua=prototype_client()
        lua.execute('''
            journal:Ensure(42,false,'Test creature')
            units.softenemy=units.target;units.target=nil
            tick()
            assert(observations() and journal:HasMappedGUID(units.softenemy.guid))
        ''')

    def test_mouseover_alone_can_discover_and_map_without_a_target(self):
        lua=prototype_client()
        lua.execute('''
            units.mouseover=units.target;units.target=nil
            fire('UPDATE_MOUSEOVER_UNIT')
            assert(entry().personalEncountered and entry().locations['Test zone'])
            assert(observations().points[1+2000*10001+3000])
            assert(entry().levelsByZone['Test zone'][5])
            px=.35;captureTick()
            assert(journal.prototypeLocationStats.added==1)
        ''')

    def test_nameplate_walk_into_range_creates_one_page_and_shares_sighting(self):
        lua=prototype_client()
        lua.execute('''
            journal:SetNameplateDiscoveries(true)
            units.nameplate1=units.target;units.target=nil
            local guid=units.nameplate1.guid
            item40Range=false
            fire('NAME_PLATE_UNIT_ADDED','nameplate1');tick()
            assert(not entry() and not next(journal:GetEventLog().entries))
            item40Range=true;px=.799;captureTick()
            assert(not entry(),'border failure cannot discover the creature')
            px=.2;captureTick()
            assert(entry().personalEncountered and entry().locations['Test zone'])
            assert(observations().points[1+2000*10001+3000])
            assert(entry().levelsByZone['Test zone'][5] and journal:HasMappedGUID(guid))
            assert(entry().sightings==1 and points()==0 and not next(entry().abilities))
            px=.4;captureTick()
            units.mouseover=units.nameplate1;fire('UPDATE_MOUSEOVER_UNIT')
            units.target=units.nameplate1;fire('PLAYER_TARGET_CHANGED')
            assert(entry().sightings==1 and journal.prototypeLocationStats.added==1)
            assert(#journal:GetEventLog().entries==1)
        ''')

    def test_nameplates_filter_unsafe_units_combat_and_recycled_tokens(self):
        lua=prototype_client()
        lua.execute('''
            journal:SetNameplateDiscoveries(true)
            units.target=nil;units.nameplate1=mob(5)
            local plate=units.nameplate1
            fire('NAME_PLATE_UNIT_ADDED',secret);fire('NAME_PLATE_UNIT_ADDED','focus')
            fire('NAME_PLATE_UNIT_ADDED','nameplate1')
            flying=true;tick();assert(not entry());flying=false
            taxi=true;captureTick();assert(not entry());taxi=false
            plate.controlled=true;captureTick();assert(not entry());plate.controlled=false
            plate.attackable=false;captureTick();assert(not entry());plate.attackable=true
            plate.dead=true;captureTick();assert(not entry());plate.dead=false
            local guid=plate.guid
            plate.guid=secret;captureTick();assert(not entry());plate.guid=guid
            plate.combat=secret;captureTick();assert(not entry())
            plate.combat=true;captureTick();assert(not entry() and journal:HasCombatSighting(guid))
            plate.combat=false;captureTick();assert(not entry())
            fire('NAME_PLATE_UNIT_REMOVED','nameplate1')
            plate.guid='Creature-0-1-2-3-42-new'
            captureTick();assert(not entry())
            fire('NAME_PLATE_UNIT_ADDED','nameplate1');tick()
            assert(entry() and journal:HasMappedGUID(plate.guid))
            journal:DeleteEntry(42);captureTick();assert(not entry(),'respect explicit deletion')
        ''')

    def test_failed_nameplate_does_not_promote_shared_entry_or_block_hover(self):
        lua=prototype_client()
        lua.execute('''
            journal:SetNameplateDiscoveries(true)
            units.nameplate1=units.target;units.target=nil
            local shared=journal:Ensure(42,true,'Test creature')
            assert(shared and not shared.personalEncountered)
            local inspected=false
            UnitCastingInfo=function(unit) if unit=='nameplate1' then inspected=true end end
            item40Range=false;fire('NAME_PLATE_UNIT_ADDED','nameplate1');tick()
            assert(not shared.personalEncountered and not observations() and not inspected)
            units.mouseover=mob(5);units.mouseover.guid='Creature-0-1-2-3-42-close'
            item40Range=true;fire('UPDATE_MOUSEOVER_UNIT')
            assert(shared.personalEncountered and observations() and journal:HasMappedGUID(units.mouseover.guid))
            assert(not journal:HasMappedGUID(units.nameplate1.guid))
        ''')

    def test_nameplate_can_fill_in_a_skull_level_without_a_second_map_point(self):
        lua=prototype_client()
        lua.execute('''
            journal:SetNameplateDiscoveries(true)
            units.nameplate1=mob(-1);units.target=nil
            fire('NAME_PLATE_UNIT_ADDED','nameplate1');tick()
            assert(entry() and not entry().levelsByZone and journal.prototypeLocationStats.added==1)
            px=.4;units.nameplate1.effective=50;captureTick()
            assert(entry().levelsByZone['Test zone'][50] and journal.prototypeLocationStats.added==1)
            journal:Reset();captureTick()
            assert(entry() and observations())
        ''')

    def test_nameplates_cancel_on_world_exit_and_skip_failed_or_paused_checks(self):
        lua=prototype_client()
        lua.execute('''
            journal:SetNameplateDiscoveries(true)
            units.nameplate2=units.target;units.target=nil
            fire('NAME_PLATE_UNIT_ADDED','nameplate2')
            L.SetPrototypeEnabled(false);tick();assert(not entry())
            L.SetPrototypeEnabled(true)
            ns.IsFieldbookSectionEnabled=function() return false end
            captureTick();assert(not entry())
            ns.IsFieldbookSectionEnabled=function() return true end
            local range=C_Item.IsItemInRange
            C_Item.IsItemInRange=function(id,unit)
                units[unit].guid='Creature-0-1-2-3-43-other'
                return true
            end
            captureTick();assert(not next(journal.entries))
            C_Item.IsItemInRange=range
            fire('PLAYER_LEAVING_WORLD');captureTick();assert(not next(journal.entries))
        ''')

    def test_nameplates_share_a_bounded_scan_and_do_not_starve_later_tokens(self):
        lua=prototype_client()
        lua.execute('''
            journal:SetNameplateDiscoveries(true)
            units.target=nil
            for i=1,10 do
                local token='nameplate'..i
                units[token]=mob(i);units[token].guid='Creature-0-1-2-3-'..(100+i)..'-spawn'
                fire('NAME_PLATE_UNIT_ADDED',token);fire('NAME_PLATE_UNIT_ADDED',token)
            end
            tick();assert(journal.prototypeLocationStats.added==4)
            tick();tick();assert(journal.prototypeLocationStats.added==10)
            for i=1,10 do assert(journal.entries[100+i].locations['Test zone']) end
            assert(mapCalls==25,'nearby checks share the map border result')
        ''')

    def test_zone_levels_require_qualified_observations_even_for_known_creatures(self):
        lua=prototype_client()
        lua.execute('''
            item40Range=false;units.target.effective=57
            fire('PLAYER_TARGET_CHANGED')
            assert(entry().levelMax==57 and not entry().levelsByZone)
            entry().locations['Test zone']=true
            entry().locations['Adjacent zone']=true
            item40Range=true;units.target.effective=17;captureTick()
            local levels=entry().levelsByZone
            assert(levels['Test zone'][17] and not levels['Test zone'][57])
            journal:SetEntryConfirmed(42,true)
            units.target.guid='Creature-0-1-2-3-42-second'
            units.target.effective=19;captureTick()
            assert(levels['Test zone'][19] and count(observations().points)==1)
            assert(entry().levelMin==17 and entry().levelMax==57 and points()==0)
            mapID=38;C_Map.GetMapInfoAtPosition=function() return C_Map.GetMapInfo(38) end
            units.target.effective=57;captureTick()
            assert(not levels['Adjacent zone'] and not levels['Test zone'][57],'Never follow the same spawn across zones')
            units.target.guid='Creature-0-1-2-3-42-third';captureTick()
            assert(levels['Adjacent zone'][57] and count(levels['Adjacent zone'])==1)
            assert(count(levels['Test zone'])==2)
            fire('ADDON_LOADED','AzerothFieldbook')
            assert(entry().levelsByZone['Adjacent zone'][57] and not entry().levelsByZone['Test zone'][57])
        ''')

    def test_mapped_skull_needs_fresh_checks_for_a_readable_level(self):
        lua=prototype_client()
        lua.execute('''
            units.target.effective=-1;fire('PLAYER_TARGET_CHANGED')
            assert(entry().locations['Test zone'] and not entry().levelsByZone)
            item40Range=false;units.target.effective=24;captureTick()
            assert(not entry().levelsByZone)
            item40Range=true;captureTick()
            assert(entry().levelsByZone['Test zone'][24] and journal.prototypeLocationStats.added==1)
            units.target.combat=true;units.target.effective=25;captureTick()
            units.target.combat=false;captureTick()
            assert(not entry().levelsByZone['Test zone'][25])
        ''')

    def test_stationary_capture_does_no_repeat_range_border_writes_or_sorting(self):
        lua=prototype_client()
        lua.execute('''
            local ranges,writes,trims=0,0,0
            local range,record,trim=C_Item.IsItemInRange,L.Record,L.TrimPoints
            C_Item.IsItemInRange=function(...) ranges=ranges+1;return range(...) end
            L.Record=function(...) writes=writes+1;return record(...) end
            L.TrimPoints=function(...) trims=trims+1;return trim(...) end
            units.mouseover=units.target;fire('PLAYER_TARGET_CHANGED')
            local initialRanges=ranges;assert(mapCalls==25 and writes==1 and trims==0)
            for i=1,100 do stamp=stamp+1;tick();fire('UPDATE_MOUSEOVER_UNIT') end
            assert(mapCalls==25 and ranges==initialRanges and writes==1 and trims==0)
            assert(observations().points[1+2000*10001+3000].seenAt==1790300000)
        ''')

    def test_movement_needs_ten_yards_and_one_second_and_rechecks_current_border(self):
        lua=prototype_client()
        lua.execute('''
            fire('PLAYER_TARGET_CHANGED');assert(mapCalls==25)
            units.target.guid='Creature-0-1-2-3-42-second'
            px=px+9/4000;captureTick();assert(mapCalls==25)
            px=px+3/4000;captureTick();assert(mapCalls==50)
            local count=0;for _ in pairs(observations().points) do count=count+1 end
            assert(count==2)
            units.target.guid='Creature-0-1-2-3-42-third'
            px=px+20/4000;fire('PLAYER_TARGET_CHANGED');tick()
            assert(mapCalls==50,'events cannot bypass the one-second limit')
            borderX=px+41/4000;captureTick()
            assert(mapCalls==75,'movement uses a fresh guard at the current position')
            count=0;for _ in pairs(observations().points) do count=count+1 end
            assert(count==2,'a formerly safe location cannot allow a new border point')
            borderX=.8;captureTick()
            count=0;for _ in pairs(observations().points) do count=count+1 end
            assert(count==3,'rejected positions remain eligible for a later retry')
        ''')

    def test_existing_point_and_zone_remain_silent(self):
        lua=prototype_client()
        lua.execute('''
            L.SetPrototypeEnabled(false);fire('PLAYER_TARGET_CHANGED')
            entry().locations['Test zone']=true
            AzerothFieldbookDB.bestiary.points.credits[42].zones['Test zone']=true
            L.Record(entry(),{mapID=37,name='Test zone',
                point={x=2000,y=3000,seenAt=stamp-100,approximate=false}},'observations')
            journal:SetCreatureAnnouncement(true);messages={};L.SetPrototypeEnabled(true)
            captureTick()
            assert(#messages==0,'saved locations stay silent')
            assert(not journal.prototypeLocationStats,'existing point is not refreshed to force feedback')
            for i=1,10 do tick() end
            assert(#messages==0 and mapCalls==25)
        ''')

    def test_click_adds_entry_then_first_qualified_location_announces_once(self):
        lua=prototype_client()
        lua.execute('''
            journal:SetCreatureAnnouncement(true)
            item40Range=false;fire('PLAYER_TARGET_CHANGED')
            assert(entry() and entry().personalEncountered and not next(entry().locations))
            assert(not observations() and #messages==1)
            messages={};item40Range=true;borderX=px+41/4000;captureTick()
            assert(not next(entry().locations) and #messages==0)
            borderX=.8;clock=clock+1;captureTick()
            assert(entry().locations['Test zone'] and observations() and #messages==1)
            assert(messages[1]:find('[New Location Observed]',1,true))
            assert(messages[1]:find('Test zone',1,true) and points()==0)
            units.target.guid='Creature-0-1-2-3-42-second'
            stamp=stamp+1;px=.25;captureTick();captureTick()
            assert(#messages==1,'additional points and refreshes in this zone stay silent')
            fire('ADDON_LOADED','AzerothFieldbook');captureTick();assert(#messages==1)
            mapID=38
            units.target.guid='Creature-0-1-2-3-42-neighbour'
            C_Map.GetMapInfoAtPosition=function() return C_Map.GetMapInfo(38) end
            captureTick()
            assert(entry().locations['Adjacent zone'] and observations(38) and #messages==2)
            assert(messages[2]:find('[New Location Observed]',1,true))
        ''')

    def test_new_point_in_saved_zone_stays_silent(self):
        lua=prototype_client()
        lua.execute('''
            L.SetPrototypeEnabled(false);fire('PLAYER_TARGET_CHANGED')
            entry().locations['Test zone']=true
            AzerothFieldbookDB.bestiary.points.credits[42].zones['Test zone']=true
            L.Record(entry(),{mapID=37,name='Test zone',
                point={x=1000,y=1000,seenAt=stamp,approximate=false}},'observations')
            journal:SetCreatureAnnouncement(true);messages={};L.SetPrototypeEnabled(true)
            captureTick();assert(#messages==0,'saved locations stay silent')
            assert(observations().points[1+2000*10001+3000] and points()==0)
            stamp=stamp+1;captureTick();captureTick();fire('PLAYER_TARGET_CHANGED')
            assert(#messages==0,'timestamp refreshes and retargeting do not announce')
            for i=1,10 do
                units.target.guid='Creature-0-1-2-3-42-'..i
                px=.2+i*.003;stamp=stamp+1;captureTick()
            end
            assert(#messages==0,'movement must not spam notices')
            local count=0;for _ in pairs(observations().points) do count=count+1 end
            assert(count==12,'all new points still record despite silent notices')
            units.target.guid='Creature-0-1-2-3-43-other';fire('PLAYER_TARGET_CHANGED')
            assert(#messages==1,'another creature combines its entry and location notice')
            assert(messages[1]:find('Test zone',1,true))
        ''')

    def test_first_qualified_location_announces_even_with_unknown_level(self):
        for level in ('5','-1'):
            with self.subTest(level=level):
                lua=prototype_client();lua.execute('units.target.effective='+level)
                lua.execute('''
                    journal:SetCreatureAnnouncement(true);fire('PLAYER_TARGET_CHANGED');captureTick()
                    local notices=0
                    for _,message in ipairs(messages) do
                        if message:find('[New Location Observed]',1,true) then notices=notices+1 end
                    end
                    assert(notices==0 and #messages==1 and messages[1]:find('Test zone',1,true))
                    assert(entry().locations['Test zone'] and observations() and points()==0)
                ''')

    def test_location_notice_respects_chat_preference_and_is_logged_without_replay(self):
        lua=prototype_client()
        lua.execute('''
            item40Range=false;fire('PLAYER_TARGET_CHANGED');journal:SetEntryConfirmed(42,true)
            entry().lockedBasic={locations={}}
            messages={};journal:SetCreatureAnnouncement(false);item40Range=true;captureTick()
            assert(entry().lockedBasic.locations['Test zone'] and #messages==0)
            local log=journal:GetEventLog().entries
            assert(log[#log].details.title=='New Location Observed' and log[#log].details.location=='Test zone')
            journal:SetCreatureAnnouncement(true);captureTick();assert(#messages==0)
        ''')

    def test_range_turning_positive_at_death_adds_only_a_kill_point(self):
        lua=prototype_client()
        lua.execute('''
            item40Range=false;fire('PLAYER_TARGET_CHANGED')
            assert(entry() and not next(entry().locations))
            item40Range=true;units.target.combat=true;units.target.dead=true
            local guid=units.target.guid;fire('PARTY_KILL',UnitGUID('player'),guid)
            fire('UNIT_DIED',guid);captureTick();fire('PLAYER_TARGET_CHANGED')
            assert(entry().kills==1 and points()==1)
            assert(count(entry().killLocations[37].points)==1)
            assert(not next(entry().locations) and not observations() and not entry().levelsByZone)
        ''')

    def test_enabled_by_default_real_target_and_mouseover_events_record_without_commands(self):
        lua=prototype_client()
        lua.execute('''
            assert(L.prototypeEnabled)
            fire('PLAYER_TARGET_CHANGED')
            assert(entry().locations['Test zone'] and observations().points[1+2000*10001+3000])
            assert(not observations().points[1+2000*10001+3000].approximate)
            assert(not entry().killLocations and entry().kills==0 and points()==0)
            units.mouseover=mob(5);units.mouseover.guid='Creature-0-1-2-3-42-second'
            units.target=nil;px=.25
            fire('UPDATE_MOUSEOVER_UNIT');captureTick()
            assert(observations().points[1+2500*10001+3000])
            assert(not next(entry().subzones or {}),'guard does not prove the creature subzone')
            publicTree(AzerothFieldbookDB)
        ''')

    def test_40_yard_check_covers_the_35_to_40_band_and_no_range_rejects_before_map_queries(self):
        lua=prototype_client()
        lua.execute('''
            assert(item40Range and not itemRange and not interactRange)
            assert(check().allowed and check().range.yards==40 and loadRequests==2)
            item40Range=false
            mapCalls=0;fire('PLAYER_TARGET_CHANGED')
            assert(not observations() and not next(entry().locations))
            assert(mapCalls==0,'no map queries when proximity is not established')
            assert(check().reason=='no positive proximity check' and loadRequests==2)
            item40Range=true;fire('PLAYER_TARGET_CHANGED');captureTick();assert(observations())
        ''')

    def test_shorter_positive_fallbacks_keep_the_full_42_yard_guard(self):
        lua=prototype_client()
        lua.execute('''
            borderX=px+41/4000
            for _,mode in ipairs({'40','35','28'}) do
                item40Range=mode=='40';itemRange=mode=='35';interactRange=mode=='28'
                local r=check(true)
                assert(not r.allowed and r.border.guardYards==42)
                assert(r.reason=='another zone within border guard')
            end
            borderX=.8;item40Range=secret;itemRange=true;interactRange=false
            assert(check(true).allowed,'a known shorter positive check proves <=40 yards')
            itemRange=nil;assert(not check().allowed)
            interactRange=true;assert(check().allowed and check().range.yards==28)
        ''')

    def test_circle_samples_include_centre_inner_rings_and_diagonals_without_exceeding_42(self):
        lua=prototype_client()
        lua.execute('''
            local r=check(true);assert(r.allowed and #r.border.rows==25 and mapCalls==25)
            local rings={[0]=0,[14]=0,[28]=0,[42]=0}
            for _,row in ipairs(r.border.rows) do
                local distance=math.sqrt(row.dx*row.dx+row.dy*row.dy)
                assert(distance<=42+.000001,'no square corners beyond the requested radius')
                local radius=math.floor(distance+.5);assert(rings[radius])
                rings[radius]=rings[radius]+1
            end
            assert(rings[0]==1 and rings[14]==8 and rings[28]==8 and rings[42]==8)
            C_Map.GetMapInfoAtPosition=function(id,x,y)
                return C_Map.GetMapInfo(x>px+31/4000 and y>py+31/3000 and 38 or 37)
            end
            assert(check(true).allowed,'diagonal region outside 42 yards must not reject')
            C_Map.GetMapInfoAtPosition=function(id,x,y)
                return C_Map.GetMapInfo(x>px+29/4000 and y>py+29/3000 and 38 or 37)
            end
            assert(not check(true).allowed,'diagonal region within the guard must reject')
        ''')

    def test_every_sample_must_agree_intermediate_border_and_nil_are_not_inferred(self):
        for foreign in (True, False):
            with self.subTest(foreign=foreign):
                lua=prototype_client()
                value='C_Map.GetMapInfo(38)' if foreign else 'nil'
                lua.execute('''
                    C_Map.GetMapInfoAtPosition=function(id,x,y)
                        mapCalls=mapCalls+1
                        if math.abs(x-px-14/4000)<.000001 and math.abs(y-py)<.000001 then
                            return '''+value+'''
                        end
                        return C_Map.GetMapInfo(37)
                    end
                    local r=check(true)
                    assert(not r.allowed and mapCalls==25,'no retries or additional probes')
                    fire('PLAYER_TARGET_CHANGED');assert(not observations())
                ''')

    def test_north_gap_still_rejects_even_when_surrounding_points_would_agree(self):
        lua=prototype_client()
        lua.execute('''
            C_Map.GetMapInfoAtPosition=function(id,x,y)
                mapCalls=mapCalls+1
                local north=(py-y)*3000
                if north>41 and north<43 then return nil end
                return C_Map.GetMapInfo(37)
            end
            local r=check(true)
            assert(not r.allowed and r.border.counts.unknown==1 and mapCalls==25)
            fire('PLAYER_TARGET_CHANGED');assert(not observations())
            assert(report():find('position lookup returned nil',1,true))
        ''')

    def test_missing_secret_error_and_malformed_lookups_cannot_write_or_expose_payloads(self):
        for body in ('return nil', 'return secret', "error('private payload')",
                     'return {mapID=secret}', 'return {mapID=999}', 'return C_Map.GetMapInfo(13)'):
            with self.subTest(body=body):
                lua=prototype_client()
                lua.execute('C_Map.GetMapInfoAtPosition=function(id,x,y) '+body+' end')
                lua.execute('''
                    fire('PLAYER_TARGET_CHANGED')
                    assert(not observations() and not next(entry().locations))
                    assert(not check(true).allowed and not report():find('private payload',1,true))
                    publicTree(AzerothFieldbookDB)
                ''')

    def test_secret_error_and_unknown_range_results_never_establish_proximity(self):
        lua=prototype_client()
        lua.execute('''
            item40Range=secret;itemRange=nil;interactRange=secret
            assert(not check().allowed)
            C_Item.IsItemInRange=function() error('private range payload') end
            CheckInteractDistance=nil
            assert(not check().allowed and loadRequests==2)
            local text=report()
            assert(text:find('API error',1,true) and not text:find('private range payload',1,true))
        ''')

    def test_zephras_nil_lookups_record_only_in_range_and_supply_atlas_levels(self):
        lua=zephras_client()
        for module in ('AtlasJournal.lua','AtlasReferences.lua'):
            lua.execute((ROOT/module).read_text(encoding='utf-8'),'AzerothFieldbook',lua.globals().ns)
        lua.execute('''
            local atlas=ns.CreateAtlasReferences(journal)
            item40Range=false
            local text=report()
            assert(text:find('target: SKIP: no positive proximity check',1,true))
            assert(text:find('Samples: 0 current zone; 0 other zone; 25 unavailable',1,true))
            fire('PLAYER_TARGET_CHANGED')
            assert(entry() and not observations(2521) and not atlas:ObservedLevelRange(2521))
            item40Range=true;mapCalls=0;captureTick()
            assert(mapCalls==25 and entry().locations[mapName] and observations(2521).points[1+5828*10001+2677])
            assert(not entry().killLocations and points()==0)
            local low,high,chart=atlas:ObservedLevelRange(2521,true)
            assert(low==5 and high==5 and chart.members[5][1]==42)
            assert(report():find('Zephras Isle fallback',1,true))
            mapName='Different zone';assert(not check().allowed,'live zone changed while stationary')
            mapName='Zephras Isle';units.target.combat=true;assert(not check(true).allowed)
        ''')

    def test_zephras_fallback_rejects_partial_bad_or_unconfirmed_results(self):
        lua=zephras_client()
        lua.execute('''
            local empty=C_Map.GetMapInfoAtPosition
            for _,value in ipairs({C_Map.GetMapInfo(2521),C_Map.GetMapInfo(38),secret,false,{mapID=secret}}) do
                C_Map.GetMapInfoAtPosition=function(_,x,y)
                    if x==px and y==py then return value end
                end
                assert(not check(true).allowed,'one non-nil result must block the fallback')
            end
            C_Map.GetMapInfoAtPosition=function() error('no data') end
            assert(not check(true).allowed)
            C_Map.GetMapInfoAtPosition=nil;assert(not check(true).allowed)
            C_Map.GetMapInfoAtPosition=empty
            px=.001;assert(not check(true).allowed,'outside map')
            px=.5828;mapName=secret;assert(not check(true).allowed)
            mapName='Zephras Isle';mapID=37
            local info=C_Map.GetMapInfo
            C_Map.GetMapInfo=function(id)
                local m=info(id);m.name=mapName;return m
            end
            assert(not check(true).allowed,'matching names alone cannot qualify another map')
            C_Map.GetMapInfo=info
            mapID=2521;function IsInInstance() return true end
            assert(not check(true).allowed)
        ''')

    def test_uniform_wetlands_lookup_records_locked_squirrel_in_loch_modan(self):
        lua=prototype_client()
        lua.execute((ROOT/'SharingReport.lua').read_text(encoding='utf-8'), 'AzerothFieldbook', lua.globals().ns)
        lua.execute('''
            ns.InstallSharingRecords(journal)
            units.target.name='Squirrel';units.target.effective=1
            function UnitCreatureType() return 'Critter' end
            L.SetPrototypeEnabled(false);fire('PLAYER_TARGET_CHANGED')
            assert(entry().autoLocked and entry().lockedBasic.name=='Squirrel')
            L.SetPrototypeEnabled(true)
            mapID=1432;mapName='Loch Modan';px=.3039;py=.1220
            C_Map.GetMapInfo=function(id)
                return {mapID=id,name=id==1432 and 'Loch Modan' or 'Wetlands',mapType=3,parentMapID=13}
            end
            C_Map.GetMapWorldSize=function() return 2758.3,1839.6 end
            C_Map.GetMapInfoAtPosition=function() return C_Map.GetMapInfo(1437) end
            fire('PLAYER_TARGET_CHANGED')
            assert(entry().locations['Loch Modan'] and entry().lockedBasic.locations['Loch Modan'])
            assert(observations(1432).points[1+3039*10001+1220])
            assert(not entry().locations.Wetlands and not observations(1437))
            local r=check(true)
            assert(r.allowed and r.border.counts.different==25 and r.border.centre.zoneID==1437)
        ''')

    def test_overlap_requires_live_zone_confirmation_even_while_stationary(self):
        lua=prototype_client()
        lua.execute('''
            C_Map.GetMapInfoAtPosition=function() return C_Map.GetMapInfo(38) end
            assert(check().allowed)
            for _,value in ipairs({'Adjacent zone',secret,''}) do
                GetRealZoneText=function() return value end
                assert(not check().allowed)
            end
            GetRealZoneText=nil;assert(not check().allowed)
        ''')

    def test_two_different_foreign_zones_never_qualify_as_an_overlap(self):
        lua=prototype_client()
        lua.execute('''
            local info=C_Map.GetMapInfo
            C_Map.GetMapInfo=function(id)
                if id==39 then return {mapID=id,name='Third zone',mapType=3,parentMapID=13} end
                return info(id)
            end
            C_Map.GetMapInfoAtPosition=function(id,x,y) return C_Map.GetMapInfo(x>px and 39 or 38) end
            local r=check(true);assert(not r.allowed and r.border.counts.different==25)
        ''')

    def test_off_map_dimensions_positions_and_instances_reject(self):
        for setup in ("px=.005", "C_Map.GetMapWorldSize=nil",
                      "C_Map.GetMapWorldSize=function() return secret,3000 end",
                      "px=secret", "px=0;py=0", "function IsInInstance() return true end",
                      "C_Map.GetMapInfo=function(id) return {mapID=id,name='Dungeon',mapType=4} end"):
            with self.subTest(setup=setup):
                lua=prototype_client();lua.execute(setup)
                lua.execute('assert(not check(true).allowed)')

    def test_near_border_rejects_and_moving_inland_does_not_reuse_cache(self):
        lua=prototype_client()
        lua.execute('''
            borderX=px+41/4000
            assert(not check().allowed)
            fire('PLAYER_TARGET_CHANGED');assert(not observations())
            px=px-.02;fire('PLAYER_TARGET_CHANGED');captureTick()
            assert(observations() and entry().locations['Test zone'])
        ''')

    def test_child_maps_normalize_and_continent_uses_its_own_yard_scale(self):
        lua=prototype_client()
        lua.execute('''
            mapID=3737;mapName='Small area'
            local r=check(true);assert(r.allowed and r.border.zone.mapID==37 and r.border.query.mapID==37)
            L.SetPrototypeLookup('continent')
            r=check(true);assert(r.allowed and r.border.query.mapID==13)
            borderX=px+41/4000
            assert(not check(true).allowed)
            L.SetPrototypeLookup('zone');assert(not check(true).allowed)
        ''')

    def test_stationary_cache_expires_and_report_forces_fresh_25_checks(self):
        lua=prototype_client()
        lua.execute('''
            assert(check().allowed and mapCalls==25)
            assert(check().allowed and mapCalls==25)
            borderX=px+.005
            assert(check().allowed and mapCalls==25)
            assert(not check(true).allowed and mapCalls==50)
            borderX=.8;clock=1
            assert(check().allowed and mapCalls==75)
            report();assert(mapCalls==100,'report only samples the fixed guard')
        ''')

    def test_dead_secret_or_swapped_creature_identity_cannot_supply_observation(self):
        lua=prototype_client()
        lua.execute('''
            units.target.dead=true;assert(not check(true).allowed)
            units.target.dead=false
            local original=C_Item.IsItemInRange
            C_Item.IsItemInRange=function(...)
                units.target=mob(5);units.target.guid='Creature-0-1-2-3-42-swapped'
                return original(...)
            end
            assert(not check(true).allowed)
            assert(not L.CheckObservation(secret,'Creature-0-1-2-3-42-test',true).allowed)
        ''')

    def test_locked_entry_location_snapshot_updates_without_changing_other_facts(self):
        lua=prototype_client()
        lua.execute('''
            L.SetPrototypeEnabled(false);fire('PLAYER_TARGET_CHANGED');journal:SetEntryConfirmed(42,true)
            entry().lockedBasic={levelMin=5,locations={}}
            L.SetPrototypeEnabled(true);fire('PLAYER_TARGET_CHANGED')
            assert(entry().confirmed and entry().lockedBasic.locations['Test zone'])
            assert(observations() and entry().levelMin==5 and entry().kills==0)
        ''')

    def test_optional_report_is_read_only_and_pause_resume_commands_retain_points(self):
        lua=prototype_client()
        lua.execute('''
            ns.ShowDebugReport=function(s) copiedReport=s end
            SlashCmdList.AZEROTHFIELDBOOK('debug locations')
            assert(copiedReport:find('recording on (default)',1,true) and not entry())
            fire('PLAYER_TARGET_CHANGED');assert(observations())
            SlashCmdList.AZEROTHFIELDBOOK('debug locations off');px=.3;fire('PLAYER_TARGET_CHANGED')
            assert(not observations().points[1+3000*10001+3000])
            SlashCmdList.AZEROTHFIELDBOOK('debug locations on');fire('PLAYER_TARGET_CHANGED');captureTick()
            assert(not observations().points[1+3000*10001+3000],'pausing must not forget a mapped individual')
            units.target.guid='Creature-0-1-2-3-42-second';captureTick()
            assert(observations().points[1+3000*10001+3000])
            SlashCmdList.AZEROTHFIELDBOOK('debug locations continent');assert(L.prototypeLookup=='continent')
            SlashCmdList.AZEROTHFIELDBOOK('debug locations zone');assert(L.prototypeLookup=='zone')
        ''')

    def test_player_only_report_needs_no_creature_and_does_not_record(self):
        lua=prototype_client()
        lua.execute('''
            units.target=nil;units.mouseover=nil
            local text=report()
            assert(text:find('Player-only border check: PASS:',1,true))
            assert(text:find('Guard: 42-yard radius',1,true) and mapCalls==25)
            assert(not entry() and L.prototypeEnabled)
        ''')

    def test_kill_points_are_independent_of_observation_proximity_and_border_checks(self):
        for setup in ('item40Range=false;itemRange=false;interactRange=false', 'borderX=px+41/4000'):
            with self.subTest(setup=setup):
                lua=prototype_client();lua.execute(setup)
                lua.execute('''
                    fire('PLAYER_TARGET_CHANGED');assert(not observations())
                    units.target.combat=true
                    local guid=units.target.guid;fire('PARTY_KILL',UnitGUID('player'),guid)
                    units.target.dead=true;fire('UNIT_DIED',guid);captureTick()
                    assert(entry().kills==1 and points()==1 and entry().killLocations[37].points[1+4000*10001+5000])
                    assert(not next(entry().locations) and not next(entry().subzones or {}))
                    assert(not observations())
                ''')

    def test_existing_entry_added_points_have_counters_without_stationary_refreshes(self):
        lua=prototype_client()
        lua.execute('''
            L.SetPrototypeEnabled(false);fire('PLAYER_TARGET_CHANGED');entry().locations['Test zone']=true
            L.Record(entry(),{mapID=37,name='Test zone',point={x=1000,y=1000,seenAt=stamp,approximate=false}},'observations')
            L.SetPrototypeEnabled(true);fire('PLAYER_TARGET_CHANGED');captureTick();captureTick()
            assert(journal.prototypeLocationStats.added==1 and journal.prototypeLocationStats.refreshed==0)
            local text=report()
            assert(text:find('1 points added; 0 points refreshed',1,true))
            assert(text:find('Saved observer points for this creature on player map: 2',1,true))
            stamp=stamp+1;captureTick();captureTick()
            assert(journal.prototypeLocationStats.added==1 and journal.prototypeLocationStats.refreshed==0)
            assert(not AzerothFieldbookDB.prototypeLocationStats and not entry().prototypeLocationStats)
        ''')

    def test_full_map_capacity_does_not_report_unsaved_point_as_written(self):
        lua=prototype_client()
        lua.execute('''
            L.SetPrototypeEnabled(false);fire('PLAYER_TARGET_CHANGED')
            for i=1,64 do
                L.Record(entry(),{mapID=1000+i,name='Other map',point={x=1,y=1,seenAt=stamp,approximate=false}},'observations')
            end
            L.SetPrototypeEnabled(true);fire('PLAYER_TARGET_CHANGED')
            assert(not observations() and not journal.prototypeLocationStats)
            assert(report():find('0 points added; 0 points refreshed',1,true))
        ''')


if __name__ == '__main__':
    unittest.main()
