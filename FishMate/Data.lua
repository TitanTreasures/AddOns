-- FishMate: справочные данные.
-- Всё взято из классической игры; в Forever что-то может отличаться,
-- поэтому аддон сверяет данные со статистикой, которую собирает сам.

local _, ns = ...
local data = {}
ns.data = data

-- Заклинание "Рыбная ловля": ранги Classic и ID нового движка (на нём работает Forever)
data.FISHING_SPELLS = {
    [7620] = true, [7731] = true, [7732] = true, [18248] = true,
    [131474] = true, [131476] = true, [131490] = true,
}

-- Номер игрового объекта "Поплавок" (в GUID мягкой цели взаимодействия)
data.BOBBER_ENTRY = "35591"

-- Удочки: класс "Оружие" (2), подкласс "Удочки" (20)
data.POLE_CLASS, data.POLE_SUBCLASS = 2, 20

-- Заклинание "Поиск рыбы" (если есть в Forever)
data.FIND_FISH_SPELL = 43308

-- Приманки: [itemID] = бонус к навыку
data.LURES = {
    [6533] = 100, -- Aquadynamic Fish Attractor
    [6532] = 75,  -- Bright Baubles
    [7307] = 75,  -- Flesh Eating Worm
    [6530] = 50,  -- Nightcrawlers
    [6811] = 50,  -- Aquadynamic Fish Lens
    [6529] = 25,  -- Shiny Bauble
}

-- С какого навыка рыбной ловли приманку можно наложить (без этого игра пишет "не могу использовать")
data.LURE_MIN_SKILL = {
    [6533] = 100, -- Aquadynamic Fish Attractor
    [6532] = 100, -- Bright Baubles
    [7307] = 100, -- Flesh Eating Worm
    [6530] = 50,  -- Nightcrawlers
    [6811] = 50,  -- Aquadynamic Fish Lens
    [6529] = 1,   -- Shiny Bauble
}

-- Рыба для турнира в Тернистой долине (Speckled Tastyfish)
data.TASTYFISH = 19807
data.TASTYFISH_GOAL = 40

-- Базовый навык зоны (Classic). Шанс улова = (навык + бонусы - база) x 1% + 5%,
-- без срывов нужно база + 95. Ключ - uiMapID зоны (в Forever те же, что в Classic).
-- Новые зоны Forever сюда не входят - для них аддон покажет вашу статистику срывов.
data.ZONE_BASE = {
    [1411] = -70, [1412] = -70, [1413] = -20, [1416] = 130, [1417] = 130,
    [1420] = -70, [1421] = -20, [1422] = 205, [1423] = 330, [1424] = 55,
    [1425] = 205, [1426] = -70, [1428] = 330, [1429] = -70, [1430] = 330,
    [1431] = 55,  [1432] = -20, [1433] = 55,  [1434] = 130, [1435] = 130,
    [1436] = -20, [1437] = 55,  [1438] = -70, [1439] = -20, [1440] = 55,
    [1441] = 130, [1442] = 55,  [1443] = 130, [1444] = 205, [1445] = 130,
    [1446] = 205, [1447] = 205, [1448] = 205, [1449] = 205, [1450] = 205,
    [1451] = 330, [1452] = 330, [1453] = -20, [1454] = -20, [1455] = -20,
    [1456] = -20, [1457] = -20, [1458] = -20,
}

-- Сырая рыба -> приготовленное блюдо (1 к 1, без учёта специй и воды)
data.COOK = {
    [6291]  = 6290,  -- Brilliant Smallfish
    [6303]  = 787,   -- Slitherskin Mackerel
    [6289]  = 4592,  -- Longjaw Mud Snapper
    [6308]  = 4593,  -- Bristle Whisker Catfish
    [6361]  = 5095,  -- Rainbow Fin Albacore
    [6362]  = 4594,  -- Rockscale Cod
    [4603]  = 6887,  -- Spotted Yellowtail
    [8365]  = 8364,  -- Mithril Head Trout
    [13754] = 13927, -- Glossy Mightfish
    [13755] = 13928, -- Winter Squid -> Grilled Squid
    [13756] = 13929, -- Summer Bass -> Hot Smoked Bass
    [13758] = 13930, -- Redgill -> Filet of Redgill
    [13759] = 13931, -- Nightfin Snapper -> Nightfin Soup
    [13760] = 13932, -- Sunscale Salmon -> Poached Sunscale Salmon
    [13888] = 13933, -- Darkclaw Lobster -> Lobster Stew
    [13889] = 13935, -- Whitescale Salmon -> Baked Salmon
}

-- Слова в названиях косяков и обломков (сравнение с учётом регистра)
data.POOL_WORDS = {
    "Косяк", "косяк", "Обломки", "обломки", "Пятно", "пятно", "Стая", "стая",
    "School", "school", "Pool", "pool", "Wreckage", "wreckage", "Oily", "oily",
}

-- Имена игровых сообщений: "рыба сорвалась" и "рыба не клюнула" (подсекли рано)
data.ESCAPE_NAMES = { ERR_FISH_ESCAPED = true, FISH_ESCAPED = true, ERR_FISH_GOT_AWAY = true }
data.EARLY_NAMES  = { ERR_FISH_NOT_HOOKED = true, FISH_NOT_HOOKED = true }

-- Слоты рыболовного снаряжения: голова, ноги, кисти рук, правая и левая рука
data.GEAR_SLOTS = { 1, 8, 10, 16, 17 }
