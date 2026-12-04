local Catalog=require('gdriveshelf/catalog')
local Library=require('gdriveshelf/library')
local I18N=require('gdriveshelf/i18n')
local tr,F=I18N.gettext,I18N.format

local function nextChapters(core,folder,entries,active,count)
 local chapters,candidates={},{}
 local sidecars=Library.matchedSidecars(entries,folder.id)
 for _,entry in ipairs(entries)do
  if entry.parent_id==folder.id and Library.supported(entry) and Catalog.kind(entry,core.state)=='comics'then
   chapters[#chapters+1]=entry
   candidates[#candidates+1]=entry
   if sidecars[entry.id]then candidates[#candidates+1]=sidecars[entry.id]end
  end
 end
 local numbers=core:importedMetadata(entries).chapter_numbers
 chapters=Library.ordered(chapters,'natural',false,core.natural,numbers)
 local first=1
 local resume=core:resumeChapter(folder.id,candidates,nil,true)
 if resume and resume.entry then
  for i,entry in ipairs(chapters)do
   if entry.id==resume.entry.id then first=i+(resume.resume and 1 or 0);break end
  end
 end
 if active and active.parent_id==folder.id then
  for i,entry in ipairs(chapters)do
   if entry.id==active.id then first=i+1;break end
  end
 end
 local result={}
 for i=first,math.min(first+count-1,#chapters)do result[#result+1]=chapters[i]end
 return result
end

return function(Shelf,env)
 function Shelf:showNextChapterDownload(folder)
  local UI=require('ui/uimanager')
  local core=self.core
  local count,dialog,permanent=5
  local function step(delta)
   return {text=(delta>0 and '+'or '−')..math.abs(delta),callback=function()
    count=math.max(1,math.min(1000,count+delta))
    local value=dialog:getButtonById('count')
    value:setText(tostring(count),value.width)
    UI:setDirty(dialog,'ui')
   end}
  end
  local function download(entries)
   if self.core~=core or core.retired then return end
   local active=self.activeEntry and self:activeEntry()
   local chapters=nextChapters(core,folder,entries,active,count)
   if #chapters==0 then env.message(tr('No next chapters found in this folder'));return end
   local pool=permanent.checked and 'offline' or 'auto'
   local added=0
   for _,entry in ipairs(chapters)do
    local cached=core:cached(entry.id)
    local queued=core.state.downloads[entry.id]
    local already_queued=queued and queued.automatic==false
      and (queued.pool==pool or queued.pool=='offline')
    if (cached and pool=='offline' and cached.pool~='offline') or (not cached and not already_queued) then
     core:download(entry,pool)
     added=added+1
    end
   end
   self.settings.next_chapters_permanent=permanent.checked
   self:saveSettings()
   if added==0 then env.message(F('The next %d chapters are already downloaded or queued',#chapters))
   else env.message(F('Chapters added to the queue or kept offline: %d',added))end
  end
  local function confirm()
   UI:close(dialog)
   if self.core~=core or core.retired then return end
   local id=folder.id
   local listing=core.state.listings[id]
   local fresh=listing and listing.complete and not listing.dirty
    and os.time()-(listing.checked_at or 0)<(core.settings.light_mode and 900 or 30)
   if not core:online() or fresh then return download(core:cachedList(id))end
   env.message(tr('Checking folder contents…'))
   local catalog=core.catalog_folder
   local started=core:folder(id,folder.name,function(entries,cached,err)
    if cached or self.core~=core or core.retired then return end
    self:runAction(function()
     if entries then download(entries)else env.problem(err or tr('Could not load the chapter list'))end
    end)
   end,false,true)
   if core.catalog_folder==id then core.catalog_folder=catalog end
   if not started then env.problem(tr('Could not load the chapter list'))end
  end
  dialog=require('ui/widget/buttondialog'):new{
   title=tr('Download next chapters'),title_align='center',
   buttons={
    {step(-5),step(-1),{id='count',text=tostring(count),enabled=false},step(1),step(5)},
    {{text=tr('Cancel'),callback=function()UI:close(dialog)end},
     {text=tr('Download'),callback=function()self:runAction(confirm)end}},
   },
  }
  permanent=require('ui/widget/checkbutton'):new{
   parent=dialog,text=tr('Keep in permanent cache'),checked=self.settings.next_chapters_permanent==true,
  }
  dialog:addWidget(permanent)
  UI:show(self:trackAccountWidget(dialog))
  return dialog
 end
end
