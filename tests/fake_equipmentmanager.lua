-- Forever Blizzard_FrameXML/{Shared,Mainline}/EquipmentManager.lua.
local st,installed,era=...
if era or not rawget(_G,"EquipmentManager_GetLocationData") then return end
local locked,empty=-1,-2
local equip,unequip,swap=1,2,3
local api={}
local function slots(name)
    if not rawget(_G,name) then
        installed[#installed+1]=name
        _G[name]={}
    end
    return _G[name]
end
local inventory=slots("EQUIPMENTMANAGER_INVENTORYSLOTS")
local bags=slots("EQUIPMENTMANAGER_BAGSLOTS")
for i=KEYRING_CONTAINER,NUM_TOTAL_EQUIPPED_BAG_SLOTS do bags[i]=bags[i] or {} end
local function lastBag()
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS+C_Bank.FetchNumPurchasedBankTabs(Enum.BankType.Character)
end
function api.GetLocationData(location)
    if location<0 then return {} end
    local info={isPlayer=bit.band(location,ITEM_INVENTORY_LOCATION_PLAYER)~=0,
        isBank=bit.band(location,ITEM_INVENTORY_LOCATION_BANK)~=0,
        isBags=bit.band(location,ITEM_INVENTORY_LOCATION_BAGS)~=0}
    if info.isPlayer then location=location-ITEM_INVENTORY_LOCATION_PLAYER
    elseif info.isBank then location=location-ITEM_INVENTORY_LOCATION_BANK end
    if info.isBags then
        location=location-ITEM_INVENTORY_LOCATION_BAGS
        local bag=bit.rshift(location,ITEM_INVENTORY_BAG_BIT_OFFSET)
        location=location-bit.lshift(bag,ITEM_INVENTORY_BAG_BIT_OFFSET)
        info.bag=bag+(info.isBank and ITEM_INVENTORY_BANK_BAG_OFFSET or 0)
    end
    info.slot=location
    return info
end
function api.UpdateFreeBagSpace()
    for i=KEYRING_CONTAINER,lastBag() do
        local _,family=C_Container.GetContainerNumFreeSlots(i)
        local free=C_Container.GetContainerFreeSlots(i)
        if not free then bags[i]=nil
        else
            local bag=bags[i] or {}
            bags[i]=bag
            for slot,value in pairs(bag) do if value==empty then bag[slot]=nil end end
            if family==0 then
                for _,slot in ipairs(free) do if not bag[slot] then bag[slot]=empty end end
            end
        end
    end
end
function api.OnEvent(self,event,id,slot)
    if event=="ITEM_UNLOCKED" then
        if not slot then inventory[id]=nil
        elseif bags[id] then bags[id][slot]=nil end
    elseif event=="BANKFRAME_OPENED" or event=="BANKFRAME_CLOSED" then
        st.equipmentAtBank=event=="BANKFRAME_OPENED"
    end
end
function api.EquipItemByLocation(location,dest)
    local info=EquipmentManager_GetLocationData(location)
    ClearCursor()
    if not info.isBags and info.slot==dest then return end
    return {type=GetInventoryItemID("player",dest) and swap or equip,invSlot=dest,
        player=info.isPlayer,bank=info.isBank,bags=info.isBags,slot=info.slot,bag=info.bag}
end
local function drop(slot)
    if not C_PaperDollInfo.CursorCanGoInSlot(slot) or IsInventoryItemLocked(slot) then return false end
    PickupInventoryItem(slot)
    inventory[slot]=locked
    return true
end
function api.EquipContainerItem(action)
    ClearCursor()
    C_Container.PickupContainerItem(action.bag,action.slot)
    if not CursorHasItem() or not drop(action.invSlot) then return false end
    bags[action.bag][action.slot]=action.invSlot
    return true
end
function api.EquipInventoryItem(action)
    ClearCursor()
    PickupInventoryItem(action.slot)
    if not drop(action.invSlot) then return false end
    inventory[action.slot]=locked
    return true
end
function api.UnequipItemInSlot(slot)
    if GetInventoryItemID("player",slot) then return {type=unequip,invSlot=slot} end
end
function api.PutItemInInventory(action)
    if not CursorHasItem() then return end
    EquipmentManager_UpdateFreeBagSpace()
    for bag=0,st.equipmentAtBank and lastBag() or NUM_TOTAL_EQUIPPED_BAG_SLOTS do
        local first
        for slot,flag in pairs(bags[bag] or {}) do
            if flag==empty and (not first or slot<first) then first=slot end
        end
        if first then
            bags[bag][first]=locked
            if bag==0 then PutItemInBackpack()
            elseif bag<=NUM_TOTAL_EQUIPPED_BAG_SLOTS then
                -- The harness's bag inventory IDs differ from Forever's CONTAINER_BAG_OFFSET.
                PutItemInBag(C_Container.ContainerIDToInventoryID(bag))
            else C_Container.PickupContainerItem(bag,first) end
            if action then action.bag,action.slot=bag,first end
            return true
        end
    end
    ClearCursor()
    UIErrorsFrame:AddMessage(ERR_EQUIPMENT_MANAGER_BAGS_FULL,1,0.1,0.1,1)
end
function api.GetItemInfoByLocation(location)
    local data=EquipmentManager_GetLocationData(location)
    if not next(data) then return end
    local bag,slot=data.bag,data.slot
    local id,name,texture,count,dur,max,kind,lock,start,duration,enabled,tooltip,quality,bound,_
    if data.isBags then
        id=C_Container.GetContainerItemID(bag,slot)
        name,_,_,_,_,_,_,_,kind=C_Item.GetItemInfo(id)
        local info=C_Container.GetContainerItemInfo(bag,slot)
        texture,count,lock,quality,bound=info.iconFileID,info.stackCount,info.isLocked,info.quality,info.isBound
        start,duration,enabled=C_Container.GetContainerItemCooldown(bag,slot)
        dur,max=C_Container.GetContainerItemDurability(bag,slot)
        tooltip=function() GameTooltip:SetBagItem(bag,slot) end
    else
        id,bound=GetInventoryItemID("player",slot),true
        name,_,_,_,_,_,_,_,kind,texture=C_Item.GetItemInfo(id)
        if texture then
            count=GetInventoryItemCount("player",slot)
            dur,max=GetInventoryItemDurability(slot)
            start,duration,enabled=GetInventoryItemCooldown("player",slot)
            quality=GetInventoryItemQuality("player",slot)
        end
        tooltip=function() GameTooltip:SetInventoryItem("player",slot) end
    end
    return id,name,texture,count,dur,max,kind,lock,start,duration,enabled,tooltip,quality,nil,bound
end
function api.EquipSet(id)
    if C_EquipmentSet.EquipmentSetContainsLockedItems(id) or UnitCastingInfo("player") then
        UIErrorsFrame:AddMessage(ERR_CLIENT_LOCKED_OUT,1,0.1,0.1,1)
        return
    end
    C_EquipmentSet.UseEquipmentSet(id)
end
function api.RunAction(action)
    local dest=action.invSlot
    if UnitAffectingCombat("player") and not INVSLOTS_EQUIPABLE_IN_COMBAT[dest] then return true end
    EquipmentManager_UpdateFreeBagSpace()
    action.run=true
    if action.type==equip or action.type==swap then
        if not action.bags then return EquipmentManager_EquipInventoryItem(action) end
        local worn=dest and GetInventoryItemID("player",dest)
        local pending=EquipmentManager_EquipContainerItem(action)
        if pending and not worn then bags[action.bag][action.slot]=empty end
        return pending
    elseif action.type==unequip then
        ClearCursor()
        if IsInventoryItemLocked(dest) then return end
        PickupInventoryItem(dest)
        return EquipmentManager_PutItemInInventory(action)
    end
end
-- Source loading can retain private reservation tables and bank state.
local shared={OnEvent=true,PutItemInInventory=true,RunAction=true,UpdateFreeBagSpace=true,EquipInventoryItem=true,EquipContainerItem=true}
for name,fn in pairs(api) do
    local path="EquipmentManager_"..name
    if st.generated[path] and _G[path]==st.generated[path] or shared[name] and st.installedFrom[path]=="blizzard-ui" then
        installed[#installed+1]=path
        _G[path]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_equipmentmanager.lua"
    end
end
local manager=EquipmentManager or CreateFrame("Frame","EquipmentManager")
manager:SetScript("OnEvent",EquipmentManager_OnEvent)
for _,event in ipairs({"ITEM_UNLOCKED","BANKFRAME_OPENED","BANKFRAME_CLOSED"}) do manager:RegisterEvent(event) end
