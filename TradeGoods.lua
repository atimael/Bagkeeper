local _, inv = ...

-- A single client subclass can contain fish, meat and eggs. Other fish are
-- filed as alchemy reagents. Use item IDs so the order also works in other
-- locales and before the client has loaded names and item levels.
local families, tiers, subclasses = {}, {}, {}
local last = 0
local function Family(ids, subclass)
    last = last + 1
    for _, id in ipairs(ids) do families[id] = last end
    if subclass then subclasses[subclass] = last end
    return last
end

-- For materials with a crafting progression, the position in the list is
-- the tier. Item levels alone can be identical across several tiers.
local function Progression(ids, subclass)
    for tier, id in ipairs(ids) do tiers[id] = tier end
    return Family(ids, subclass)
end

-- Tailoring. Keep all raw cloth together before bolts and thread.
local cloth = Progression({2589, 2592, 4306, 4338, 14047, 14256, 14342}, 5)
local bolts = Progression({2996, 2997, 4305, 4339, 14048})
local thread = Progression({2320, 2321, 4291, 8343, 14341})
Progression({3182, 4337, 10285, 14227}) -- spider silks
Family({2324, 2325, 2604, 2605, 4340, 4341, 4342, 6260, 6261, 9210, 10290})

-- Leatherworking
local leather = Progression({2934, 2318, 2319, 4234, 4304, 8170, 12810}, 6)
local hides = Progression({783, 4232, 4235, 8169, 8171})
Progression({4231, 4233, 4236, 8172, 15407}) -- cured hides
Family({4461, 5082, 7428, 8368, 15417, 15419, 17012, 19767, 19768}) -- specialty skins
Family({5784, 5785, 6470, 6471, 7072, 7286, 7287, 7392, 8154, 8165, 8167,
    12607, 15408, 15410, 15412, 15414, 15415, 15416, 20381}) -- scales
Progression({4289, 8150, 15409}) -- salts
Family({4589, 5116, 8168, 15420}) -- feathers
Progression({5635, 8146}) -- claws

-- Mining, smithing and gems
local ore = Progression({2770, 2771, 2775, 2772, 2776, 3858, 7911, 11370, 10620, 18562})
local bars = Progression({2840, 3576, 2841, 2842, 3575, 3859, 3577, 3860, 6037,
    11371, 12359, 12655, 12360, 17771})
local stone = Progression({2835, 2836, 2838, 7912, 12365})
Progression({3470, 3478, 3486, 7966, 12644}) -- grinding stones
Family({2880, 3466, 3857, 18567, 22202, 22203}, 7)
local gems = Family({774, 818, 1206, 1210, 1529, 3864, 7909, 7910, 9262, 11382,
    11754, 12361, 12363, 12364, 12799, 12800, 12809, 18335}, 4)
Progression({5498, 5500, 4611, 7971, 13926}) -- pearls

-- Cooking and fishing, including fish used for oils.
local fish = Family({6291, 6303, 6289, 6317, 6361, 6522, 6358, 21071, 6308, 6359, 6362,
    8365, 21153, 4603, 13422, 13754, 13755, 13756, 13758, 13759, 13760,
    8959, 13888, 13889, 13893})
Progression({5503, 5504, 7974}) -- clam meat
local meat = Family({723, 729, 730, 731, 769, 1015, 1080, 1468, 2251, 2672, 2673, 2674,
    2675, 2677, 2886, 2924, 3172, 3173, 3174, 3404, 3667, 3712, 3730, 3731, 4655,
    5465, 5466, 5467, 5468, 5469, 5470, 5471, 12037, 12184, 12202, 12203, 12204,
    12205, 12206, 12208, 12223, 20424, 21024}, 8)
local eggs = Progression({6889, 3685, 12207})
Progression({2678, 2692, 3713}) -- spices

-- Herbalism and alchemy
Progression({2447, 765, 2449, 785, 2452, 2450, 3820, 2453, 3355, 3369, 3356, 3357,
    3818, 3821, 3358, 3819, 4625, 8831, 8153, 8836, 8838, 8839, 8845, 8846, 13464,
    13463, 13466, 13465, 13467, 13468, 19726}, 9)
Progression({3371, 3372, 8925, 18256}) -- vials
Family({814, 6370, 6371, 3824, 3829, 13423}) -- oils

-- Elemental materials, from basic drops to essences for each element
Progression({7067, 7075, 7076})
Progression({7068, 7077, 7078})
Progression({7070, 7079, 7080})
Progression({7069, 7081, 7082})
Progression({10286, 12803})
Progression({7972, 12808})
Family({12662, 12804, 8151, 8152}, 10)

-- Enchanting, with lesser before greater and small before large at each tier
local dust = Progression({10940, 11083, 11137, 11176, 16204})
Progression({10938, 10939, 10998, 11082, 11134, 11135, 11174, 11175, 16202, 16203})
local shards = Progression({10978, 11084, 11138, 11139, 11177, 11178, 14343, 14344, 20725})
Progression({6217, 6338, 11128, 11144, 16206})
Progression({6218, 6339, 11130, 11145, 16207})
Family({}, 12)

-- Engineering
Progression({4357, 4364, 4377, 10505, 15992}) -- blasting powders
Progression({4361, 4371, 10559, 16000}) -- tubes
Family({4359, 4363, 4375, 4382, 4387, 4389, 4399, 4400, 4404, 7191, 9060, 10558,
    10560, 10561, 15994, 16006, 18631}, 1)
Family({4358, 4360, 4365, 4367, 4370, 4374, 4378, 4380, 4390, 4394, 4398, 10507,
    10514, 10562, 10586, 10646, 15993, 16040, 18641}, 2)
Family({}, 3)

-- A raw catch can be edible, and Waylaid Crates use the Consumable class.
-- Leave cooked fish to the normal food rules.
function inv.IsTradeSupply(id)
    return families[id] == fish or (id >= 248682 and id <= 248699) or (id >= 248702 and id <= 248713)
end

-- New materials can still join the appropriate family by name or subclass.
local suffixes = {
    cloth = cloth, thread = thread, leather = leather, hide = hides, ore = ore, bar = bars,
    stone = stone, meat = meat, egg = eggs, dust = dust, shard = shards,
    snapper = fish, salmon = fish, trout = fish, eel = fish, cod = fish, tuna = fish,
    halibut = fish, mackerel = fish, albacore = fish, herring = fish, squid = fish,
}
local function Fallback(e)
    if e.classID == 3 then return gems end
    if e.classID == 7 then
        local name = e.lname
        if name:find("^bolt of ") then return bolts end
        if name:find("fish$") then return fish end
        local match = suffixes[name:match("(%a+)$")] or subclasses[e.subclassID]
        if match then return match end
    end
    return last + 1 + e.classID * 256 + e.subclassID
end

function inv.TradeOrder(e)
    local id = e.info.itemID
    local kind = families[id] or Fallback(e)
    -- Unranked materials follow any established tiers in their own family.
    -- Never compare item levels directly with positions in a progression.
    return kind, tiers[id] or math.huge
end
