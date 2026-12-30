function gRust.Craft(id, amount)
    local register = gRust.GetItemRegister(id)
    if not register then return end
    net.Start("gRust.Craft")
    net.WriteUInt(register:GetIndex(), gRust.ItemIndexBits)
    net.WriteUInt(tonumber(amount) or 1, 8)
    net.SendToServer()
end

function gRust.RemoveFromCraftingQueue(index)
    net.Start("gRust.RemoveFromCraftingQueue")
    net.WriteUInt(index, 8)
    net.SendToServer()
end

function gRust.ChangeFromCraftingQueue(index)
    net.Start("gRust.ChangeCraftingQueue")
    net.WriteUInt(index, 8)
    net.SendToServer()
end

net.Receive("gRust.AddToCraftQueue", function()
    local index = net.ReadUInt(gRust.ItemIndexBits)
    local amount = net.ReadUInt(8)
    local item = gRust.GetItemRegisterFromIndex(index)
    if not item then return end
    local pl = LocalPlayer()
    pl.CraftQueue = pl.CraftQueue or {}
    pl.CraftCache = pl.CraftCache or {}
    pl.CraftQueue[#pl.CraftQueue + 1] = {
        Item = item:GetId(),
        Amount = amount,
        Total = amount,
    }

    if #pl.CraftQueue == 1 then pl.CraftQueue[1].End = CurTime() + item:GetCraftTime() end
    pl.CraftCache[item:GetId()] = (pl.CraftCache[item:GetId()] or 0) + amount
    hook.Run("gRust.CraftQueueUpdated", pl)
end)

net.Receive("gRust.PopCraftingQueue", function()
    local endTime = net.ReadFloat()
    local pl = LocalPlayer()
    if not pl.CraftQueue then return end
    local queueItem = pl.CraftQueue[1]
    if not queueItem then return end
    queueItem.Amount = queueItem.Amount - 1
    pl.CraftCache[queueItem.Item] = (pl.CraftCache[queueItem.Item] or 0) - 1
    if pl.CraftCache[queueItem.Item] <= 0 then pl.CraftCache[queueItem.Item] = nil end
    if queueItem.Amount <= 0 then table.remove(pl.CraftQueue, 1) end
    if pl.CraftQueue[1] then pl.CraftQueue[1].End = endTime end
    hook.Run("gRust.CraftQueueUpdated", pl)
end)

net.Receive("gRust.RemoveFromCraftingQueue", function()
    local pl = LocalPlayer()
    if not pl.CraftQueue then return end
    local index = net.ReadUInt(8)
    local item = pl.CraftQueue[index]
    if not item then return end
    pl.CraftCache[item.Item] = (pl.CraftCache[item.Item] or 0) - item.Amount
    if pl.CraftCache[item.Item] <= 0 then pl.CraftCache[item.Item] = nil end
    table.remove(pl.CraftQueue, index)
    hook.Run("gRust.CraftQueueUpdated", pl)
end)

net.Receive("gRust.CraftingQueueUpdated", function()
    local index = net.ReadUInt(8)
    local endTime = net.ReadFloat()
    local pl = LocalPlayer()
    if not pl.CraftQueue then return end
    local item = pl.CraftQueue[index]
    if not item then return end
    table.remove(pl.CraftQueue, index)
    table.insert(pl.CraftQueue, 1, item)
    pl.CraftQueue[1].End = endTime
    hook.Run("gRust.CraftQueueUpdated", pl)
end)

net.Receive("gRust.ClearCraftingQueue", function()
    local pl = LocalPlayer()
    pl.CraftQueue = nil
    pl.CraftCache = nil
    hook.Run("gRust.CraftQueueUpdated", pl)
end)

hook.Add("gRust.Loaded", "gRust.CraftQueue", function()
    local notif = gRust.CreateNotification()
    notif:SetIcon(nil)
    notif:SetColor(Color(40, 106, 144))
    notif:SetIconColor(Color(79, 148, 190, 255))
    notif:SetCondition(function()
        local pl = LocalPlayer()
        return pl.CraftQueue and #pl.CraftQueue > 0
    end)

    notif.Update = function(self)
        local pl = LocalPlayer()
        if not pl.CraftQueue then return end
        local queueItem = pl.CraftQueue[1]
        if not queueItem then return end
        local register = gRust.GetItemRegister(queueItem.Item)
        if not register then return end
        if queueItem.Amount > 1 then
            self.Text = string.format("%s (%i)", string.upper(register:GetName()), queueItem.Amount)
        else
            self.Text = string.upper(register:GetName())
        end

        local timeLeft = (queueItem.End or CurTime()) - CurTime()
        self.Side = string.format("%is", math.max(0, math.ceil(timeLeft)))
    end

    notif.PaintOver = function(self, x, y, w, h)
        local rot = math.sin(CurTime() * 1.5) * 360
        local iconPadding = self.IconPadding * gRust.Hud.Scaling
        surface.SetDrawColor(self.IconColor)
        surface.SetMaterial(gRust.GetIcon("gear"))
        surface.DrawTexturedRectRotated(x + h * 0.5, y + h * 0.5, h - iconPadding * 2, h - iconPadding * 2, rot)
    end
end)

local CachedWorkbenchTier = 0
timer.Create("gRust.CacheWorkbenchTier", 1, 0, function()
    local pl = LocalPlayer()
    if IsValid(pl) and pl.GetWorkbenchTier then CachedWorkbenchTier = pl:GetWorkbenchTier() end
end)

local WorkbenchNotificationColors = {
    [1] = {Color(68, 80, 42), Color(139, 206, 2)},
    [2] = {Color(36, 62, 84), Color(3, 122, 204)},
    [3] = {Color(105, 68, 42), Color(204, 93, 7)}
}

hook.Add("gRust.Loaded", "gRust.WorkbenchNotifications", function()
    for i = 1, 3 do
        local cols = WorkbenchNotificationColors[i]
        local workbench = gRust.CreateNotification()
        workbench:SetColor(cols[1])
        workbench:SetIconColor(cols[2])
        workbench:SetTextColor(cols[2])
        workbench:SetCondition(function() return CachedWorkbenchTier == i end)
        workbench.Update = function(self)
            self.Text = "WORKBENCH LEVEL " .. i
            self.Icon = "gear"
        end
    end
end)

function gRust.GetCraftingAmount(id)
    local pl = LocalPlayer()
    if not pl.CraftCache then return 0 end
    return pl.CraftCache[id] or 0
end