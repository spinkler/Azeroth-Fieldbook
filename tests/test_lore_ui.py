"""Lore widgets in a synthetic host: control flow, not native Forever rendering."""
import unittest

from ui_test_harness import ROOT, new_ui_client
from atlas_test_harness import ENV


def new_lore_ui():
    lua = new_ui_client([
        'Scrollbars.lua', 'CreatureLocations.lua', 'FieldbookShell.lua',
        'AtlasJournal.lua', 'AtlasUI.lua', 'AtlasMap.lua', 'LoreJournal.lua', 'LoreSettings.lua',
        'LoreReferences.lua', 'LoreMap.lua', 'LoreEditors.lua', 'LoreSpoken.lua', 'LoreBook.lua',
    ])
    lua.execute(ENV)
    lua.execute(r'''
        timers={};C_Timer={After=function(_,fn) timers[#timers+1]=fn end}
        function flush() local pending=timers;timers={};for _,fn in ipairs(pending) do fn() end end
        L=ns.Lore;saved={};j=ns.CreateLoreJournal(saved)
        -- Start with a saved paged preference for the page navigation tests.
        ns.LoreSettings.Initialize({loreSinglePage=false})
        t={GetStatus=function() return 'Capture waits for a readable interaction.' end,
            RecordPerson=function() return j:Create('person',{title='Synthetic speaker'}) end,
            SavePassage=function() return nil,'No current dialogue.' end,
            CaptureCurrent=function() return nil,'No current readable source.' end}
        shell=ns.CreateFieldbookShell();shell:RegisterSection('other',{title='Other',build=function() end})
        c=ns.CreateLoreBook(j,t,shell);shell:ShowSection('lore');m=c.main
        function writing(title)
            local e=assert(j:Create('writing',{title=title or 'Synthetic writing',sourceTitle='Observed title'}))
            e.pages[1]={number=1,raw='<HTML><P>First paragraph — café.</P><P>Second paragraph.</P></HTML>',
                origin='captured',nature='source',method='displayed',personallyViewed=true,source='Synthetic inscription',at=now}
            e.pages[3]={number=3,raw='Automatically retrieved third page',origin='captured',nature='source',method='automatic',personallyViewed=false,source='Synthetic inscription',at=now}
            e.firstPage=1;e.lastPage=3;j:Changed(e);return e
        end
        MenuResponse={Refresh=2}
        function openMenu(button)
            local function node()
                local n={children={}}
                function n:CreateButton(label,fn) local child=node();child.label=label;child.action=fn;self.children[#self.children+1]=child;return child end
                function n:CreateCheckbox(label,selected,fn) local child=self:CreateButton(label,fn);child.selected=selected;return child end
                function n:SetResponse(response) self.response=response end
                function n:CreateDivider() end
                function n:CreateTitle(label) self.title=label end
                function n:SetScrollMode() end
                return n
            end
            MenuUtil={CreateContextMenu=function(_,build) menu=node();build(nil,menu) end}
            click(button);return menu
        end
        function choose(menu,label)
            for _,item in ipairs(menu.children) do if item.label==label then if item.action then item.action() end;return item end end
            error('Menu missing '..label)
        end
    ''')
    return lua


class LoreUITests(unittest.TestCase):
    def test_unread_catalogue_row_overview_and_filter_follow_first_page(self):
        self.lua.execute("""
            local title="The Pariah's Instructions"
            local e=assert(j:Create('writing',{title=title,sourceTitle=title,identity='item:17781',
                sourceKind='item-tooltip',origin='captured',locale='enUS'},true))
            c:Select(e.id)
            assert(plain(m.rows[1].context:GetText())=='[A] Writings • Unread')
            assert(c:Overview(e):find('Open the item to archive its pages.',1,true))
            choose(choose(openMenu(m.filters),'Writing completeness'),'Unread');assert(#c.rows==1)
            assert(j:CapturePage({sessionID='read',title='Directions',identity=e.identity,locale='enUS'},
                {number=1,raw='Instructions',first=true,last=true})==e)
            flush();assert(#c.rows==0)
            choose(openMenu(m.filters),'Clear')
            assert(plain(m.rows[1].context:GetText())=='[A] Writings • complete')
        """)

    def test_mail_subject_sender_and_envelope_in_reused_catalogue_rows(self):
        self.lua.execute("""
            local e=assert(j:CopyMail('Supply order','Test Courier','Your order is ready.'))
            c:Select(e.id)
            local row=m.rows[1]
            assert(row.icon:GetTexture()==L.MAIL_ICON and row.name:GetText()=='Supply order')
            assert(row.context:GetText()=='|cff80d0ff[A]|r Mail • Test Courier')
            assert(m.reader.header:GetText():find('From: Test Courier',1,true))
            assert(m.reader.header:GetText():find('Source type: Mail',1,true))
            assert(m.reader.text:GetText()=='Your order is ready.')
            writing('A book');c:Refresh()
            assert(row.name:GetText()=='A book' and row.icon:GetTexture()~=L.MAIL_ICON)
            assert(row.context:GetText()=='Writings • partial')
            local unknown=assert(j:CopyMail('Unsigned letter',nil,'A second letter.'))
            c:Select(unknown.id)
            for _,candidate in ipairs(m.rows) do
                if candidate.id==unknown.id then
                    assert(candidate.context:GetText()=='|cff80d0ff[A]|r Mail • Unknown sender')
                    return
                end
            end
            error('Unsigned mail is missing from the catalogue')
        """)

    def test_quest_item_type_is_shown_with_local_and_reported_source_text(self):
        lua = new_lore_ui()
        lua.execute('''
            local e=writing();e.subtype='Quest item';e.identity='item:3248'
            assert(c:Overview(e):find('Quest item',1,true))
            local _,meta=c:SourceText(e,{page=e.pages[1]})
            assert(meta:find('Source type: Quest item',1,true) and meta:find('Source item ID: 3248',1,true))
            local _,reported=c:SourceText(e,{page=e.pages[1],report={subtype='Quest item'}})
            assert(reported:find('Source type: Quest item',1,true) and not reported:find('Source item ID',1,true))
        ''')

    def setUp(self):
        self.lua = new_lore_ui()

    def test_automatic_badges_use_local_capture_origin_and_survive_edits_reload(self):
        self.lua.execute('''
            local captured=assert(j:CapturePage({sessionID='book',title='Captured writing'},
                {number=1,raw='Preserved words',first=true,last=true,personallyViewed=true,method='displayed'}))
            local manual=writing('Manual writing with captured pages')
            local reported=assert(j:Create('writing',{title='Received writing',origin='reported'}))
            local tag='|cff80d0ff[A]|r';c:Select(captured.id)
            assert(m.name:GetText()=='Captured writing '..tag)
            local seen={}
            for _,row in ipairs(m.rows) do if row.id then
                seen[row.id]=true
                assert(not row.name:GetText():find(tag,1,true))
                assert((row.context:GetText():sub(1,#tag)==tag)==(row.id==captured.id))
            end end
            assert(seen[captured.id] and seen[manual.id] and seen[reported.id])
            c:Select(manual.id);assert(m.name:GetText()=='Manual writing with captured pages')
            c:Select(reported.id);assert(m.name:GetText()=='Received writing')
            j:Update(captured.id,{title='Renamed writing',notes='Personal notes'});c:Select(captured.id)
            assert(m.name:GetText()=='Renamed writing '..tag)
            local reload=ns.CreateLoreJournal(saved)
            assert(L.IsAutomatic(reload:Get(captured.id)) and not L.IsAutomatic(reload:Get(manual.id)))
            assert(not L.IsAutomatic(reload:Get(reported.id)))
            assert(reload:Get(captured.id).title=='Renamed writing' and reload:Get(captured.id).pages[1].raw=='Preserved words')
            assert(not captured.title:find('[A]',1,true) and not captured.notes:find('[A]',1,true))
        ''')

    def test_empty_catalogue_reader_and_background_does_not_select(self):
        self.lua.execute('''
            assert(m.empty:GetText():find('begins empty',1,true))
            local e=writing();flush()
            assert(c.state.selected==nil and m.rows[1].id==e.id)
            click(m.rows[1]);assert(c.state.selected==e.id)
            assert(m.reader.text:GetText():find('First paragraph — café.',1,true))
            assert(not m.reader.text:GetText():find('<HTML>',1,true))
            assert(m.reader.header:GetText():find('Presented in the original reader',1,true))
            c:Page(1);assert(m.reader.text:GetText():find('has not been preserved',1,true))
            c:Page(1);assert(m.reader.header:GetText():find('not personally opened',1,true))
            assert(not e.pages[3].personallyViewed)
        ''')

    def test_source_controls_and_dated_details_stay_with_the_selected_tab(self):
        self.lua.execute('''
            local e=writing()
            e.pages[1].at=now-7200;e.pages[3].at=now-3600
            local before=snapshot(e)
            c:Select(e.id)
            local reader=m.reader
            local toggle,stamp=reader.sourceToggle,reader.sourceTime
            assert(m.sourceMenu.parent==reader.text.parent and m.pagePrevious.parent==m.sourceMenu.parent)
            assert(m.pageNext.parent==m.sourceMenu.parent and m.pageNext.point[2]+m.pageNext:GetWidth()<=reader:GetWidth())
            assert(m.sourceMenu:GetText()=='Page 1' and not m.pagePrevious:IsEnabled() and m.pageNext:IsEnabled())
            assert(toggle:IsVisible() and toggle.highlightTexture and toggle.caption:GetText()=='Show source details')
            assert(not reader.header:IsShown() and stamp:IsVisible())
            assert(stamp:GetText()=='Opened '..ns.AtlasUI.Date(e.pages[1].at))
            local top=reader.text.point[3]
            assert(top<toggle.point[5]-toggle:GetHeight())
            click(toggle)
            assert(reader.header:IsVisible() and not stamp:IsShown() and toggle.caption:GetText()=='Hide source details')
            assert(reader.header:GetText():find(ns.AtlasUI.Date(e.pages[1].at),1,true))
            assert(reader.text.point[3]<top-reader.header:GetStringHeight())
            click(m.detailButtons.overview)
            for _,b in ipairs({m.sourceMenu,m.pagePrevious,m.pageNext,toggle,stamp,reader.header}) do assert(not b:IsVisible()) end
            click(m.detailButtons.sources);assert(reader.header:IsVisible())
            click(toggle);assert(reader.text.point[3]==top and not reader.header:IsShown())
            click(m.pageNext)
            assert(m.sourceMenu:GetText():find('missing',1,true) and not toggle:IsShown() and not stamp:IsShown())
            click(m.pageNext)
            assert(not m.pageNext:IsEnabled() and m.pagePrevious:IsEnabled())
            assert(stamp:GetText()=='Retrieved '..ns.AtlasUI.Date(e.pages[3].at))
            assert(reader:GetHeight()==517 and not m.mapArea:IsShown())
            assert(m.notesOverlay.point[3]==-148 and m.notesOverlay:GetHeight()==553)
            assert(snapshot(e)==before,'Reading controls must not modify the preserved entry')
        ''')

    def test_single_page_orders_sources_marks_gaps_and_refreshes_in_place(self):
        self.lua.execute('''
            local e=writing()
            e.pages[3].raw=string.rep('Long third page. ',260)
            e.lastPage=nil
            e.notes='Private notes'
            e.reports={{sender='Courier',pages={{number=2,raw='Reported text',nature='source'}}}}
            local before=snapshot(e)
            c:Select(e.id)
            ns.LoreSettings.Set('loreSinglePage',true)
            local reader=m.reader
            for _,control in ipairs({m.sourceMenu,m.pagePrevious,m.pageNext,m.reportMenu,
                reader.text,reader.header,reader.sourceTime,reader.sourceToggle}) do assert(not control:IsShown()) end
            local rows=reader.sourceRows
            assert(#rows==3 and rows[1].top==0 and rows[2].top>rows[1]:GetHeight())
            assert(rows[3].top>rows[2].top+rows[2]:GetHeight())
            assert(rows[1].title:GetText():find('Page 1') and rows[1].title:GetText():find('Opened'))
            assert(rows[1].text:GetText():find('First paragraph — café.',1,true))
            assert(not rows[1].text:GetText():find('<HTML>',1,true))
            assert(rows[2].title:GetText()=='Page 2 — missing' and not rows[2].details:IsShown())
            assert(rows[2].text:GetText():find('has not been preserved',1,true))
            assert(rows[2].text.textColor[2]<rows[1].text.textColor[2])
            assert(rows[3].title:GetText():find('Retrieved') and rows[3].text:GetText()==e.pages[3].raw)
            assert(rows[3].parent:GetHeight()>reader:GetHeight())
            click(rows[3].details)
            assert(rows[3].meta:IsVisible() and rows[3].meta:GetText():find('not personally opened',1,true))
            assert(not rows[1].meta:IsShown() and snapshot(e)==before)
            reader:SetVerticalScroll(65)
            click(m.detailButtons.reports)
            assert(m.reportMenu:IsVisible() and not rows[1]:IsShown())
            c:Page(0,'report:1:page:1')
            assert(reader.text:GetText()=='Reported text' and reader.header:IsVisible())
            click(m.detailButtons.sources)
            assert(reader:GetVerticalScroll()==65 and rows[3].meta:IsVisible())
            e.pages[2]={number=2,raw='Recovered text',nature='source',method='displayed',at=now}
            j:Changed(e);flush()
            assert(rows[2].title:GetText():find('Page 2') and not rows[2].title:GetText():find('missing'))
            assert(rows[2].details:IsVisible() and rows[2].text:GetText()=='Recovered text')
            assert(rows[2].text.textColor[2]==rows[1].text.textColor[2])
            assert(reader:GetVerticalScroll()==65)
        ''')

    def test_show_details_follows_the_hovered_page_and_its_link(self):
        self.lua.execute('''
            ns.LoreSettings.Initialize({})
            local e=writing();c:Select(e.id)
            local first,gap,third=unpack(m.reader.sourceRows)
            local link=first.details
            local caption=link.caption
            local height,rule=first:GetHeight(),first.rule:GetWidth()
            assert(not caption:IsVisible() and not third.details.caption:IsVisible())
            first.scripts.OnEnter(first)
            assert(caption:IsVisible() and not third.details.caption:IsVisible())
            local short=first.rule:GetWidth()
            assert(first:GetHeight()==height and short<rule)
            assert(first.title:GetWidth()+10+rule==first:GetWidth())
            assert(first.title:GetWidth()+10+short+link:GetWidth()<=first:GetWidth())
            first.scripts.OnLeave(first)
            link.scripts.OnEnter(link)
            assert(caption:IsVisible() and caption:GetText()=='Show details')
            click(link);link.scripts.OnLeave(link)
            assert(first.meta:IsVisible() and caption:IsVisible() and caption:GetText()=='Hide details')
            assert(first.rule:GetWidth()==short)
            link.scripts.OnEnter(link);click(link)
            assert(not first.meta:IsVisible() and caption:IsVisible() and caption:GetText()=='Show details')
            first.scripts.OnEnter(first);link.scripts.OnLeave(link)
            assert(caption:IsVisible())
            first.scripts.OnLeave(first)
            assert(first.rule:GetWidth()==rule)
            gap.scripts.OnEnter(gap)
            assert(gap.title:GetWidth()+10+gap.rule:GetWidth()==gap:GetWidth())
            assert(not caption:IsVisible() and not gap.details.caption:IsVisible())
            gap.scripts.OnLeave(gap)
            third.scripts.OnEnter(third)
            assert(third.details.caption:IsVisible() and not caption:IsVisible())
            third.scripts.OnLeave(third);third.details.scripts.OnEnter(third.details)
            click(m.detailButtons.overview);click(m.detailButtons.sources)
            assert(not third.details.caption:IsVisible())
        ''')

    def test_single_page_fades_from_left_and_shows_the_first_timestamp_in_each_run(self):
        self.lua.execute('''
            ns.LoreSettings.Initialize({})
            ns.AtlasUI.Date=function(at) return at<now+60 and '27 Dec 2026, 21:34' or '27 Dec 2026, 21:35' end
            local e=writing()
            local function add(number,offset,method)
                e.pages[number]={number=number,raw='Text',at=now+offset,nature='source',
                    origin='captured',method=method or 'displayed',personallyViewed=true}
            end
            add(2,1);add(3,59);add(4,60);add(5,65);add(6,70,'automatic');add(7,75,'automatic')
            add(9,80,'automatic');add(10,0)
            e.lastPage=10
            c:Select(e.id)
            local rows=m.reader.sourceRows
            local function heading(i) return plain(rows[i].title:GetText()) end
            assert(heading(1):find('Opened 27 Dec 2026, 21:34',1,true))
            assert(heading(2)=='Page 2' and heading(3)=='Page 3')
            assert(heading(4):find('Opened 27 Dec 2026, 21:35',1,true) and heading(5)=='Page 5')
            assert(heading(6):find('Retrieved') and not heading(6):find('21:35') and heading(7)=='Page 7')
            assert(heading(8):find('missing',1,true) and heading(9):find('Retrieved 27 Dec 2026, 21:35',1,true))
            assert(heading(10):find('Opened 27 Dec 2026, 21:34',1,true))
            for _,row in ipairs(rows) do
                assert(row.title.justifyH=='LEFT' and row.title.point[2]==0)
                local point=row.rule.point
                assert(point[1]=='LEFT' and point[2]==row.title and point[3]=='RIGHT' and point[5]==0)
                assert(row.rule:IsShown() and row.title:GetWidth()+point[4]+row.rule:GetWidth()<=row:GetWidth())
            end
            assert(rows[2].rule:GetWidth()>rows[1].rule:GetWidth())
            click(rows[2].details)
            assert(rows[2].meta:GetText():find('Opened 27 Dec 2026, 21:34',1,true))
            assert(heading(2)=='Page 2')
        ''')

    def test_single_page_keeps_empty_unknown_and_translated_sources_distinct(self):
        self.lua.execute('''
            ns.LoreSettings.Initialize({})
            local e=writing()
            e.pages[2]={number=2,raw='',nature='source'}
            e.pages['unknown:1']={raw='Unnumbered fragment',nature='source'}
            c:Select(e.id)
            local rows=m.reader.sourceRows
            assert(rows[2].text:GetText()=='[This source page was empty.]' and rows[2].details:IsVisible())
            assert(rows[4].title:GetText():find('Page order unknown') and rows[4].text:GetText()=='Unnumbered fragment')
            c:Translation()
            local p=c.panels.translation
            p.from:SetText('Darnassian');p.raw:SetText('Translation of the first page');click(p.save)
            assert(rows[5].title:GetText():find('Darnassian') and rows[5].text:GetText()=='Translation of the first page')
            assert(m.reading.source==rows[5].id and rows[6].title:GetText():find('Original for'))
            assert(rows[6].text:GetText()==rows[1].text:GetText())
        ''')

    def test_single_page_bookmarks_selection_and_reused_rows(self):
        self.lua.execute('''
            local a=writing()
            a.pages[3].raw=string.rep('Third page of a long work. ',240)
            local b=assert(j:Create('writing',{title='Transcript'}))
            local p=assert(j:AddPassage(b.id,{raw='Handwritten |Ticon|t text',nature='source',origin='manual',method='manual'}))
            c:Select(a.id);c:Page(2);m.reader:SetVerticalScroll(82)
            ns.LoreSettings.Set('loreSinglePage',true)
            local rows=m.reader.sourceRows
            assert(m.reader:GetVerticalScroll()==0 and m.reading.source=='page:1')
            m.reader:SetVerticalScroll(128);click(rows[3])
            assert(m.reading.source=='page:3' and m.reader:GetVerticalScroll()==128)
            c:Translation()
            assert(c.panels.translation.originalDetails.sourceRaw==a.pages[3].raw);c:ClosePanel()
            c:Select(b.id)
            assert(rows[1].id=='passage:'..p.id and rows[1].title:GetText():find('Passage 1'))
            assert(not rows[1].text:GetText():find('|T',1,true) and not rows[2]:IsShown())
            assert(m.reader:GetVerticalScroll()==0)
            c:Select(a.id)
            assert(m.reader:GetVerticalScroll()==128 and m.reading.source=='page:3')
            ns.LoreSettings.Set('loreSinglePage',false)
            assert(m.sourceMenu:IsVisible() and m.sourceMenu:GetText()=='Page 3')
            assert(m.pagePrevious:IsVisible() and m.pageNext:IsVisible() and not rows[1]:IsShown())
            assert(m.reader:GetVerticalScroll()==82 and m.reader.text:GetText()==a.pages[3].raw)
            click(m.pagePrevious);assert(m.reader.text.textColor[2]<1)
            ns.LoreSettings.Set('loreSinglePage',true)
            assert(m.reader:GetVerticalScroll()==128 and m.reading.source=='page:3')
            c:Page(0,'page:1');assert(m.reader:GetVerticalScroll()==0)
            c:Page(0,'page:3');assert(m.reader:GetVerticalScroll()==rows[3].top)
            assert(m.reading.scroll==rows[3].top)
        ''')

    def test_source_details_follow_each_entry_and_keep_the_original_capture_time(self):
        self.lua.execute('''
            local e=writing()
            e.pages[3].personallyViewed=true
            c:Select(e.id);c:Page(0,'page:3')
            assert(m.reader.sourceTime:GetText()=='Retrieved '..ns.AtlasUI.Date(e.pages[3].at))
            click(m.reader.sourceToggle)
            local manual=assert(j:Create('writing',{title='Transcription'}))
            local passage=assert(j:AddPassage(manual.id,{raw='Handwritten words',nature='source',origin='manual',method='manual',at=now-120}))
            c:Select(manual.id)
            assert(m.reader.sourceTime:IsVisible() and m.reader.sourceTime:GetText()=='Recorded '..ns.AtlasUI.Date(passage.at))
            c:Select(e.id)
            assert(m.reader.header:IsVisible() and m.sourceMenu:GetText()=='Page 3')
            c:Select(manual.id)
            assert(not m.reader.header:IsShown() and m.reader.sourceToggle.caption:GetText()=='Show source details')
        ''')

    def test_long_titles_and_hover_follow_recycled_catalogue_rows(self):
        self.lua.execute('''
            local book=writing(string.rep('Archive ',10))
            local person=assert(j:Create('person',{title='Guide'}))
            flush()
            local row=m.rows[1];local view=row.nameViewport
            assert(row.id==book.id and row.divider and row.highlightTexture)
            row.name.GetUnboundedStringWidth=function() return row.id==book.id and 300 or 50 end
            row.scripts.OnEnter(row);view.scripts.OnUpdate(view,1.8)
            assert(view:GetHorizontalScroll()==24 and GameTooltip:GetText()==book.title)
            c:DrawIndex(50)
            assert(row.id==person.id and not view.scripts.OnUpdate and view:GetHorizontalScroll()==0)
            assert(GameTooltip:GetText()=='Guide' and GameTooltip.lines[1].text=='People')
            row.scripts.OnLeave(row);assert(not GameTooltip:IsShown())
        ''')

    def test_reading_position_per_entry_and_background_refresh(self):
        self.lua.execute('''
            local a=writing('A');local b=writing('B')
            a.pages[3].raw=string.rep('Third page of a long work. ',240)
            b.pages[1].raw=string.rep('First page of a long work. ',240)
            c:Select(a.id);c:Page(2);m.reader:SetVerticalScroll(82)
            c:Select(b.id);m.reader:SetVerticalScroll(25);c:Select(a.id)
            assert(m.reader:GetVerticalScroll()==82 and c.state.reading[a.id].source=='page:3')
            j:AddPassage(a.id,{raw='New background evidence',origin='captured',nature='source',method='observed'})
            flush();assert(m.reader:GetVerticalScroll()==82 and c.state.reading[a.id].source=='page:3')
            shell:ShowSection('other');j:Changed(a);flush();assert(shell.active=='other')
            shell:ShowSection('lore');assert(c.state.selected==a.id and m.reader:GetVerticalScroll()==82)
        ''')

    def test_editor_drafts_survive_switches_and_updates(self):
        self.lua.execute('''
            local a=writing('A');local b=writing('B');c:Select(a.id);c:Edit(nil,a.id)
            local p=c.panels.edit;p.notes:SetText('UNSAVED private buffer')
            shell:ShowSection('other');j:AddPassage(a.id,{raw='Captured update',origin='captured',nature='source',method='observed'});flush()
            shell:ShowSection('lore');assert(p.notes:GetText()=='UNSAVED private buffer')
            c:ClosePanel();c:Select(b.id);c:Edit(nil,b.id);p.notes:SetText('Other draft');c:ClosePanel()
            c:Select(a.id);c:Edit(nil,a.id);assert(p.notes:GetText()=='UNSAVED private buffer')
            click(p.save);assert(a.notes=='UNSAVED private buffer' and b.notes=='')
            assert(a.pages[1].raw:find('First paragraph',1,true) and a.sourceTitle=='Observed title')
        ''')

    def test_creation_mystery_reopening_and_manual_source_separation(self):
        self.lua.execute('''
            for _,kind in ipairs({'writing','landmark','person','mystery'}) do
                c:Edit(kind);local p=c.panels.edit;p.name:SetText('Manual '..kind);p.notes:SetText('Private note')
                if kind=='mystery' then p.statusID='resolved';p.theory:SetText('My interpretation');p.nextStep:SetText('Return at dawn') end
                click(p.save);local e=j:Get(c.state.selected);assert(e.kind==kind and e.notes=='Private note')
                if kind=='mystery' then assert(e.status=='resolved' and e.nextStep=='Return at dawn');c:Edit(nil,e.id);p.statusID='open';click(p.save);assert(e.status=='open') end
            end
            local mystery=j:Get(c.state.selected);c:Passage();local p=c.panels.passage
            p.raw:SetText('Preserved transcription |Hunsafe:123|hLabel|h');p.source:SetText('Monument text');click(p.save)
            assert(mystery.notes=='Private note' and #mystery.passages==1 and mystery.passages[1].origin=='manual')
            assert(mystery.passages[1].raw:find('|Hunsafe',1,true))
            click(m.detailButtons.sources);assert(not m.reader.text:GetText():find('|Hunsafe',1,true))
        ''')

    def test_oversized_transcription_is_refused_without_truncation(self):
        self.lua.execute('''
            local e=writing();c:Select(e.id);c:Passage();local p=c.panels.passage
            local text=string.rep('x',L.MAX_PAGE_BYTES+1);p.raw:SetText(text);click(p.save)
            assert(#e.passages==0 and p.raw:GetText()==text and p:IsShown())
            assert(p.message:GetText():find('nothing was truncated',1,true))
        ''')

    def test_filter_controls_search_sort_revisit_and_position(self):
        self.lua.execute('''
            for i=1,20 do now=now+1;j:Create('person',{title=string.format('Person %02d',i),notes='Needle '..i}) end
            flush();assert(not m.previous and not m.next)
            m.list.scripts.OnMouseWheel(m.list,-8);m.list.scripts.OnVerticalScroll(m.list,m.list:GetVerticalScroll())
            assert(c.state.indexScroll==400);local first=m.rows[1].id
            j:Changed();flush();assert(c.state.indexScroll==400 and m.rows[1].id==first)
            m.search:SetText('Needle 18');assert(#c.rows==1 and c.rows[1].title=='Person 18')
            assert(m.list:GetVerticalScroll()==0 and not m.list.ScrollBar:IsShown())
            click(m.rows[1]);click(m.revisit);choose(openMenu(m.filters),'Only revisit / follow up');assert(#c.rows==1)
            choose(openMenu(m.filters),'Clear');assert(c.state.query=='' and #c.rows==20 and c.state.selected)
            choose(openMenu(m.sort),'Recently added');assert(m.rows[1].name:GetText()=='Person 20')
            local filters=openMenu(m.filters);local kind=filters.children[1];choose(kind,'Mysteries');assert(#c.rows==0)
        ''')

    def test_filter_submenus_have_independent_exclusive_checks_and_stay_open(self):
        self.lua.execute("""
            local root=openMenu(m.filters)
            local kinds=choose(root,'Entry Kinds');local origin=choose(root,'Origin')
            local all=choose(kinds,'All entry kinds');assert(all.selected())
            local people=choose(kinds,'People');assert(people.selected() and not all.selected())
            local manual=choose(origin,'Manually recorded')
            assert(manual.selected() and people.selected())
            local writings=choose(kinds,'Writings');assert(writings.selected() and not people.selected() and manual.selected())
            local complete=choose(root,'Writing completeness')
            local partial=choose(complete,'Partial archive');assert(partial.selected() and manual.selected())
            choose(kinds,'People');assert(partial.selected() and c.state.completeness=='partial')
            for _,group in ipairs({kinds,origin,complete,choose(root,'Mystery status'),choose(root,'Zone / location')}) do
                for _,item in ipairs(group.children) do assert(item.selected and item.response==MenuResponse.Refresh) end
            end
            local revisit=choose(root,'Only revisit / follow up');assert(revisit.selected() and revisit.response==MenuResponse.Refresh)
            local clear=choose(root,'Clear');assert(clear.response==MenuResponse.Refresh)
            assert(all.selected() and not manual.selected() and not partial.selected() and not revisit.selected())
        """)

    def test_reader_tabs_restore_saved_pages_and_separate_private_notes(self):
        self.lua.execute('''
            local tabs=m.detailButtons
            assert(m.reader==m.details and not m.mapArea:IsShown() and m.reader:GetHeight()==517)
            for _,tab in pairs(tabs) do assert(not tab.afbSelected and not tab:IsEnabled()) end
            local a=writing('Old bookmark')
            a.pages[3].raw=string.rep('Archived third page. ',210)
            a.notes=string.rep('Private observations. ',180)
            c.state.reading[a.id]={source='page:3',scroll=55}
            c:Select(a.id)
            assert(tabs.sources.afbSelected and m.reader:GetVerticalScroll()==55 and not tabs.reports:IsEnabled())
            assert(m.reader.text:GetText():find('Archived third page',1,true) and not m.reader.text:GetText():find('Private',1,true))
            click(tabs.overview)
            assert(m.reader.text:GetText():find('Private observations',1,true) and m.reader.text:GetText():find('Missing pages: 2',1,true))
            m.reader:SetVerticalScroll(70)
            click(tabs.sources);assert(m.reader:GetVerticalScroll()==55)
            click(m.pagePrevious);assert(m.reader.text:GetText():find('not been preserved',1,true))
            choose(openMenu(m.sourceMenu),'Page 3');assert(c.state.reading[a.id].source=='page:3')
            click(tabs.overview);assert(m.reader:GetVerticalScroll()==70)
            local other=assert(j:Create('mystery',{title='Who left this?',nextStep='Check the quay'}))
            c:Select(other.id)
            assert(tabs.overview.afbSelected and not tabs.sources:IsEnabled() and not tabs.reports:IsEnabled())
            assert(m.reader.text:GetText():find('Check the quay',1,true))
            assert(j:AddPassage(other.id,{raw='Source fragment',origin='manual',nature='source',method='manual'}))
            flush();assert(tabs.sources:IsEnabled() and tabs.overview.afbSelected)
            click(tabs.sources);assert(m.reader.text:GetText()=='Source fragment')
            c:Select(a.id);assert(tabs.overview.afbSelected and m.reader:GetVerticalScroll()==70)
        ''')

    def test_new_locations_update_map_without_resetting_reading_or_report_selection(self):
        self.lua.execute('''
            local e=writing('Archive in progress');c:Select(e.id);c:Page(2)
            assert(not c.state.mapID and m.map.emptyShade:IsShown())
            local function observation(x)
                assert(j:AddLocation(e.id,{precision='player',origin='captured',mapID=102,zone='Synthetic hills',
                    x=x,y=2500,meaning='read'}))
                flush()
            end
            observation(1200)
            assert(c.state.mapID==102 and m.map.displayedMapID==102 and not m.map.emptyShade:IsShown())
            assert(m.detailButtons.sources.afbSelected and c.state.reading[e.id].source=='page:3')
            e.reports={{sender='Witness',pages={},passages={},locations={{zone='Synthetic coast',mapID=101,
                x=4000,y=2000,meaning='observation',origin='captured',note='From a report'}}}}
            c:Refresh();click(m.detailButtons.locations);click(m.reader.overviewRows[2])
            assert(c.state.mapID==101 and c.state.location==2)
            observation(1800)
            assert(c.state.location==3 and c.state.mapID==101 and m.reader.overviewRows[3].selected:IsShown())
            assert(m.locationDescription.text:GetText():find('From a report',1,true))
            click(m.detailButtons.sources);assert(c.state.reading[e.id].source=='page:3')
        ''')

    def test_location_tab_owns_map_controls_and_preserves_page(self):
        self.lua.execute('''
            local e=writing();assert(j:AddLocation(e.id,{precision='player',mapID=101,zone='Synthetic coast',x=2500,y=7500,meaning='read'}))
            c:Select(e.id);local map=m.map
            c:Page(2)
            local controls={map,m.mapZone,m.locationMenu,m.locationDescription,m.addLocation,m.place}
            for _,widget in ipairs(controls) do assert(not widget:IsVisible()) end
            click(m.detailButtons.locations)
            for _,widget in ipairs(controls) do assert(widget:IsVisible()) end
            assert(map.pins[1]:IsShown() and m.reader:GetHeight()==257)
            click(m.place);assert(map.placing)
            click(m.detailButtons.sources)
            assert(not map.placing and m.reader:GetHeight()==517)
            for _,widget in ipairs(controls) do assert(not widget:IsVisible()) end
            assert(m.reader.text:GetText():find('third page',1,true))
            click(m.detailButtons.locations)
            assert(m.place:GetText()=='Place landmark on map' and c.state.location==1)
        ''')

    def test_direct_location_and_related_rows_preserve_labels_and_open_evidence(self):
        self.lua.execute('''
            local a=writing('Secret writing');local e=assert(j:Create('mystery',{title='Lost origin'}))
            assert(j:AddLocation(e.id,{precision='player',meaning='read',mapID=101,zone='Synthetic coast',x=2500,y=7500,note='By the water'}))
            assert(j:AddLocation(e.id,{precision='player',meaning='observation',mapID=102,zone='Synthetic hills',x=2000,y=1500,note='On a ridge'}))
            assert(j:AddLink(e.id,{section='lore',id=a.id,label='Inscription',explanation='Same symbol'}))
            c:Select(e.id);click(m.detailButtons.locations)
            local rows=m.reader.overviewRows
            assert(rows[1].selected:IsShown() and rows[2].divider[16]:IsShown() and rows[2].highlightTexture)
            assert(m.reader.text:GetText():find('On a ridge',1,true) and m.reader.text:GetText():find('By the water',1,true))
            click(rows[2]);assert(m.map.displayedMapID==102 and c.state.location==2 and rows[2].selected:IsShown())
            openMenu(m.locationMenu).children[1].action()
            assert(m.map.displayedMapID==101 and c.state.location==1)
            click(m.detailButtons.related);assert(m.reader.text:GetText():find('Same symbol',1,true))
            click(rows[1]);assert(c.state.selected==a.id and m.detailButtons.sources.afbSelected)
            c:Select(e.id);assert(m.detailButtons.related.afbSelected)
            assert(j:Delete(a.id));flush()
            assert(m.reader.text:GetText():find('Inscription [unavailable]',1,true))
            click(rows[1]);assert(m.message:GetText():find('reference is retained',1,true))
            click(m.related);assert(c.panels.links:IsShown())
        ''')

    def test_exact_atlas_geometry_map_meanings_and_manual_placement(self):
        self.lua.execute('''
            local e=assert(j:Create('landmark',{title='Synthetic monument'}));c:Select(e.id)
            c:Location();local p=c.panels.location
            assert(p.meaningID=='observation');p.zone:SetText('Synthetic coast');p.mapID:SetText('101');p.x:SetText('25');p.y:SetText('75');click(p.save)
            click(m.detailButtons.locations);assert(e.locations[1].meaning=='observation' and e.locations[1].x==2500)
            assert(m.map.point[1]=='TOP' and m.map.point[2]==m.mapArea and m.map.point[3]=='TOPLEFT')
            assert(m.map.point[4]==186 and m.map.point[5]==0 and m.reader:GetHeight()==257)
            assert(m.map:GetHeight()<=m.mapArea:GetHeight() and m.map:GetWidth()<=380)
            local pin=m.map.pins[1];pin.scripts.OnEnter(pin);assert(snapshot(GameTooltip.lines):find('Observation position',1,true))
            click(m.place);assert(m.map.placing)
            m.map.left,m.map.top=0,m.map:GetHeight()
            cursorX,cursorY=m.map:GetWidth()*.6*m.map:GetEffectiveScale(),m.map:GetHeight()*.7*m.map:GetEffectiveScale()
            m.map.scripts.OnMouseUp(m.map,'LeftButton')
            assert(p:IsShown() and p.meaningID=='landmark' and not m.map.placing and #e.locations==1)
            click(p.save);assert(#e.locations==2 and e.locations[2].meaning=='landmark' and e.locations[2].x==6000)
            assert(not AzerothFieldbookAtlasDB)
            c:SetView('entry');assert(not m.mapArea:IsShown() and m.reader:IsShown() and m.detailButtons.overview.afbSelected)
        ''')

    def test_inventory_reading_positions_are_distinct_from_world_and_manual_locations(self):
        self.lua.execute('''
            local item=assert(j:CapturePage({sessionID='carried',title='Letter',identity='item:123'},
                {number=1,raw='Letter text',first=true,last=true}))
            -- Older or merged records can have a later reading stored first.
            local later=L.CurrentLocation('read-here')
            later.zone='Later zone';later.x=4500;later.at=item.locations[1].at+10
            assert(j:AddLocation(item.id,later))
            item.locations[1],item.locations[2]=item.locations[2],item.locations[1]
            assert(j:AddLocation(item.id,{zone='A town',meaning='found-here',origin='manual'}))
            local before=snapshot(item)
            c:Select(item.id);click(m.detailButtons.locations)
            assert(m.map.displayedMapID==101 and m.map.pins[1]:IsShown())
            assert(m.locationMenu:GetText():find('Inventory item read here',1,true))
            assert(m.locationDescription.text:GetText():find('25.00, 75.00',1,true))
            assert(c:LocationRows():find('Player position when opened',1,true))
            assert(c:Overview(item):find('Inventory item',1,true))
            assert(c:SourceText(item,{page=item.pages[1]}):find('inventory item',1,true))
            assert(#c.locations==2 and #item.locations==3)
            assert(not m.map.pins[2] or not m.map.pins[2]:IsShown())
            assert(L.LocationLabel(c.locations[2]):find('Found here') and not L.IsInventoryRead(item,c.locations[2]))
            assert(#j:List({zone='Later zone'})==0 and #j:List({query='Later zone'})==0)
            assert(snapshot(item)==before)
            local world=assert(j:CapturePage({sessionID='world',title='Plaque',identity='gameobject:123',
                location=L.CurrentLocation('read-here')},{number=1,raw='World text',first=true,last=true}))
            c:Select(world.id);click(m.detailButtons.locations)
            assert(m.locationMenu:GetText():find('Read here') and not c:LocationRows():find('Inventory item'))
            assert(not c:Overview(world):find('Inventory item'))
            local elsewhere=L.CurrentLocation('read-here');elsewhere.x=4500
            assert(j:CapturePage({sessionID='world-again',title='Plaque',identity='gameobject:123',
                location=elsewhere},{number=1,raw='World text',first=true,last=true}))
            assert(#world.locations==2 and #L.VisibleLocations(world)==2)
        ''')

    def test_dungeon_read_uses_matching_annals_entrance(self):
        self.lua.execute('''
            function IsInInstance() return true,'party' end
            function GetInstanceInfo() return 'Old Vault','party',nil,nil,nil,nil,nil,42 end
            local visit={instanceName='Old Vault',instanceID=42,mapID=102,zone='Synthetic hills',x=2700,y=6100}
            ns.AnnalsController={tracking={instanceVisit=visit}}
            local e=writing()
            local p=assert(L.CurrentLocation('read-here'))
            assert(p.instance=='Old Vault' and p.zone==visit.zone and p.x==2700 and p.y==6100)
            assert(j:AddLocation(e.id,p));c:Select(e.id);click(m.detailButtons.locations)
            assert(m.map.displayedMapID==102 and m.map.pins[1]:IsShown())
            assert(m.locationMenu:GetText():find('Old Vault entrance',1,true))
            visit.instanceID=43
            local unknown=assert(L.CurrentLocation('read-here'))
            assert(not unknown.mapID and not unknown.x and unknown.zone=='Old Vault')
            assert(e.locations[1].mapID==102)
        ''')

    def test_empty_location_map_uses_darkened_current_map_without_saving_it(self):
        self.lua.execute('''
            local e=writing();c:Select(e.id);c:SetView('location')
            assert(m.map.available and m.map.subzoneMapID==101 and m.map.emptyShade:IsShown())
            assert(m.map.emptyShade.colorTexture[4]==0.48 and m.map.empty:IsShown())
            assert(m.map.empty.point[1]=='CENTER' and m.map.empty.point[2]==m.map)
            assert(#e.locations==0 and c.state.mapID==nil and not AzerothFieldbookAtlasDB)
            local adapter={Get=function() end,List=function() return {} end,Layer=function() return true end,WeatherText=function() return '' end}
            local atlas=ns.CreateAtlasMap(CreateFrame('Frame'),adapter,function() end,function() end);atlas:Render(101)
            assert(math.abs(atlas:GetWidth()*.65-m.map:GetWidth())<.001 and math.abs(atlas:GetHeight()*.65-m.map:GetHeight())<.001)
            click(m.detailButtons.locations);assert(m.map:IsVisible() and m.map.emptyShade:IsShown())
            mapID=102;m.map:Render();assert(m.map.subzoneMapID==102 and m.map.emptyShade:IsShown())
            -- Explicit map browsing remains usable for deliberate landmark placement.
            c.state.mapID=101;m.map:Render();assert(m.map.subzoneMapID==101 and not m.map.emptyShade:IsShown())
            c.state.mapID=nil;C_Map.GetMapArtLayers=function() end;m.map:Invalidate();m.map:Render()
            assert(not m.map.available and not m.map.emptyShade:IsShown() and m.map.empty:IsShown())
            mapID=nil;m.map:Render();assert(not m.map.available and m.map.empty:IsShown())
            assert(#e.locations==0 and c.state.mapID==nil)
        ''')

    def test_relationships_known_records_missing_safe_and_delete_keeps_evidence(self):
        self.lua.execute('''
            local mystery=assert(j:Create('mystery',{title='Who built it?'}));local evidence=writing('Stone inscription')
            c:Select(mystery.id);c:Relationships();local p=c.panels.links
            p.search:SetText('Stone inscription');p.reason:SetText('Mentions the same emblem');click(p.rows[1].action)
            assert(#mystery.links==1 and mystery.links[1].explanation=='Mentions the same emblem')
            click(p.rows[1].action);assert(#mystery.links==0 and j:Get(evidence.id))
            click(p.rows[1].action);c:ClosePanel();j:Delete(evidence.id)
            c:Relationships();click(p.mode);assert(p.rows[1]:GetText():find('[unavailable]',1,true))
            click(p.rows[1].open);assert(p.message:GetText():find('reference is retained',1,true))
            local other=writing('Other evidence');j:AddLink(mystery.id,{section='lore',id=other.id,label=other.title})
            j:Delete(mystery.id);assert(j:Get(other.id))
        ''')

    def test_report_sources_are_separate_readable_and_mapped_as_reports(self):
        self.lua.execute('''
            local e=writing();e.reports={{sender='Claimed author',receivedFrom='Recorded sender',received=now,sourceTitle='Reported title',
                pages={{number=1,raw='Received text',nature='source',origin='captured',method='displayed',personallyViewed=true}},
                passages={},annotations={notes='Sender chose to share'},references={},
                locations={{zone='Synthetic hills',mapID=102,x=3500,y=4500,meaning='read-here',origin='captured'}}}}
            c:Select(e.id)
            assert(#openMenu(m.sourceMenu).children==3 and not m.reportMenu:IsVisible())
            choose(openMenu(m.sourceMenu),'Page 3')
            assert(not m.pageNext:IsEnabled())
            c:Page(1);assert(m.detailButtons.sources.afbSelected)
            click(m.detailButtons.reports)
            assert(m.reportMenu:IsVisible() and not m.sourceMenu:IsVisible() and not m.pagePrevious:IsShown() and not m.pageNext:IsShown())
            assert(m.reader.text:GetText():find('Sender chose to share',1,true))
            local reports=openMenu(m.reportMenu);assert(#reports.children==2)
            choose(reports,'Report 1 • page 1');assert(c.state.reading[e.id].source=='report:1:page:1')
            assert(m.reader.header:IsVisible() and not m.reader.sourceToggle:IsShown())
            local text=m.reader.header:GetText();assert(text:find('Recorded sender',1,true) and text:find('Claimed author',1,true))
            assert(text:find('Not personally encountered',1,true) and m.reader.text:GetText():find('Received text',1,true))
            assert(e.pages[1].raw:find('First paragraph',1,true) and e.notes=='')
            click(m.detailButtons.locations);click(m.map.pins[1]);assert(m.detailButtons.locations.afbSelected)
            assert(m.locationMenu:GetText():find('Reported location',1,true) and m.locationMenu:GetText():find('Read here',1,true))
            assert(m.reader.text:GetText():find('Recorded sender',1,true) and m.reader.text:GetText():find('Claimed author',1,true))
            click(m.detailButtons.sources);assert(m.reader.text:GetText():find('third page',1,true))
            click(m.detailButtons.reports);assert(m.reader.text:GetText():find('Received text',1,true))
            c:Location(1);assert(not c.panels.location.remove:IsShown())
        ''')

    def test_report_claims_without_recorded_sender_do_not_become_received_from(self):
        self.lua.execute('''
            local e=writing();e.reports={{sender='Payload sender',originalSource='Claimed original observer',received=now,
                sourceTitle='Reported title',pages={{number=1,raw='Received text',nature='source',origin='captured',method='displayed'}},
                passages={},annotations={},references={},locations={}}}
            c:Select(e.id);c:Page(0,'report:1:page:1')
            local text=m.reader.header:GetText()
            assert(text:find('Sender claim: Payload sender',1,true))
            assert(text:find('Claimed original observer',1,true))
            assert(not text:find('Received from Payload sender',1,true))
            c:Page(0,'report:1');text=m.reader.text:GetText()
            assert(text:find('Sender claim: Payload sender',1,true) and text:find('Claimed original observer',1,true))
        ''')

    def test_encounter_dates_are_visible_separate_from_note_updates(self):
        self.lua.execute('''
            local e=writing();e.firstEncounter=now-200;e.lastEncounter=now-100;c:Select(e.id);c:Page(0,'overview')
            local text=m.reader.text:GetText()
            assert(text:find('First encounter',1,true) and text:find('Last encounter',1,true))
            assert(text:find(ns.AtlasUI.Date(e.firstEncounter),1,true) and text:find(ns.AtlasUI.Date(e.lastEncounter),1,true))
            now=now+100;j:Update(e.id,{notes='Later interpretation'});flush()
            assert(e.lastEncounter==now-200)
        ''')

    def test_unsupported_or_malformed_archive_has_visible_preservation_notice(self):
        self.lua.execute('''
            for _,db in ipairs({{schema=999,entries={untouched={raw='Preserve me'}}},{schema=1,entries={broken={title='Malformed'}}}}) do
                local before=snapshot(db);local other=ns.CreateLoreJournal(db)
                local host=ns.CreateFieldbookShell();local book=ns.CreateLoreBook(other,t,host);host:ShowSection('lore')
                local text=book.main.message:GetText()..' '..book.main.empty:GetText()
                assert(text:lower():find('preserv',1,true),'Missing visible saved-data preservation notice')
                if db.schema==999 then assert(snapshot(db)==before and other.readOnly) end
            end
        ''')

    def test_annotation_removal_and_record_delete_require_explicit_action(self):
        self.lua.execute('''
            local e=writing();local p=assert(j:AddPassage(e.id,{raw='Manual note',nature='annotation',origin='manual',method='manual'}))
            c:Select(e.id);c:RemovePassage();local panel=c.panels.removePassage
            local choices=openMenu(panel.choose);choices.children[1].action();assert(#e.passages==1)
            click(panel.confirm);assert(#e.passages==0 and e.pages[1])
            click(m.deleteButton);assert(j:Get(e.id))
            click(m.deleteForm.confirm);assert(not j:Get(e.id))
        ''')

    def test_readonly_reference_adapter_and_all_scale_inheritance(self):
        self.lua.execute('''
            local external={x={name='Known geography'}};local called
            c.references:Register('atlas',{title='Traveller’s Atlas',list=function() return {{key='x',name=external.x.name}} end,
                resolve=function(key) return external[key] and {name=external[key].name} end,
                open=function(key) called=key;return true end})
            local rows=c.references:List('geography');assert(#rows==1 and rows[1].section=='atlas')
            assert(c.references:Open(rows[1]) and called=='x')
            local e=writing();c:Select(e.id);c:SetView('location')
            local root=shell:GetFrame();local w,h=root:GetWidth(),root:GetHeight()
            for _,scale in ipairs({0.5,0.75,1,1.25,1.5}) do root:SetScale(scale);c:Refresh()
                assert(m.map:GetEffectiveScale()==root:GetEffectiveScale() and root:GetWidth()==w and root:GetHeight()==h)
            end
            assert(external.x.name=='Known geography')
        ''')

    def test_widgets_reused_with_shared_reader_and_editors(self):
        self.lua.execute('''
            local e=writing();c:Select(e.id)
            for i=1,2 do
                for _,key in ipairs({'locations','related','overview','sources'}) do click(m.detailButtons[key]) end
                c:Edit(nil,e.id);c:ClosePanel();c:Passage();c:ClosePanel();c:Location();c:ClosePanel()
                c:Relationships();c:ClosePanel();c:RemovePassage();c:ClosePanel()
                if i==1 then count=#objects else assert(#objects==count) end
            end
        ''')


if __name__ == '__main__':
    unittest.main()
