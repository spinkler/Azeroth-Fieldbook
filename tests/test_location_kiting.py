"""Keep one moving NPC from drawing its pursuit route on the Observations map."""
import unittest

from kill_test_harness import ROOT
from test_location_prototype import prototype_client


ROUTES = ('straight', 'curved', 'across border')


def simulate_kite(route, *, start_in_combat=True, pursue_in_combat=True, return_home=False):
    """Follow one in-range NPC for 600 yards and optionally back after it evades."""
    lua = prototype_client()
    lua.execute((ROOT / 'LocationGeometry.lua').read_text(encoding='utf-8'),
                'AzerothFieldbook', lua.globals().ns)
    return lua.execute('''
        local route, startInCombat, pursueInCombat, returnHome = ...
        if route=='across border' then borderX=.275 end
        units.player={combat=startInCombat}
        units.target.combat=startInCombat
        local guid=UnitGUID('target')
        fire('PLAYER_TARGET_CHANGED')
        assert(entry() and entry().personalEncountered, 'combat must still allow discovery')
        local initial=observations() and count(observations().points) or 0
        local homeKey=1+2000*10001+3000
        local original=observations() and observations().points[homeKey]
        local originalTime=original and original.seenAt
        units.player.combat,units.target.combat=pursueInCombat,pursueInCombat
        local function step(i)
            local east=1.2*i
            px=.2+east/4000
            if route=='curved' then py=.3+12*math.sin(east/40)/3000 end
            if route=='across border' then
                mapID=px>=borderX and 38 or 37
                mapName=C_Map.GetMapInfo(mapID).name
            end
            stamp=1790300000+math.floor(clock+.2)
            assert(UnitGUID('target')==guid and item40Range and not UnitIsDead('target'))
            tick()
        end
        for i=1,500 do step(i) end
        if returnHome then
            units.target.combat=false;units.player.combat=false
            step(500) -- Still in range at the turn, before any movement home.
            for i=499,0,-1 do step(i) end
            captureTick() -- Remain targeted at the spawn after the return.
            assert(mapID==37 and px==.2 and py==.3)
        end
        if original then
            assert(observations(37).points[homeKey]==original and original.seenAt==originalTime,
                   'a legitimate pre-combat observation was replaced or refreshed')
        end
        local total,triangles,lo,hi=0,0,math.huge,-math.huge
        for _,map in pairs(entry().observationLocations or {}) do
            local points,faces=ns.LocationGeometry.Build(map)
            total=total+#points;triangles=triangles+#faces
            for _,p in pairs(points) do
                lo=math.min(lo,p.u*map.width);hi=math.max(hi,p.u*map.width)
            end
        end
        local span=total>0 and math.floor(hi-lo+.5) or 0
        return initial,total,span,triangles,count(entry().locations)
    ''', route, start_in_combat, pursue_in_combat, return_home)


class LocationKitingTests(unittest.TestCase):
    def test_600_yard_kite(self):
        for route in ROUTES:
            with self.subTest(route=route):
                self.assertEqual(simulate_kite(route), (0, 0, 0, 0, 0))

    def test_combat_drop_and_full_return_never_map_a_kited_individual(self):
        for route in ROUTES:
            with self.subTest(route=route):
                self.assertEqual(simulate_kite(route, return_home=True), (0, 0, 0, 0, 0))

    def test_combat_drop_and_full_return_preserve_a_valid_home_point(self):
        for route in ROUTES:
            with self.subTest(route=route):
                self.assertEqual(simulate_kite(route, start_in_combat=False, return_home=True),
                                 (1, 1, 0, 0, 1))

    def test_600_yards_after_peaceful_sighting_preserves_only_the_start(self):
        for route in ROUTES:
            for combat in (True, False):
                with self.subTest(route=route, combat=combat):
                    self.assertEqual(simulate_kite(route, start_in_combat=False,
                                                   pursue_in_combat=combat),
                                     (1, 1, 0, 0, 1))

    def test_unreadable_combat_is_retryable_and_player_combat_does_not_block_mapping(self):
        for state in ('nil', 'secret', '0', 'error', 'missing'):
            with self.subTest(state=state):
                lua = prototype_client()
                lua.execute('''
                    local normal=UnitAffectingCombat
                    local state=...
                    if state=='missing' then UnitAffectingCombat=nil
                    elseif state=='error' then UnitAffectingCombat=function() error('private value') end
                    else units.target.combat=({secret=secret,['0']=0})[state] end
                    fire('PLAYER_TARGET_CHANGED')
                    assert(entry() and entry().sightings==1 and not next(entry().locations))
                    assert(not observations() and mapCalls==0 and loadRequests==0)
                    local text=report()
                    assert(text:find('target: SKIP: creature combat state unavailable',1,true))
                    assert(not text:find('private value',1,true))
                    UnitAffectingCombat=normal
                    units.target.combat=false;units.player={combat=true}
                    captureTick()
                    assert(count(observations().points)==1 and entry().sightings==1)
                    assert(report():find('target: SKIP: already mapped this individual',1,true))
                    publicTree(AzerothFieldbookDB)
                ''', state)

    def test_combat_beginning_during_border_checks_rejects_the_sample(self):
        lua = prototype_client()
        lua.execute('''
            local lookup=C_Map.GetMapInfoAtPosition
            C_Map.GetMapInfoAtPosition=function(...)
                units.target.combat=true
                return lookup(...)
            end
            fire('PLAYER_TARGET_CHANGED')
            assert(mapCalls==25 and not observations() and not next(entry().locations))
            C_Map.GetMapInfoAtPosition=lookup;units.target.combat=false;captureTick()
            assert(not observations() and not next(entry().locations) and mapCalls==25)
        ''')

    def test_returning_target_cannot_suppress_a_new_individual_or_change_locked_locations(self):
        lua = prototype_client()
        lua.execute('''
            units.target.combat=true;fire('PLAYER_TARGET_CHANGED')
            assert(report():find('target: SKIP: creature in combat',1,true))
            journal:SetEntryConfirmed(42,true)
            entry().lockedBasic={locations={}}
            local returning=units.target
            units.target=nil;fire('PLAYER_TARGET_CHANGED')
            returning.combat=false;units.mouseover=returning;px=.35
            fire('UPDATE_MOUSEOVER_UNIT');captureTick()
            assert(not observations() and not next(entry().locations) and not next(entry().lockedBasic.locations))
            assert(report():find('mouseover: SKIP: previously seen in combat',1,true))
            -- A different GUID with the same creature ID qualifies immediately.
            units.target=mob(5);units.target.guid='Creature-0-1-2-3-42-fresh'
            px=.2;fire('PLAYER_TARGET_CHANGED')
            local saved=observations().points[1+2000*10001+3000]
            assert(saved and entry().lockedBasic.locations['Test zone'])
            units.target=nil;px=.3;captureTick()
            assert(observations().points[1+2000*10001+3000]==saved and count(observations().points)==1)
            assert(not journal:HasMappedGUID(returning.guid) and journal.prototypeLocationStats.added==1)
        ''')

    def test_health_event_can_catch_combat_between_location_attempts(self):
        lua = prototype_client()
        lua.execute('''
            item40Range=false;fire('PLAYER_TARGET_CHANGED')
            assert(entry() and not observations())
            units.target.combat=true;fire('UNIT_HEALTH','target')
            units.target.combat=false;item40Range=true;px=.35;captureTick()
            assert(not observations() and not next(entry().locations))
        ''')

    def test_read_only_combat_report_does_not_disqualify_an_unobserved_creature(self):
        lua = prototype_client()
        lua.execute('''
            units.target.combat=true
            assert(report():find('target: SKIP: creature in combat',1,true) and not entry())
            units.target.combat=false;fire('PLAYER_TARGET_CHANGED')
            assert(count(observations().points)==1)
        ''')

    def test_fighting_target_does_not_block_peaceful_mouseover_of_same_type(self):
        lua = prototype_client()
        lua.execute('''
            units.target.combat=true
            units.mouseover=mob(5);units.mouseover.guid='Creature-0-1-2-3-42-peaceful'
            fire('PLAYER_TARGET_CHANGED');fire('UPDATE_MOUSEOVER_UNIT')
            assert(observations() and count(observations().points)==1)
            assert(not journal:HasMappedGUID(units.target.guid))
            assert(journal:HasMappedGUID(units.mouseover.guid))
            assert(entry().sightings==2 and mapCalls==25)
        ''')

    def test_mapped_individual_survives_target_switches_and_locked_mouseovers(self):
        lua = prototype_client()
        lua.execute('''
            local first=units.target
            fire('PLAYER_TARGET_CHANGED')
            assert(entry().sightings==1)
            journal:SetEntryConfirmed(42,true)
            entry().lockedBasic={locations={['Test zone']=true}}
            local second=mob(5);second.guid='Creature-0-1-2-3-42-second'
            units.target=second;px=.25;captureTick()
            assert(count(observations().points)==2 and entry().sightings==1)
            units.target=nil;units.mouseover=first;px=.3;captureTick()
            units.mouseover=second;px=.35;captureTick()
            assert(count(observations().points)==2 and mapCalls==50)
            assert(not observations().points[1+3000*10001+3000])
            assert(not observations().points[1+3500*10001+3000])
            journal:SetEntryConfirmed(42,false);captureTick()
            assert(entry().sightings==2 and count(observations().points)==2)
        ''')

    def test_matching_an_existing_coordinate_also_limits_that_individual(self):
        lua = prototype_client()
        lua.execute('''
            L.SetPrototypeEnabled(false);fire('PLAYER_TARGET_CHANGED')
            L.Record(entry(),{mapID=37,name='Test zone',
                point={x=2000,y=3000,seenAt=stamp-100,approximate=false}},'observations')
            L.SetPrototypeEnabled(true);captureTick()
            px=.3;captureTick()
            assert(count(observations().points)==1 and not journal.prototypeLocationStats)
            assert(observations().points[1+2000*10001+3000].seenAt==stamp-100)
        ''')

    def test_recent_individual_limit_is_bounded_and_does_not_persist_on_reload(self):
        lua = prototype_client()
        lua.execute('''
            local original=units.target.guid
            fire('PLAYER_TARGET_CHANGED')
            assert(journal:HasMappedGUID(original))
            units.target.combat=true;tick();units.target.combat=false
            assert(journal:HasCombatSighting(original) and journal:HasMappedGUID(original))
            L.SetPrototypeEnabled(false)
            for i=1,2047 do
                units.target.guid='Creature-0-1-2-3-42-'..i
                fire('PLAYER_TARGET_CHANGED')
            end
            assert(journal:HasCombatSighting(original) and journal:HasMappedGUID(original))
            units.target.guid='Creature-0-1-2-3-42-2048';fire('PLAYER_TARGET_CHANGED')
            assert(not journal:HasCombatSighting(original) and not journal:HasMappedGUID(original))
            L.SetPrototypeEnabled(true);units.target.guid=original;px=.25;captureTick()
            assert(journal:HasMappedGUID(original) and count(observations().points)==2)
            units.target.combat=true;tick();units.target.combat=false
            assert(journal:HasCombatSighting(original))
            fire('ADDON_LOADED','AzerothFieldbook')
            assert(not journal:HasCombatSighting(original) and not journal:HasMappedGUID(original))
            assert(count(observations().points)==2)
        ''')

    def test_combat_only_encounter_adds_a_kill_point_without_an_observation(self):
        lua = prototype_client()
        lua.execute('''
            units.target.combat=true;fire('PLAYER_TARGET_CHANGED')
            local guid=units.target.guid
            fire('PARTY_KILL',UnitGUID('player'),guid)
            units.target.dead=true;fire('UNIT_DIED',guid);captureTick()
            assert(entry().kills==1 and points()==1 and entry().killLocations[37].points[1+4000*10001+5000])
            assert(not observations() and not next(entry().locations))
        ''')


if __name__ == '__main__':
    unittest.main()
