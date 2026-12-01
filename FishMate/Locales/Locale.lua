-- FishMate: локализация.
-- Исходные строки аддона русские; они же служат ключами. Locales/Keys.lua
-- нумерует их, файлы языков дают перевод по номеру. Нет перевода на язык
-- клиента - берётся английский, нет и его - русский оригинал.

local _, ns = ...

local locale = GetLocale and GetLocale() or "ruRU"
if locale == "enGB" then locale = "enUS" end
ns.locale = locale

local index = {}      -- [русская строка] = номер
local current, english

function ns.SetLocaleKeys(keys)
    for i, k in ipairs(keys) do index[k] = i end
end

-- Файл языка вызывает ns.AddLocale("deDE", { [1] = "...", ... })
function ns.AddLocale(code, list)
    if code == locale then current = list end
    if code == "enUS" then english = list end
end

-- Слова в названиях косяков на языке клиента (только для поиска, не для показа)
ns.poolWords = {}
function ns.AddPoolWords(code, list)
    if code == locale or (code == "esES" and locale == "esMX") then
        for _, w in ipairs(list) do table.insert(ns.poolWords, w) end
    end
end

ns.L = setmetatable({}, {
    __index = function(t, key)
        local value = key
        if locale == "ruRU" then
            -- в кириллическом шрифте игры нет знака "~" (рисуется как черта сверху)
            value = (key:gsub("~", "ок. "))
        else
            local i = index[key]
            if i then value = (current and current[i]) or (english and english[i]) or key end
        end
        rawset(t, key, value)
        return value
    end,
})
