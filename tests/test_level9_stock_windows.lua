local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test,T,H,finish)

for _, entry in ipairs(W.BOTH) do
    local client,toc=unpack(entry)
    test(client .. " partial source leaves stock window events addon-only", function()
        local source=W.tmpTree({["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"]="",
            ["Interface/AddOns/Blizzard_TrainerUI/Blizzard_TrainerUI.toc"]="## LoadOnDemand: 1\n"})
        T.finally(function() os.execute("rm -rf '" .. source .. "'") end)
        local events={"AUCTION_HOUSE_SHOW","TRAINER_SHOW","MAIL_SHOW","MERCHANT_SHOW"}
        local baseline={}
        W.withState(9,function(ctx)
            for _,event in ipairs(events) do baseline[event]=ctx.fire(event) end
        end,toc,nil,false)
        W.withState(9,function(ctx,st)
            T.eq(st.ensureMailHost,nil)
            T.eq(st.ensureMerchantHost,nil)
            local listener=CreateFrame("Frame")
            listener:SetScript("OnEvent",function() end)
            for _,event in ipairs(events) do
                T.eq(ctx.fire(event),baseline[event],event)
                listener:RegisterEvent(event)
                T.eq(ctx.fire(event),baseline[event]+1,event)
            end
        end,toc,nil,source)
    end)
    test(client .. " pinned trainer opens learns closes and reopens", function()
        local source=H.uiSourceDir(client)
        if not source then return end
        W.withRealData()
        W.withState(9,function(ctx,st)
            local addon="Blizzard_TrainerUI"
            T.eq(C_AddOns.IsAddOnLoaded(addon),false)
            T.eq(rawget(_G,"ClassTrainerFrame"),nil)
            local opens,closes=0,0
            local observer=CreateFrame("Frame")
            observer:RegisterEvent("TRAINER_SHOW")
            observer:RegisterEvent("TRAINER_CLOSED")
            observer:SetScript("OnEvent",function(_,event)
                if event=="TRAINER_SHOW" then
                    opens=opens+1
                    T.ok(ClassTrainerFrame and ClassTrainerFrame:IsVisible())
                else closes=closes+1 end
            end)
            local function services()
                local rows={{name="Fire",category="available",spellID=133,cost=10,icon=136048,requiredLevel=1,description="Fire spell"}}
                if client=="era" then table.insert(rows,1,{name="Spells",category="header",expanded=true}) end
                return rows
            end
            local function open()
                ctx.character({money=100, trainer={open=false,services=services()}})
                OpenTrainer(); ctx.advance(0)
            end
            open()
            local frame=ClassTrainerFrame
            T.ok(frame:IsVisible())
            T.ok(C_AddOns.IsAddOnLoaded(addon))
            T.ok(frame:GetWidth()>250 and frame:GetHeight()>300)
            T.ok(ctx.uiSourceInstalled("ClassTrainerFrame_OnShow"))
            local selected=client=="era" and 2 or 1
            T.eq(GetTrainerSelectionIndex(),selected)
            T.ok(ClassTrainerTrainButton:IsEnabled())
            ClassTrainerTrainButton:Click(); ctx.advance(0)
            T.eq(GetMoney(),90)
            T.eq(ctx.character().trainer.services[selected].category,"used")
            if client=="era" then
                T.eq(GetNumTrainerServices(),1)
                ClassTrainerTrainButton:Click()
                T.eq(GetMoney(),90)
            else T.eq(ClassTrainerTrainButton:IsEnabled(),false) end
            ctx.character({trainer={open=false}}); ctx.advance(0)
            T.eq(frame:IsShown(),false)
            open()
            T.eq(ClassTrainerFrame,frame)
            T.ok(frame:IsVisible())
            CloseTrainer(); ctx.advance(0)
            T.eq(frame:IsShown(),false)
            T.eq(opens,2); T.eq(closes,2)
            T.eq(#(st.frames.templateErrors or {}),0)
            ctx.reload()
            T.eq(C_AddOns.IsAddOnLoaded(addon),false)
            open()
            T.ok(ClassTrainerFrame and ClassTrainerFrame~=frame and ClassTrainerFrame:IsVisible())
            T.ok(ClassTrainerTrainButton:IsEnabled())
        end,toc,nil,source)
    end)
    test(client .. " pinned mail shows inbox and send tabs across sessions", function()
        local source=H.uiSourceDir(client)
        if not source then return end
        W.withRealData()
        W.withState(9,function(ctx,st)
            local frame=MailFrame
            T.ok(frame and not frame:IsShown())
            T.ok(frame:GetWidth()>250 and frame:GetHeight()>300)
            if client=="era" then
                T.eq(frame.Tabs,nil)
            else
                T.eq(frame.Tabs[1], MailFrameTab1)
                T.eq(frame.FocusFrameParent,nil)
                for i=1,16 do T.eq(_G["OpenMailAttachmentButton"..i].ProfessionQualityOverlay,nil) end
            end
            for _, key in ipairs(st.frames.guessedKeysList or {}) do
                T.ok(key~="MailFrame.Tabs" and key~="MailFrame.FocusFrameParent"
                    and not key:match("^OpenMailAttachmentButton%d+%.ProfessionQualityOverlay$"),key)
            end
            T.ok(ctx.uiSourceInstalled("MailFrame_Show"))
            T.ok(ctx.uiSourceInstalled("MailFrameTab_OnClick"))
            local function open(subject)
                ctx.character({money=100,mail={open=true,draft={price=30},{sender="Shop",subject=subject,packageIcon=134327,stationeryIcon=134327,money=0}}})
                ctx.advance(0)
            end
            open("First")
            T.ok(frame:IsVisible() and InboxFrame:IsVisible())
            T.eq(MailItem1Subject:GetText(),"First")
            T.eq(MailItem1Sender:GetText(),"Shop")
            MailFrameTab2:Click()
            T.ok(SendMailFrame:IsVisible() and not InboxFrame:IsVisible())
            T.eq(frame.selectedTab,2)
            MailFrameTab1:Click()
            T.ok(InboxFrame:IsVisible() and not SendMailFrame:IsVisible())
            open("Updated")
            T.eq(MailItem1Subject:GetText(),"Updated")
            CloseMail(); ctx.advance(0)
            T.eq(frame:IsShown(),false)
            open("Again")
            T.eq(MailFrame,frame)
            T.eq(MailItem1Subject:GetText(),"Again")
            T.eq(frame.selectedTab,1)
            T.eq(#(st.frames.templateErrors or {}),0)
            CloseMail(); ctx.advance(0)
            ctx.reload()
            T.ok(MailFrame~=frame and not MailFrame:IsShown())
            open("Reloaded")
            T.ok(MailFrame:IsVisible())
            T.eq(MailItem1Subject:GetText(),"Reloaded")
        end,toc,nil,source)
    end)
    test(client .. " pinned merchant displays stock and purchases across sessions", function()
        local source=H.uiSourceDir(client)
        if not source then return end
        W.withRealData()
        W.withState(9,function(ctx,st)
            local frame=MerchantFrame
            T.ok(frame and not frame:IsShown())
            T.ok(frame:GetWidth()>250 and frame:GetHeight()>300)
            if client=="era" then T.eq(frame.Tabs,nil)
            else
                T.eq(frame.Tabs[1], MerchantFrameTab1)
                T.eq(frame.FocusFrameParent,nil)
            end
            for _, key in ipairs(st.frames.guessedKeysList or {}) do
                T.ok(key~="MerchantFrame.Tabs" and key~="MerchantFrame.FocusFrameParent",key)
            end
            T.ok(ctx.uiSourceInstalled("MerchantFrame_OnLoad"))
            T.ok(ctx.uiSourceInstalled("MerchantFrame_MerchantShow"))
            local function open(name)
                ctx.character({money=100,merchant={items={{id=2589,name=name,price=10,quantity=1,numAvailable=5,texture=132889,
                    link="|Hitem:2589|h[Linen Cloth]|h",quality=1}}}})
                ctx.advance(1/32)
            end
            open("Linen Cloth")
            T.ok(frame:IsVisible())
            T.eq(MerchantItem1Name:GetText(),"Linen Cloth")
            if client=="forever" then
                for i=1,12 do
                    local button=_G["MerchantItem"..i.."ItemButton"]
                    T.eq(button.ProfessionQualityOverlay,nil)
                    T.eq(button.SetItemButtonBorder,nil)
                end
                local button=MerchantBuyBackItemItemButton
                T.eq(button.ProfessionQualityOverlay,nil)
                T.eq(button.SetItemButtonBorder,nil)
                T.ok(ctx.uiSourceInstalled("MerchantFrameItem_UpdateQuality"))
                SetItemButtonBorder(button,[[Interface\Common\WhiteIconFrame]])
                T.ok(button.IconBorder:IsShown())
                SetItemButtonBorder(button)
                T.eq(button.IconBorder:IsShown(),false)
                for _,key in ipairs(st.frames.guessedKeysList or {}) do
                    T.ok(not key:match("^Merchant.*ItemButton%.ProfessionQualityOverlay$")
                        and not key:match("^Merchant.*ItemButton%.SetItemButtonBorder$"),key)
                end
            end
            MerchantItem1ItemButton:Click("RightButton"); ctx.advance(0)
            T.eq(GetMoney(),90)
            T.eq((client=="era" and GetItemCount or C_Item.GetItemCount)(2589),1)
            T.eq(ctx.character().merchant.items[1].numAvailable,4)
            MerchantFrameTab2:Click()
            T.eq(frame.selectedTab,2)
            MerchantFrameTab1:Click()
            T.eq(frame.selectedTab,1)
            open("Changed")
            T.eq(MerchantItem1Name:GetText(),"Changed")
            CloseMerchant(); ctx.advance(0)
            T.eq(frame:IsShown(),false)
            open("Again")
            T.eq(MerchantFrame,frame)
            T.eq(MerchantItem1Name:GetText(),"Again")
            T.eq(#(st.frames.templateErrors or {}),0)
            CloseMerchant(); ctx.advance(0)
            ctx.reload()
            T.ok(MerchantFrame and MerchantFrame~=frame and not MerchantFrame:IsShown())
            open("Reloaded")
            T.ok(MerchantFrame:IsVisible())
            T.eq(MerchantItem1Name:GetText(),"Reloaded")
        end,toc,nil,source)
    end)
end
test("era pinned merchant uses the bag button's XML icon", function()
    local source = H.uiSourceDir("era")
    if not source then return end
    W.withRealData()
    W.withState(9, function(ctx, st)
        ctx.character({ money=150, merchant={items={{id=159, name="Water", price=100}}} })
        T.ok(MerchantFrame:IsVisible() and ContainerFrame1:IsShown())
        local button = ContainerFrame1Item1
        T.ok(button.icon)
        T.eq(GetItemButtonIconTexture(button), button.icon)
        SetItemButtonTexture(button, 134400)
        T.eq(button.icon:GetTexture(), 134400)
        for _, key in ipairs(st.frames.guessedKeysList or {}) do
            T.ok(not key:match("^ContainerFrame%d+Item%d+%.Icon$"), key)
        end
    end, W.ERA, nil, source)
end)
W.finish()
