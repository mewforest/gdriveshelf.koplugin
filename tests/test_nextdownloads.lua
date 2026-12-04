local H=require('tests/helper')
local install=assert(loadfile('gdriveshelf.koplugin/nextdownloads.lua'))()
local UI={show=function(_,dialog)dialog.shown=true end,close=function(_,dialog)dialog.closed=true end,setDirty=function()end}
package.loaded['ui/uimanager']=UI
package.loaded['ui/widget/buttondialog']={new=function(_,dialog)
 function dialog:getButtonById(id)
  for _,row in ipairs(self.buttons)do
   for _,button in ipairs(row)do
    if button.id==id then button.setText=function(b,text)b.text=text end;return button end
   end
  end
 end
 function dialog:addWidget(widget)self.check=widget end
 return dialog
end}
package.loaded['ui/widget/checkbutton']={new=function(_,w)return w end}
local function fixture()
 local folder={id='series',name='Series'}
 local entries={}
 for i=1,14 do entries[i]={id=tostring(i),name='Chapter '..i..'.cbz',parent_id=folder.id}end
 entries[15]={id='outside',name='Chapter 3.cbz',parent_id='other'}
 entries[16]={id='epub',name='Book.epub',parent_id=folder.id}
 local settings={}
 local calls,notifications={},{}
 local core={state={listings={series={complete=true,checked_at=os.time()}},downloads={}},settings=settings,
  cachedList=function()return entries end,online=function()return true end,
  importedMetadata=function()return {}end,resumeChapter=function(_,_,candidates)
   for _,e in ipairs(candidates)do assert(e.id~='epub' and e.id~='outside')end
   return {entry=entries[2],resume=true}
  end,cached=function()end,download=function(_,entry,pool)
   calls[#calls+1]={id=entry.id,pool=pool}
  end}
 local Shelf={core=core,settings=settings,trackAccountWidget=function(_,w)return w end,
  runAction=function(_,fn)return fn()end,saveSettings=function(self) self.saved=(self.saved or 0)+1 end}
 install(Shelf,{message=function(message)notifications[#notifications+1]=message end,problem=function(e)error(e)end})
 return Shelf,folder,calls,entries,notifications
end
H.test('batch picker defaults to five, supports both steps and remembers permanent on accept',function()
 local shelf,folder,calls=fixture()
 local dialog=shelf:showNextChapterDownload(folder)
 local value=dialog:getButtonById('count')
 H.eq(value.text,'5');assert(not dialog.check.checked)
 dialog.buttons[1][5].callback();H.eq(value.text,'10')
 dialog.buttons[1][2].callback();H.eq(value.text,'9')
 dialog.check.checked=true
 dialog.buttons[2][2].callback()
 H.eq(#calls,9);H.eq(calls[1].id,'3');H.eq(calls[9].id,'11')
 H.eq(calls[9].pool,'offline');H.eq(shelf.saved,1)
 local next_dialog=shelf:showNextChapterDownload(folder)
 assert(next_dialog.check.checked)
 next_dialog.check.checked=false
 next_dialog.buttons[2][1].callback()
 H.eq(shelf.saved,1);H.eq(#calls,9);assert(shelf.settings.next_chapters_permanent)
end)
H.test('active chapter and numerical metadata determine the window; cached entries occupy a slot',function()
 local shelf,folder,calls,entries=fixture()
 shelf.activeEntry=function()return entries[4]end
 shelf.core.importedMetadata=function()
  return {chapter_numbers={['Chapter 4.cbz']=1,['Chapter 8.cbz']=2,['Chapter 1.cbz']=3,['Chapter 2.cbz']=4,['Chapter 3.cbz']=5,['Chapter 5.cbz']=6}}
 end
 shelf.core.cached=function(_,id)if id=='8' then return {pool='offline'}end end
 shelf:showNextChapterDownload(folder).buttons[2][2].callback()
 H.eq(#calls,4);H.eq(calls[1].id,'1');H.eq(calls[4].id,'5');H.eq(calls[1].pool,'auto')
end)
H.test('a stale online catalog waits for a full direct listing; a new title starts at one',function()
 local shelf,folder,calls,entries=fixture()
 shelf.core.state.listings.series.checked_at=0
 shelf.core.catalog_folder='library'
 shelf.core.resumeChapter=function()return {entry=entries[1],resume=false}end
 local pending
 shelf.core.folder=function(self,id,_,callback,_,revalidate)
  H.eq(id,folder.id);assert(revalidate)
  self.catalog_folder=id
  pending=callback
  callback({},true)
  return true
 end
 shelf:showNextChapterDownload(folder).buttons[2][2].callback()
 H.eq(#calls,0);H.eq(shelf.core.catalog_folder,'library')
 pending(entries,false)
 H.eq(#calls,5);H.eq(calls[1].id,'1');H.eq(calls[5].id,'5')
end)
