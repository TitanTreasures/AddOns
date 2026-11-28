local _, ns = ...

-- /bis (or /flbis, if another addon owns /bis) opens or closes the window;
-- /bis settings opens it on the Settings panel; /bis news shows What's new;
-- /bis minimap shows or hides the minimap button. Everything else is set in
-- the window.
SLASH_FOREVERLEVELINGBIS1 = "/bis"
SLASH_FOREVERLEVELINGBIS2 = "/flbis"
SlashCmdList.FOREVERLEVELINGBIS = function(msg)
    msg = msg and msg:lower() or ""
    if msg:match("^%s*settings") then
        ns.Settings.Show()
    elseif msg:match("^%s*news") then
        ns.WhatsNew.Show()
    elseif msg:match("^%s*minimap") then
        ns.Minimap.Toggle()
    else
        ns.UI.Toggle()
    end
end
