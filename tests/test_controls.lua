local H=require('tests/helper')
package.loaded['ui/widget/container/widgetcontainer']={extend=function(_,t)return t end}
local Plugin=dofile('gdriveshelf.koplugin/main.lua')
local function instance()
 return setmetatable({settings={home='library'},core={state={downloads={},entries={},folders={},sync={pending={},conflicts={}}},jobs={queue={}},transfer={}}},{__index=Plugin})
end
H.test('background activity shows document and progress rather than internal task identifiers',function()
 local p=instance();H.eq(p:downloadActivity(),nil)
 p.core.state.downloads['private-id']={entry={name='Example.cbz'}}
 p.core.jobs.active={key='download:private-id'};p.core.transfer['private-id']={received=50,total=100}
 H.eq(p:downloadActivity(),nil)
 p.core.background_downloads={['private-id']=true}
 local text=p:downloadActivity();assert(text:find('Example.cbz',1,true)and text:find('50%',1,true));assert(not text:find('private-id',1,true))
 p.core.networkState=function()return 'retry'end
 assert(p:downloadActivity():find('Waiting',1,true))
end)
H.test('recursive indexing requires explicit confirmation',function()
 local p=instance();local dialog;local started=0
 p.core.reindexHome=function()started=started+1 end
 p.saveSettings=function()end;p.showIndexScreen=function(_,start)assert(started==0);start()end
 p.confirmation=function(_,options)dialog=options;return options end
 package.loaded['ui/uimanager']={show=function()end}
 p:enableRecursiveIndex();assert(not p.settings.index_enabled and started==0)
 dialog.ok_callback();assert(p.settings.index_enabled and p.settings.index_recursive_confirmed and started==1)
end)
H.test('index status omits 0/0 before discovery and identifies completed counts',function()
 local p=instance()
 p.settings.index_enabled=true
 local status={phase='prepare',discovered=0,done=0,elapsed=0,recent={}}
 p.core.indexStatus=function()return status end
 p.core.networkState=function()return 'online' end
 local text=p:indexScreenText();assert(text:find('Preparing',1,true));assert(not text:find('0/0',1,true))
 status={phase='listing',discovered=20,done=12,elapsed=75,recent={{phase='prepare'}}}
 text=p:indexScreenText()
 assert(text:find('12 checked',1,true) and text:find('20 found',1,true) and text:find('1 min 15 s',1,true))
end)
H.test('turning off indexing overrides a paused checkpoint while keeping the last date',function()
 local p=instance()
 local status={phase='paused',paused=true,discovered=0,done=0,elapsed=0,recent={},checked_at=1700000000}
 p.core.indexStatus=function()return status end
 p.core.networkState=function()return 'online'end
 assert(p:indexSettingsLabel():find('Indexing off',1,true))
 local text=p:indexScreenText()
 assert(text:find('Indexing off',1,true)and not text:find('Indexing paused',1,true))
 assert(text:find(os.date('%d.%m.%Y %H:%M',status.checked_at),1,true))
end)
H.test('transfer shows elapsed time and ETA only while the total and rate are usable',function()
 local p=instance();local e={id='test',name='Test.cbz',size=100}
 p.core.transfer.test={received=50,started=20,sampled=26,samples=3,stage='download'}
 local stage,text,fraction=p:downloadSummary(e)
 H.eq(stage,'Downloading');H.eq(fraction,.5)
 assert(text:find('6 s elapsed',1,true)and text:find('about 6 s left',1,true))
 p.core.networkState=function()return 'sleep'end
 stage,text=p:downloadSummary(e)
 assert(not text:find('left',1,true));H.eq(stage,'Waiting for the device to wake')
end)
H.test('a failed download in the queue offers retry and cancellation instead of opening it',function()
 local p=instance()
 p.core.state.downloads.book={entry={id='book',name='Book.cbz',size=10},error='Network request failed'}
 p.core.networkState=function()return 'retry'end
 p.core.online=function()return true end
 p.core.indexStatus=function()return {}end
 local rows
 p.menu=function(_,_,items)rows=items;return {}end
 p.replaceMenu=function(_,_,items)rows=items end
 local retried,cancelled
 p.core.retryDownload=function(_,id)retried=id end
 p.core.cancelDownload=function(_,id)cancelled=id;p.core.state.downloads[id]=nil end
 local buttons
 p.transferDialog=function(_,_,items)buttons=items;return {}end
 package.loaded['ui/uimanager']={show=function()end,close=function()end}
 p:showQueue()
 assert(rows[3].text:find('Download needs attention',1,true) and not rows[3].text:find('0%',1,true))
 rows[3].callback();H.eq(buttons[1].text,'Retry download');H.eq(buttons[2].text,'Cancel download')
 buttons[1].callback();H.eq(retried,'book')
 rows[3].callback();buttons[2].callback();H.eq(cancelled,'book')
end)
