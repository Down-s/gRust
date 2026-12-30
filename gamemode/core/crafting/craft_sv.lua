gRust.CreateConfigValue("grustnet/crafting.speed", 1)
local CRAFTING_SPEED = gRust.GetConfigValue("grustnet/crafting.speed")
local PLAYER = FindMetaTable("Player")
local function GetCraftTime(itemID)
    local register = gRust.GetItemRegister(itemID)
    if not register then return 0 end
    return register:GetCraftTime() / math.max(CRAFTING_SPEED, 0.01)
end

local function StartNextCraft(pl)
    if not pl.CraftStack then return end
    local item = pl.CraftStack[1]
    if not item then return end
    if item.End then return end
    item.End = CurTime() + GetCraftTime(item.Item)
end

function PLAYER:StartCrafting(id, amount)
    if not self:CanCraft(id, amount) then return end
    local itemData = gRust.GetItemRegister(id)
    if not itemData then return end
    local recipe = itemData:GetRecipe()
    for i = 1, #recipe do
        local item = recipe[i]
        self:RemoveItem(item.Item, item.Quantity * amount, ITEM_GENERIC)
    end

    self:AddToCraftQueue(id, amount)
end

util.AddNetworkString("gRust.AddToCraftQueue")
function PLAYER:AddToCraftQueue(id, amount)
    self.CraftStack = self.CraftStack or {}
    local item = gRust.GetItemRegister(id)
    if not item then return end
    local queueItem = {
        Item = item:GetId(),
        Amount = amount,
        Total = amount,
    }

    self.CraftStack[#self.CraftStack + 1] = queueItem
    if #self.CraftStack == 1 then StartNextCraft(self) end
    hook.Run("gRust.CraftQueueUpdated", self)
    net.Start("gRust.AddToCraftQueue")
    net.WriteUInt(item:GetIndex(), gRust.ItemIndexBits)
    net.WriteUInt(amount, 8)
    net.Send(self)
end

util.AddNetworkString("gRust.PopCraftingQueue")
function PLAYER:PopCraftingQueue()
    if not self.CraftStack then return end
    local item = self.CraftStack[1]
    if not item then return end
    local register = gRust.GetItemRegister(item.Item)
    if not register then return end
    self:AddItem(gRust.CreateItem(item.Item, register:GetCraftAmount()), ITEM_CRAFT)
    item.Amount = item.Amount - 1
    if item.Amount <= 0 then
        table.remove(self.CraftStack, 1)
        StartNextCraft(self)
    else
        item.End = CurTime() + GetCraftTime(item.Item)
    end

    hook.Run("gRust.CraftQueueUpdated", self)
    net.Start("gRust.PopCraftingQueue")
    net.WriteFloat(self.CraftStack[1] and self.CraftStack[1].End or 0)
    net.Send(self)
end

util.AddNetworkString("gRust.RemoveFromCraftingQueue")
function PLAYER:RemoveFromCraftingQueue(index)
    if not self.CraftStack then return end
    local item = self.CraftStack[index]
    if not item then return end
    local register = gRust.GetItemRegister(item.Item)
    if not register then return end
    local recipe = register:GetRecipe()
    for i = 1, #recipe do
        local recipeItem = recipe[i]
        self:AddItem(gRust.CreateItem(recipeItem.Item, recipeItem.Quantity * item.Amount), ITEM_GENERIC)
    end

    table.remove(self.CraftStack, index)
    if index == 1 then
        if self.CraftStack[1] then
            self.CraftStack[1].End = nil
            StartNextCraft(self)
        end
    end

    hook.Run("gRust.CraftQueueUpdated", self)
    net.Start("gRust.RemoveFromCraftingQueue")
    net.WriteUInt(index, 8)
    net.Send(self)
end

util.AddNetworkString("gRust.ClearCraftingQueue")
function PLAYER:ClearCraftingQueue()
    self.CraftStack = nil
    hook.Run("gRust.CraftQueueUpdated", self)
    net.Start("gRust.ClearCraftingQueue")
    net.Send(self)
end

util.AddNetworkString("gRust.Craft")
net.Receive("gRust.Craft", function(len, pl)
    if not IsValid(pl) then return end
    local index = net.ReadUInt(gRust.ItemIndexBits)
    local amount = net.ReadUInt(8)
    if amount == 0 then return end
    local item = gRust.GetItemRegisterFromIndex(index)
    if not item then return end
    pl:StartCrafting(item:GetId(), amount)
end)

net.Receive("gRust.RemoveFromCraftingQueue", function(len, pl)
    if not IsValid(pl) then return end
    local index = net.ReadUInt(8)
    pl:RemoveFromCraftingQueue(index)
end)

util.AddNetworkString("gRust.ChangeCraftingQueue")
util.AddNetworkString("gRust.CraftingQueueUpdated")
function PLAYER:ChangeFromCraftingQueue(index)
    if not self.CraftStack then return end
    local item = self.CraftStack[index]
    if not item or index == 1 then return end
    local oldFirst = self.CraftStack[1]
    table.remove(self.CraftStack, index)
    table.insert(self.CraftStack, 1, item)
    if oldFirst then oldFirst.End = nil end
    item.End = CurTime() + GetCraftTime(item.Item)
    hook.Run("gRust.CraftQueueUpdated", self)
    net.Start("gRust.CraftingQueueUpdated")
    net.WriteUInt(index, 8)
    net.WriteFloat(item.End)
    net.Send(self)
end

net.Receive("gRust.ChangeCraftingQueue", function(len, pl)
    if not IsValid(pl) then return end
    local index = net.ReadUInt(8)
    pl:ChangeFromCraftingQueue(index)
end)

net.Receive("gRust.ClearCraftingQueue", function(len, pl)
    if not IsValid(pl) then return end
    pl:ClearCraftingQueue()
end)

hook.Add("Think", "gRust.UpdateCrafting", function()
    for _, pl in player.Iterator() do
        if not IsValid(pl) then continue end
        if not pl:Alive() then continue end
        if not pl.CraftStack then continue end
        local item = pl.CraftStack[1]
        if not item then continue end
        local register = gRust.GetItemRegister(item.Item)
        if not register then continue end
        if not item.End then
            StartNextCraft(pl)
            continue
        end

        if CurTime() >= item.End then pl:PopCraftingQueue() end
    end
end)

hook.Add("PlayerDeath", "gRust.RemoveCraftingQueue", function(pl) pl:ClearCraftingQueue() end)