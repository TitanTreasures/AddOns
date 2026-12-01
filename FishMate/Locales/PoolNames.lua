local _, ns = ...
local data = ns.data

-- Названия косяков на разных языках клиента (по локализации GatherMate2).
-- По ним косяк от игрока с другим языком показывается на вашем, а в сеть уходит
-- английское название - его понимают все версии FishMate.
-- Пропуски не страшны: тогда остаётся название как есть.
data.POOL_NAMES = {
    wreck = { enUS = "Floating Wreckage", ruRU = "Плавающие обломки", deDE = "Treibende Wrackteile", frFR = "Débris flottants",
              esES = "Restos de un naufragio", koKR = "표류하는 잔해", zhCN = "漂浮的残骸", zhTW = "漂浮殘骸" },
    debris = { enUS = "Floating Debris", ruRU = "Плавающий мусор", deDE = "Schwimmende Trümmer", frFR = "Débris flottant",
               esES = "Restos flotando", koKR = "표류하는 파편" },
    oily = { enUS = "Oily Blackmouth School", ruRU = "Косяк масляного черноротика", deDE = "Schwarm öliger Schwarzmaulfische",
             frFR = "Banc de bouches-noires huileux", esES = "Banco de bocanegras grasos", koKR = "기름기 많은 아귀 떼", zhCN = "黑口鱼群" },
    firefin = { enUS = "Firefin Snapper School", ruRU = "Косяк огнеперого луциана", deDE = "Feuerflossenschnapperschwarm",
                frFR = "Banc de lutjans de nagefeu", esES = "Banco de pargos de fuego", koKR = "불지느러미퉁돔 떼", zhCN = "火鳞鳝鱼群" },
    sage = { enUS = "Sagefish School", ruRU = "Косяк шалфокуня", deDE = "Weisenfischschwarm", frFR = "Banc de sagerelles",
             esES = "Banco de sabiolas", koKR = "총명어 떼" },
    gsage = { enUS = "Greater Sagefish School", ruRU = "Косяк большого шалфокуня", deDE = "Großer Schwarm Weisenfische",
              frFR = "Banc de grandes sagerelles", esES = "Banco de sabiolas superior", koKR = "대형 총명어 떼" },
    eel = { enUS = "Stonescale Eel Swarm", ruRU = "Стайка каменного угря", deDE = "Steinschuppenaalschwarm",
            frFR = "Banc d'anguilles pierre-écaille", esES = "Banco de anguilas escama pétrea", koKR = "돌비늘뱀장어 떼" },
    deviate = { enUS = "School of Deviate Fish", ruRU = "Косяк загадочной рыбы", deDE = "Deviatfischschwarm",
                frFR = "Banc de poissons déviants", esES = "Banco de peces descarriados", koKR = "돌연변이 물고기 떼" },
    tasty = { enUS = "School of Tastyfish", ruRU = "Косяк вкуснорыбы", deDE = "Leckerfischschwarm", frFR = "Banc de courbines",
              esES = "Banco de pezricos", koKR = "맛둥어 떼" },
    schooner = { enUS = "Schooner Wreckage", ruRU = "Разбитая шхуна", deDE = "Schiffswrackteile", frFR = "Débris de goélette",
                 esES = "Restos de goleta", koKR = "범선 잔해", zhCN = "帆船残骸" },
    bloodsail = { enUS = "Bloodsail Wreckage", deDE = "Blutsegelwrackteile", frFR = "Débris de la Voile sanglante",
                  esES = "Restos de los Velasangre", koKR = "붉은해적단 잔해", zhCN = "血帆船只残骸" },
    waterlog = { enUS = "Waterlogged Wreckage", deDE = "Treibholzwrackteile", frFR = "Débris trempés",
                 esES = "Restos con marcas de agua", zhCN = "浸水的残骸" },
    elemental = { enUS = "Patch of Elemental Water", ruRU = "Пятно элементарной воды", deDE = "Stelle mit Elementarwasser",
                  frFR = "Remous d'eau élémentaire", koKR = "정기가 흐르는 물 웅덩이" },
    oil = { enUS = "Oil Spill", ruRU = "Нефтяное пятно", deDE = "Ölfleck", frFR = "Nappe de pétrole",
            esES = "Vertido de petróleo", koKR = "떠다니는 기름" },
    muddy = { enUS = "Muddy Churning Waters", frFR = "Eaux troubles et agitées" },
    loily = { enUS = "Lesser Oily Blackmouth School", ruRU = "Малый косяк масляного черноротика",
              deDE = "Kleiner Schwarm öliger Schwarzmaulfische", frFR = "Petit banc de bouches-noires huileux",
              koKR = "소량의 기름기 많은 아귀 떼" },
    lfirefin = { enUS = "Lesser Firefin Snapper School", ruRU = "Малый косяк огнеперого луциана",
                 deDE = "Kleiner Feuerflossenschnapperschwarm", frFR = "Banc clairsemé de lutjans de nagefeu",
                 koKR = "소량의 불지느러미퉁돔 떼" },
    lsage = { enUS = "Lesser Sagefish School", ruRU = "Малый косяк шалфокуня", deDE = "Kleiner Weisenfischschwarm",
              frFR = "Petit banc de sagerelles", koKR = "소량의 총명어 떼" },
    ldebris = { enUS = "Lesser Floating Debris", ruRU = "Малый плавающий мусор", frFR = "Débris flottants inférieurs",
                koKR = "소량의 표류하는 파편" },
}
-- esMX и enGB говорят так же, как esES и enUS
for _, t in pairs(data.POOL_NAMES) do t.esMX = t.esMX or t.esES; t.enGB = t.enGB or t.enUS end
