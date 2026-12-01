-- FishMate: данные о рецептах блюд из рыбы.
-- Продавцы и ID рецептов - по базе WoW Forever (foreverdb.net), которая пока
-- опирается на данные Classic. Координаты продавцов - Classic, где они известны;
-- для остальных указана зона и ориентир, а "ближайший" считается по центру зоны.
-- Имена NPC - английские: русских имён в источниках нет.

local _, ns = ...
local L = ns.L
local data = ns.data

-- f: "A" - Альянс, "H" - Орда, "N" - нейтральный
data.VENDORS = {
    catherine = { name = "Catherine Leland",   map = 1453, x = 45.8, y = 58.2, f = "A", where = L["каналы, у тренера рыбной ловли"] },
    tansy     = { name = "Tansy Puddlefizz",   map = 1455, x = 47.8, y = 6.6,  f = "A", where = L["Забытая пещера, у тренера рыбной ловли"] },
    kriggon   = { name = "Kriggon Talsone",    map = 1436, x = 36.0, y = 90.0, f = "A", where = L["у маяка"] },
    heldan    = { name = "Heldan Galesong",    map = 1439, x = 36.0, y = 56.0, f = "A", where = L["Аубердин, причал"] },
    khara     = { name = "Khara Deepwater",    map = 1432, f = "A", where = L["дом на западном берегу озера"] },
    stuart    = { name = "Stuart Fleming",     map = 1437, f = "A", where = L["Гавань Менетил, северный причал"] },
    vivianna  = { name = "Vivianna",           map = 1444, x = 31.2, y = 43.4, f = "A", where = L["крепость Перистой Луны"] },
    tharynn   = { name = "Tharynn Bouden",     map = 1429, f = "A", where = L["Златоземье, напротив таверны"] },
    gretta    = { name = "Gretta Ganter",      map = 1426, f = "A", where = L["Каранос"] },
    nyoma     = { name = "Nyoma",              map = 1438, f = "A", where = L["Доланаар"] },
    nessa     = { name = "Nessa Shadowsong",   map = 1438, f = "A", where = L["деревня Рут'теран"] },
    lindea    = { name = "Lindea Rabonne",     map = 1424, f = "A", where = L["Южнобережье, причал"] },

    sewa      = { name = "Sewa Mistrunner",    map = 1456, x = 55.8, y = 47.6, f = "H", where = L["у тренера рыбной ловли"] },
    naal      = { name = "Naal Mistrunner",    map = 1456, x = 51.0, y = 52.8, f = "H", where = L["торговец кулинарией"] },
    shankys   = { name = "Shankys",            map = 1454, x = 69.0, y = 29.0, f = "H", where = L["Аллея Чести, у тренера рыбной ловли"] },
    zansoa    = { name = "Zansoa",             map = 1411, x = 56.0, y = 73.0, f = "H", where = L["деревня Сен'джин"] },
    harn      = { name = "Harn Longcast",      map = 1412, x = 47.0, y = 55.0, f = "H", where = L["деревня Бладхуф"] },
    sheendra  = { name = "Sheendra Tallgrass", map = 1444, x = 74.6, y = 42.8, f = "H", where = L["лагерь Мохаче"] },
    martine   = { name = "Martine Tramblay",   map = 1420, f = "H", where = L["Брилл"] },
    lizbeth   = { name = "Lizbeth Cromwell",   map = 1458, f = "H", where = L["Подгород"] },
    ronald    = { name = "Ronald Burch",       map = 1458, f = "H", where = L["Подгород"] },
    killian   = { name = "Killian Sanatha",    map = 1421, f = "H", where = L["Гробница"] },
    derak     = { name = "Derak Nightfall",    map = 1424, f = "H", where = L["Мельница Таррен"] },
    wulan     = { name = "Wulan",              map = 1443, f = "H", where = L["деревня на юге побережья"] },
    wiktar    = { name = "Wik'Tar",            map = 1440, f = "H", where = L["застава Зорам'гар"] },

    kelsey    = { name = "Kelsey Yance",       map = 1434, x = 28.0, y = 74.4, f = "N", where = L["Пиратская Бухта, здание портовой администрации"] },
    gikkix    = { name = "Gikkix",             map = 1446, x = 66.6, y = 22.1, f = "N", where = L["порт картеля Хитрой Шестеренки"] },
    kilxx     = { name = "Kilxx",              map = 1413, f = "N", where = L["Кабестан"] },
}

-- [ID блюда] = рецепт: ID предмета-рецепта, навык кулинарии, цена у продавца (медь)
data.RECIPES = {
    [6290]  = { recipe = 6325,  skill = 1,   price = 40,    vendors = { "tharynn", "khara", "sewa", "martine", "nyoma", "lizbeth", "catherine", "harn", "gretta" } },
    [787]   = { recipe = 6326,  skill = 1,   price = 40,    vendors = { "martine", "kriggon", "tansy", "zansoa", "nessa" } },
    [4592]  = { recipe = 6328,  skill = 50,  price = 400,   vendors = { "tharynn", "khara", "naal", "nyoma", "lizbeth", "tansy", "killian", "harn" } },
    [5095]  = { recipe = 6368,  skill = 50,  price = 400,   vendors = { "stuart", "shankys", "kilxx", "kriggon", "heldan", "ronald", "catherine", "killian", "zansoa", "nessa" } },
    [4593]  = { recipe = 6330,  skill = 100, price = 1200,  vendors = { "lindea", "derak", "naal", "sewa", "kilxx", "ronald", "catherine" } },
    [4594]  = { recipe = 6369,  skill = 175, price = 2200,  vendors = { "lindea", "kelsey", "stuart", "shankys", "heldan", "lizbeth", "tansy", "wulan", "wiktar" } },
    [8364]  = { recipe = 17062, skill = 175, price = 2200,  vendors = { "lindea", "kelsey", "stuart", "shankys", "heldan", "lizbeth", "tansy", "wulan", "wiktar" } },
    [6887]  = { recipe = 13939, skill = 225, price = 16000, vendors = { "gikkix" } },
    [13927] = { recipe = 13940, skill = 225,                vendors = { "kelsey" } },
    [13930] = { recipe = 13941, skill = 225,                vendors = { "kelsey" } },
    [13928] = { recipe = 13942, skill = 240, price = 16000, vendors = { "gikkix" } },
    [13929] = { recipe = 13943, skill = 240,                vendors = { "kelsey" } },
    [13931] = { recipe = 13945, skill = 250, price = 20000, vendors = { "gikkix" } },
    [13932] = { recipe = 13946, skill = 250, price = 20000, vendors = { "gikkix" } },
    [13933] = { recipe = 13947, skill = 275, price = 20000, vendors = { "vivianna", "sheendra" } },
    [13935] = { recipe = 13949, skill = 275, price = 20000, vendors = { "vivianna", "sheendra" } },
}

-- Где ловится сырая рыба (ориентир по Classic; рядом аддон покажет вашу статистику)
data.FISH_HINTS = {
    [6291]  = L["пресная вода стартовых зон (1-10)"],
    [6303]  = L["море у стартовых зон"],
    [6289]  = L["пресная вода зон 10-25"],
    [6361]  = L["море зон 10-25"],
    [6308]  = L["пресная вода зон 20-35"],
    [6362]  = L["море зон 30-45"],
    [8365]  = L["пресная вода зон 30-45"],
    [4603]  = L["море зон 45+, особенно Танарис"],
    [13754] = L["море зон 40+"],
    [13755] = L["море зон 40+, только зимой"],
    [13756] = L["море зон 40+, только летом"],
    [13758] = L["пресная вода зон 45+"],
    [13759] = L["пресная вода зон 45+, только ночью"],
    [13760] = L["пресная вода зон 45+, только днём"],
    [13888] = L["море зон 50+"],
    [13889] = L["пресная вода зон 50+"],
}

-- Обратные таблицы: блюдо -> сырая рыба, рецепт -> блюдо
data.DISH_TO_RAW, data.RECIPE_TO_DISH = {}, {}
for raw, dish in pairs(data.COOK) do data.DISH_TO_RAW[dish] = raw end
for dish, r in pairs(data.RECIPES) do data.RECIPE_TO_DISH[r.recipe] = dish end
