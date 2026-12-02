
local mod = RegisterMod("Mimics", 1)
local game = Game()

local ID = Isaac.GetEntityTypeByName("Red mimic")
local VARIANT = Isaac.GetEntityVariantByName("Red mimic")

local BULLET_SPEED = 12
local MAX_DISTANCE = 150
local MIMIC_CHANCE = 10 -- 10 % de chances

-- Correspondance coffre natif / variant du Mimic
local CHEST_TO_MIMIC = {
    [PickupVariant.PICKUP_CHEST] = 1,
    [PickupVariant.PICKUP_LOCKEDCHEST] = 2,
    [PickupVariant.PICKUP_REDCHEST] = 3,
    [PickupVariant.PICKUP_SPIKEDCHEST] = 4,
    [PickupVariant.PICKUP_ETERNALCHEST] = 5,
    [PickupVariant.PICKUP_MEGACHEST] = 6
}
-- Correspondance Mimic / coffre natif
local CHEST_VARIANTS = {
    [1] = PickupVariant.PICKUP_CHEST,
    [2] = PickupVariant.PICKUP_LOCKEDCHEST,
    [3] = PickupVariant.PICKUP_REDCHEST,
    [4] = PickupVariant.PICKUP_SPIKEDCHEST,
    [5] = PickupVariant.PICKUP_ETERNALCHEST,
    [6] = PickupVariant.PICKUP_MEGACHEST
}
function mod:ReplaceChest(pickup)

    local mimicVariant = CHEST_TO_MIMIC[pickup.Variant]

    -- Ce n'est pas un coffre concerné
    if not mimicVariant then
        return
    end

    -- Ne pas remplacer les coffres générés à la mort d'un Mimic
    if pickup.SpawnerType == ID then
        return
    end

    -- Tirage aléatoire
    local rng = RNG()
    rng:SetSeed(pickup.InitSeed, 35)

    if rng:RandomInt(100) >= MIMIC_CHANCE then
        return
    end

    -- Remplacement du coffre
    Isaac.Spawn(
        ID,
        mimicVariant,
        0,
        pickup.Position,
        pickup.Velocity,
        pickup.SpawnerEntity
    )

    pickup:Remove()
end

mod:AddCallback(
    ModCallbacks.MC_POST_PICKUP_INIT,
    mod.ReplaceChest
)
-- Initialisation
function mod:MimicInit(mimic)
    local data = mimic:GetData()

    data.isJumping = false
    data.aiState = "INIT"
    data.jumpStreak = 0

    mimic:GetSprite():Play("Appear", true)
end

mod:AddCallback(ModCallbacks.MC_POST_NPC_INIT, mod.MimicInit, ID)


-- Gestion des sauts
function mod:TryJump(mimic)
    local data = mimic:GetData()
    local sprite = mimic:GetSprite()

    local chance = math.random(1, data.jumpStreak + 1)

    if chance == 1 then
        data.jumpStreak = data.jumpStreak + 1
        data.aiState = "ATTACK"
        sprite:Play("Jump", true)
    else
        data.jumpStreak = 0
        data.aiState = "HOSTILE"
        data.hostileTimer = 0
        sprite:Play("HostileIdle", true)
    end
end

-- IA
function mod:MimicUpdate(mimic)
    local sprite = mimic:GetSprite()
    local data = mimic:GetData()
    local target = game:GetNearestPlayer(mimic.Position)

    if not target then
        return
    end

    local distSq = mimic.Position:DistanceSquared(target.Position)

    -- IDLE
    if data.aiState == "INIT" then

        if sprite:IsFinished("Appear") then
            sprite:Play("Idle", true)
            data.aiState = "IDLE"
            print("Mimic is now idle")
        end
    
    --Opening
    elseif data.aiState == "IDLE" and distSq <= MAX_DISTANCE * MAX_DISTANCE then
        data.aiState = "OPENING"
        sprite:Play("Open", true)
        print("Mimic is now opening")
    

    -- OPENING
    elseif data.aiState == "OPENING" then

        if sprite:IsFinished("Open") then
            data.aiState = "HOSTILE"
            data.hostileTimer = 0
            sprite:Play("HostileIdle", true)
            print("Mimic is now hostile")
        end
    
    -- HOSTILE
    elseif data.aiState == "HOSTILE" then

        data.hostileTimer = data.hostileTimer + 1

        if data.hostileTimer >= 30 then
            self:TryJump(mimic)
        end

    -- ATTACK
    elseif data.aiState == "ATTACK" then

        -- Début du saut
        if sprite:IsEventTriggered("Jump") then
            data.isJumping = true
            data.attackVector =(target.Position - mimic.Position):Normalized()
        end

        -- Déplacement pendant le saut
        if data.isJumping then
            mimic.GridCollisionClass = EntityGridCollisionClass.GRIDCOLL_WALLS
            print(data.isJumping)
            mimic.Velocity = data.attackVector*BULLET_SPEED
            print(mimic.Velocity)
            
        end

        -- Atterrissage
        if sprite:IsEventTriggered("Land") then
            mimic.GridCollisionClass = EntityGridCollisionClass.GRIDCOLL_GROUND
            data.isJumping = false
            mimic.Velocity = Vector.Zero        

            self:TryJump(mimic)
        end
    end
    
end

mod:AddCallback(ModCallbacks.MC_NPC_UPDATE, mod.MimicUpdate, ID)

-- Mort du Mimic
function mod:MimicDeath(mimic)

    local data = mimic:GetData()

    if data.chestSpawned then
        return
    end

    data.chestSpawned = true

    local chestVariant = CHEST_VARIANTS[mimic.Variant]

    if not chestVariant then
        return
    end

    local chest = Isaac.Spawn(
        EntityType.ENTITY_PICKUP,
        chestVariant,
        0,
        mimic.Position,
        Vector.Zero,
        mimic
    ):ToPickup()

    local player = game:GetNearestPlayer(mimic.Position)

    if player then
        chest:TryOpenChest(player)
    end
end

mod:AddCallback(ModCallbacks.MC_POST_NPC_DEATH, mod.MimicDeath, ID)
