# Twitch Emote Toast

Companion to the unmodified Twitch Emotes v2 addon, tested against the CurseForge release file 9402592 (2 November 2026), interface 16001. The release archive is saved outside AddOns under `CodexBackups/TwitchEmotes-2026-11-29`.

Shows the first recognized emote in each guild or party message as a 64-pixel image with the sender's name. Dungeon instance chat is included; instance raids, public channels, whispers and officer chat do not create popups. Images in ordinary chat remain controlled by Twitch Emotes. This addon only reads received chat events and does not send messages or connect to Twitch.

The popup lasts three seconds, fades for its final half second, and starts at the lower right, above the action bars. There is no sound or queue: at most one popup starts every four seconds, and consecutive repeats of the same emote are suppressed for twelve seconds. Animated images use Twitch Emotes' existing animation metadata. Hidden popup frames do not run animation updates. Locked popups pass mouse clicks through.

- `/emotetoast test`: local preview, sends no chat.
- `/emotetoast unlock`: show a draggable preview; incoming popups pause while positioning.
- `/emotetoast lock`: save/finish positioning.
- `/emotetoast off` or `on`: disable/enable popups independently of chat emotes.
- `/emotetoast reset`: restore the default position.

Settings and position are saved per character in `TwitchEmoteToastDB`. The companion uses only the original addon's emote dictionary and animation helpers; updates that change those interfaces may require an adjustment. Missing emotes require the matching guild emote pack.

Fully exit and restart WoW after installing these new addons and textures. In-game rendering still requires checking with the client; mocked verification cannot confirm the final appearance or client restrictions.

Asset verification found two upstream dictionary issues in release 9402592: `peepoSadPhone` has no bundled image and `peepoHoodie` points to the wrong folder. The original release files are preserved unchanged; these two names can show missing textures. Native Blizzard icon references are supplied by the game archives rather than the addon folder.
