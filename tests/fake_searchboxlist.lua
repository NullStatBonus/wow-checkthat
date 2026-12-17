-- SharedXML search preview controls. Result data comes from the caller.
local st,installed,era=...
local M,element,api={},{},{}
function element:OnEnter() self:GetParent():SetSearchPreviewSelection(self:GetID()) end
function element:OnClick() PlaySound(SOUNDKIT.IG_SPELLBOOK_OPEN) end

function M:OnLoad()
    SearchBoxTemplate_OnLoad(self)
    local function button(template,id)
        local b=CreateFrame("Button",nil,self,template)
        b:SetFrameStrata("DIALOG")
        b:SetFrameLevel(self:GetFrameLevel()+10)
        b:SetID(id)
        b:Hide()
        return b
    end
    local rows={}
    self.searchButtons=rows
    for i=1,math.max(1,self.buttonCount or 5) do
        local b=button(self.buttonTemplate,i)
        rows[i]=b
        if i==1 then
            b:SetPoint("TOPLEFT",self.searchPreviewContainer,"TOPLEFT")
            b:SetPoint("BOTTOMRIGHT",self.searchPreviewContainer,"BOTTOMRIGHT")
        else
            b:SetPoint("TOPLEFT",rows[i-1],"BOTTOMLEFT")
            b:SetPoint("TOPRIGHT",rows[i-1],"BOTTOMRIGHT")
        end
    end
    self.allResultsIndex=#rows+1
    local all=button(self.showAllButtonTemplate,self.allResultsIndex)
    self.showAllResults=all
    all:SetPoint("LEFT",rows[1],"LEFT")
    all:SetPoint("RIGHT",rows[1],"RIGHT")
    all:SetPoint("TOP",rows[#rows],"BOTTOM")
    local bar=self.searchProgress.bar
    bar:SetStatusBarColor(0,.6,0,1)
    bar:SetMinMaxValues(0,1000)
    bar:SetValue(0)
    bar:GetStatusBarTexture():SetDrawLayer("BORDER")
    bar:SetScript("OnHide",function()
        bar:SetValue(0)
        bar.previousResults=nil
    end)
    self.HasStickyFocus=function()
        if era then return DoesAncestryInclude(self,GetMouseFocus and GetMouseFocus() or GetMouseFoci()[1]) end
        return DoesAncestryIncludeAny(self,GetMouseFoci())
    end
    self.selectedIndex=1
end
function M:GetButtons() return self.searchButtons end
function M:GetAllResultsButton() return self.showAllResults end
function M:GetSearchButtonCount() return #self:GetButtons() end
function M:IsSearchPreviewShown() return self.searchPreviewContainer:IsShown() end
function M:SetSearchResultsFrame(frame) self.searchResultsFrame=frame end
function M:OnShow() self:SetFrameLevel(self:GetParent():GetFrameLevel()+10) end
function M:IsTextValidForSearch(text) return #text>=(self.minCharacters or 1) end
function M:IsCurrentTextValidForSearch() return self:IsTextValidForSearch(self:GetText()) end
function M:OnTextChanged()
    SearchBoxTemplate_OnTextChanged(self)
    local text=self:GetText()
    if not self:IsTextValidForSearch(text) then
        self:HideSearchPreview()
        return false,text
    end
    self:SetSearchPreviewSelection(1)
    return true,text
end
function M:HideSearchPreview()
    self.searchProgress:Hide()
    self.showAllResults:Hide()
    for _,b in ipairs(self:GetButtons()) do b:Hide() end
    self.searchPreviewContainer:Hide()
end
function M:HideSearchProgress()
    self.searchProgress:Hide()
    self:FixSearchPreviewBottomBorder()
end
function M:Close()
    self:HideSearchPreview()
    self:ClearFocus()
end
function M:Clear() self.clearButton:Click() end
function M:FixSearchPreviewBottomBorder()
    local last
    if self.showAllResults:IsShown() then last=self.showAllResults
    elseif self.searchProgress:IsShown() then last=self.searchProgress
    else
        for _,b in ipairs(self:GetButtons()) do if b:IsShown() then last=b end end
    end
    if not last then return self:HideSearchPreview() end
    local frame=self.searchPreviewContainer
    frame.botLeftCorner:SetPoint("BOTTOM",last,"BOTTOM",0,-8)
    frame.botRightCorner:SetPoint("BOTTOM",last,"BOTTOM",0,-8)
end
function M:UpdateSearchPreview(finished,loaded,count)
    local progress,all,last=self.searchProgress,self.showAllResults,self.searchButtons[count]
    all:Hide()
    progress:Hide()
    if not finished then
        progress:SetPoint("TOP",last or self,"BOTTOM",0,0)
        progress.loading:SetShown(not loaded)
        progress.bar:SetShown(loaded)
        progress:Show()
    elseif not last then
        all.text:SetText(SEARCH_RESULTS_SHOW_COUNT:format(count))
        all:Show()
    end
    self:FixSearchPreviewBottomBorder()
    self.searchPreviewContainer:Show()
end
local function choice(self,index)
    if index==self.allResultsIndex then return self.showAllResults end
    return self.searchButtons[index]
end
function M:SetSearchPreviewSelection(index)
    local count=0
    for i=1,self.allResultsIndex do
        local row=choice(self,i)
        row.selectedTexture:Hide()
        if row:IsShown() then count=count+1 end
    end
    if count==0 or index>count then index=1 elseif index<1 then index=count end
    self.selectedIndex=index
    choice(self,index).selectedTexture:Show()
end
function M:SetSearchPreviewSelectionToAllResults() self:SetSearchPreviewSelection(self.allResultsIndex) end
function M:OnEnterPressed()
    if self.selectedIndex<0 or self.selectedIndex>self.allResultsIndex then return end
    local row=choice(self,self.selectedIndex)
    if row and row:IsShown() then row:Click() end
    self:HideSearchPreview()
end
function M:OnKeyDown(key)
    if key=="UP" then self:SetSearchPreviewSelection(self.selectedIndex-1)
    elseif key=="DOWN" then self:SetSearchPreviewSelection(self.selectedIndex+1) end
end
function M:OnFocusLost()
    SearchBoxTemplate_OnEditFocusLost(self)
    self:HideSearchPreview()
end
function M:OnFocusGained()
    SearchBoxTemplate_OnEditFocusGained(self)
    if self.searchResultsFrame then self.searchResultsFrame:Hide() end
    self:SetSearchPreviewSelection(1)
end

function api.AutoComplete_OnLoad(box)
    box.maxHeight=5*AutoCompleteButton1:GetHeight()
    AutoCompleteInstructions:SetText("|cffbbbbbb"..PRESS_TAB.."|r")
    box:RegisterEvent("GUILD_ROSTER_UPDATE")
    if not era then
        EventRegistry:RegisterCallback("UI.QueryStickyFocusFrames",function(owner,request)
            request:AddFrame(owner)
        end,box)
    end
end
function api.AutoComplete_GetNumResults(box) return box.numResults end
function api.AutoCompleteEditBox_OnArrowPressed(edit,key)
    if key=="UP" or key=="DOWN" then return AutoComplete_IncrementSelection(edit,key=="UP") end
end
function api.AutoCompleteEditBox_OnKeyDown(edit,key)
    if key=="BACKSPACE" then edit.disallowAutoComplete=true end
end
function api.AutoCompleteEditBox_OnKeyUp(edit,key)
    if key=="BACKSPACE" then edit.disallowAutoComplete=false end
end
function api.AutoCompleteEditBox_AddHighlightedText(edit,text)
    if not edit.autoCompleteSource or not edit.autoCompleteParams then return end
    local current,pos=edit:GetText(),edit:GetUTF8CursorPosition()
    local row=edit.autoCompleteSource(text,1,pos,true,unpack(edit.autoCompleteParams))[1]
    if not row or not row.name then return end
    AutoComplete_Update(edit,current,pos)
    local name=Ambiguate(row.name,edit.autoCompleteContext or "all")
    local result=current=="" and current or name
    edit:SetText(result)
    edit:HighlightText(#current,#result)
    edit:SetCursorPosition(#current)
end
function api.AutoCompleteEditBox_OnChar(edit)
    if edit.addHighlightedText and edit:GetUTF8CursorPosition()==strlenutf8(edit:GetText()) then
        AutoCompleteEditBox_AddHighlightedText(edit,edit:GetText())
    end
end

local function install(target,prefix,methods)
    if not target then return end
    for key,fn in pairs(methods) do
        local path=prefix..key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_searchboxlist.lua"
            installed[#installed+1]=path
        end
    end
end
install(SearchBoxListMixin,"SearchBoxListMixin.",M)
install(SearchBoxListElementMixin,"SearchBoxListElementMixin.",element)
install(_G,"",api)
