"""Overlay lifecycle with ancestor visibility events, including hidden-child Hide."""
import unittest
from ui_test_harness import new_ui_client
from test_locations import MAP_API


class BestiaryOverlayTests(unittest.TestCase):
    def test_close_reopen_restores_content_and_exclusive_pickers(self):
        for children_first in (False, True):
            with self.subTest(children_first=children_first):
                lua = new_ui_client([
                    'CreatureLocations.lua', 'LocationGeometry.lua',
                    'CreatureLocationOverlay.lua', 'CreatureLocationsWindow.lua',
                    'SharingReport.lua', 'BestiaryJournal.lua', 'Scrollbars.lua',
                    'ActionButtons.lua', 'BestiaryCombatLog.lua', 'FieldbookShell.lua', 'BestiaryPages.lua',
                    'BestiaryBook.lua'])
                lua.globals().childrenFirst = children_first
                lua.execute(MAP_API)
                lua.execute('''
                    -- Native Show/Hide scripts follow effective visibility;
                    -- Hide on an already invisible child emits no second event.
                    local function setShown(self, shown)
                        local before={}
                        for _,object in ipairs(objects) do before[object]=object:IsVisible() end
                        self.shown=shown
                        local first,last,step=1,#objects,1
                        if childrenFirst then first,last,step=#objects,1,-1 end
                        for i=first,last,step do
                            local object=objects[i]
                            local visible=object:IsVisible()
                            if before[object]~=visible then
                                local script=object.scripts[visible and 'OnShow' or 'OnHide']
                                if script then script(object) end
                            end
                        end
                    end
                    local create=CreateFrame
                    function CreateFrame(...)
                        local frame=create(...)
                        frame.SetShown=setShown
                        function frame:Show() setShown(self,true) end
                        function frame:Hide() setShown(self,false) end
                        return frame
                    end
                    j=ns.CreateBestiaryJournal({},function() return npcID end)
                    controller=ns.CreateBestiaryBook(j)
                    controller:OpenAtUnit('target')
                    j.entries[npcID].locations['Test zone']=true
                    section=AzerothFieldbookBestiarySection
                    local pickers={section.offensePicker,section.defensePicker,section.behaviourPicker}
                    local buttons={section.offenseButton,section.defenseButton,section.behaviourButton}
                    local divider,logButton=section.abilityEditorToggle,section.combatLogButton
                    divider.scripts.OnClick(divider)
                    local footerWidth,footerY,footerPoint=divider:GetWidth(),divider.point[3],logButton.point
                    local function checkFooter()
                        assert(logButton:IsVisible())
                        for index,value in ipairs(footerPoint) do
                            assert(logButton.point[index]==value, 'Combat Log must use the collapsed footer')
                        end
                        assert(divider:GetWidth()==footerWidth and divider.point[3]==footerY, 'footer position changed')
                    end
                    for cycle=1,3 do
                        for i,button in ipairs(buttons) do
                            button.scripts.OnClick(button)
                            assert(pickers[i]:IsVisible() and button.afbSelected)
                            assert(not section.abilityPanel:IsVisible())
                            checkFooter()
                            controller:GetShell():Hide()
                            controller:Toggle()
                            assert(not section.abilityPanel:IsVisible(), 'the selected tab must survive closing the book')
                            checkFooter()
                            for k,picker in ipairs(pickers) do
                                assert(picker:IsVisible()==(k==i) and buttons[k].afbSelected==(k==i),
                                    'only the last selected tab should return')
                            end
                        end
                        section.dataTabs.abilities.scripts.OnClick()
                        divider.scripts.OnClick(divider)
                    end
                    for i,button in ipairs(buttons) do
                        button.scripts.OnClick(button)
                        for k,picker in ipairs(pickers) do
                            assert(picker:IsVisible()==(i==k))
                            assert(buttons[k].afbSelected==(i==k))
                        end
                    end
                    controller:Refresh()
                    checkFooter()
                    section.dataTabs.abilities.scripts.OnClick()
                    assert(section.abilityEditor:IsVisible() and logButton.point[2]==section.confirmAbilityButton)
                    section.behaviourButton.scripts.OnClick(section.behaviourButton)
                    local locations=section.creatureLocationsButton
                    locations.scripts.OnClick(locations)
                    assert(AzerothFieldbookCreatureLocations:IsVisible() and locations.afbSelected)
                    assert(not section.behaviourPicker:IsVisible() and section.lootScroll:IsVisible())
                    checkFooter()
                    local map=AzerothFieldbookCreatureLocations
                    map.trackingMode.scripts.OnClick()
                    local function checkLocationFooter()
                        checkFooter()
                        local tracking=map.trackingMode
                        assert(tracking.halo[1]:IsVisible() and tracking.glow:IsVisible())
                        assert(tracking:IsVisible() and tracking.point[1]=='RIGHT' and tracking.point[2]==map.expandButton)
                        assert(tracking.parent==map.map and tracking:GetWidth()==map.expandButton:GetWidth())
                        assert(tracking.point[3]=='LEFT' and tracking.point[4]<0 and tracking.point[5]==0)
                    end
                    checkLocationFooter()
                    map.expandButton.scripts.OnClick()
                    map.scripts.OnUpdate(map,0.3)
                    assert(map.expanded and map:IsVisible() and section.rows[1]:IsVisible())
                    assert(section.title:IsVisible() and section.summaryArea:IsVisible() and section.portraitFrame:IsVisible())
                    assert(not section.lootScroll:IsVisible() and not section.modelBorder:IsVisible())
                    checkLocationFooter()
                    map.expandButton.scripts.OnClick()
                    map.scripts.OnUpdate(map,0.08)
                    assert(map.map:GetScale()~=1)
                    local close=controller:GetShell():GetFrame().closeButton
                    close.scripts.OnClick(close)
                    controller:Toggle()
                    assert(AzerothFieldbookCreatureLocations:IsVisible() and locations.afbSelected)
                    assert(not map.expanded and section.lootScroll:IsVisible() and not section.abilityPanel:IsVisible())
                    assert(map.map:GetScale()==1 and section.detail.alpha==1)
                    checkLocationFooter()
                    section.dataTabs.abilities.scripts.OnClick()
                    assert(not map.trackingMode:IsVisible() and logButton:IsVisible())
                ''')


if __name__ == '__main__':
    unittest.main()
