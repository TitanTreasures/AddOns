-- ExplorersMap: corrections kept by hand, applied on top of the generated data (Data.lua).
-- Zones and areas go by their English names, as in Data.lua. Coordinates are map percentages (0-100),
-- the ones the game shows. They apply to the map art WoW Forever uses.

local _, ns = ...

ns.Fixes = {
	-- areas on the map that the zone's exploration does not ask for: shown in grey, never counted
	optional = {
		["Eastern Plaguelands"] = { ["New Avalon"] = true },
		["Tirisfal Glades"] = { ["Whispering Forest"] = true },
	},

	-- areas whose map piece only exists in the older art: kept anyway (the game still asks for them)
	keep = {
		["Stranglethorn Vale"] = { ["Zul'Gurub"] = true },
	},

	-- map pieces whose file is named after another area than the one they reveal
	rename = {
		["Eastern Plaguelands"] = { ["The Infectis Scar"] = "Pestilent Scar", ["Pestilent Scar"] = "The Infectis Scar" },
	},

	-- where an area is really entered, when the middle of its map piece is 6 or more map units away from
	-- the published place of discovery (see CREDITS.txt). Left alone: Mulgore, whose map WoW Forever
	-- redrew (the pieces match once the published places are scaled to it), and pieces whose middle is
	-- on the place itself while the published one is only its entrance.
	move = {
		["Alterac Mountains"] = {
			["Ruins of Alterac"] = { 36, 54 },
			["Strahnbrad"] = { 62, 43 },
		},
		["Arathi Highlands"] = {
			["Circle of West Binding"] = { 25, 31 },
			["Thandol Span"] = { 44, 87 },
		},
		["Ashenvale"] = {
			["Lake Falathim"] = { 20, 42 },
			["Maestra's Post"] = { 27, 36 },
			["Felfire Hill"] = { 89, 77 },
		},
		["Azshara"] = {
			["Bay of Storms"] = { 56, 59 },
			["The Shattered Strand"] = { 45, 52 },
			["Jagged Reef"] = { 52.2, 12.6 },
			["Legash Encampment"] = { 51, 19 },
			["Ursolan"] = { 44, 27 },
			["Southridge Beach"] = { 47, 66 },
			["The Ruined Reaches"] = { 51, 88 },
		},
		["Badlands"] = {
			["Agmond's End"] = { 47, 70 },
			["Mirage Flats"] = { 30, 69 },
			["Kargath"] = { 4, 46 },
			["Angor Fortress"] = { 43, 30 },
		},
		["Burning Steppes"] = {
			["Terror Wing Path"] = { 93, 45 },
			["The Pillar of Ash"] = { 49, 55 },
		},
		["Desolace"] = {
			["Nijel's Point"] = { 65, 9 },
			["Shadowprey Village"] = { 24, 70 },
			["Gelkis Village"] = { 34, 86 },
		},
		["Dun Morogh"] = {
			["Kharanos"] = { 46, 52 },
			["Anvilmar"] = { 28, 67 },
			["Ironforge"] = { 53, 35 },
		},
		["Duskwood"] = {
			["Raven Hill Cemetery"] = { 20, 42 },
			["Brightwood Grove"] = { 64, 37 },
			["The Darkened Bank"] = { 53, 12 },
		},
		["Dustwallow Marsh"] = {
			["Brackenwall Village"] = { 35, 30 },
		},
		["Eastern Plaguelands"] = {
			["Pestilent Scar"] = { 69, 56 },
			["The Infectis Scar"] = { 50, 63 },
			["The Marris Stead"] = { 26, 73 },
			["Thondroril River"] = { 8, 65 },
			["Corin's Crossing"] = { 56, 61 },
			["The Noxious Glade"] = { 76, 36 },
			["Tyr's Hand"] = { 74, 76 },
			["Darrowshire"] = { 35, 84 },
			["Crown Guard Tower"] = { 36, 69 },
		},
		["Elwynn Forest"] = {
			["Goldshire"] = { 42, 65 },
			["Stormwind City"] = { 32, 48 },
			["Jerod's Landing"] = { 47, 87 },
			["Tower of Azora"] = { 64, 70 },
			["Stone Cairn Lake"] = { 73, 58 },
		},
		["Felwood"] = {
			["Shatter Scar Vale"] = { 42, 40 },
		},
		["Feralas"] = {
			["The Twin Colossals"] = { 46, 18 },
			["The Forgotten Coast"] = { 45, 49 },
		},
		["Hillsbrad Foothills"] = {
			["Dun Garok"] = { 69, 76 },
			["Nethander Stead"] = { 64, 60 },
			["Southpoint Tower"] = { 20, 49 },
		},
		["Loch Modan"] = {
			["North Gate Pass"] = { 24, 18 },
			["The Farstrider Lodge"] = { 80, 62 },
		},
		["Redridge Mountains"] = {
			["Lakeshire"] = { 28, 47 },
			["Lakeridge Highway"] = { 26, 77 },
			["Redridge Canyons"] = { 41, 32 },
			["Alther's Mill"] = { 53, 42 },
			["Render's Valley"] = { 73, 77 },
			["Galardell Valley"] = { 78, 39 },
		},
		["Searing Gorge"] = {
			["Firewatch Ridge"] = { 33, 43 },
			["Blackchar Cave"] = { 22, 80 },
			["Tanner Camp"] = { 71, 70 },
			["Dustfire Valley"] = { 72, 27 },
		},
		["Silithus"] = {
			["The Crystal Vale"] = { 28, 14 },
			["The Scarab Wall"] = { 29, 90 },
			["Hive'Regal"] = { 59, 70 },
			["Twilight Base Camp"] = { 44, 41 },
			["Southwind Village"] = { 65, 47 },
		},
		["Silverpine Forest"] = {
			["Ambermill"] = { 61, 64 },
		},
		["Stranglethorn Vale"] = {
			["Zul'Gurub"] = { 53, 17 },
			["Gurubashi Arena"] = { 30, 48 },
			["Bloodsail Compound"] = { 23, 51 },
			["Ziata'jai Ruins"] = { 41.6, 35.5 },
		},
		["Swamp of Sorrows"] = {
			["Itharius's Cave"] = { 13, 68 },
			["Misty Valley"] = { 14, 36 },
			["The Harborage"] = { 25, 31 },
			["Splinterspear Junction"] = { 17, 51 },
			["The Shifting Mire"] = { 36, 42 },
			["Pool of Tears"] = { 65, 54 },
			["Misty Reed Strand"] = { 94, 48 },
		},
		["Teldrassil"] = {
			["The Oracle Glade"] = { 38, 30 },
			["Wellspring Lake"] = { 42, 40 },
		},
		["Thousand Needles"] = {
			["Splithoof Crag"] = { 41, 39 },
		},
		["Un'Goro Crater"] = {
			["Terror Run"] = { 32, 67 },
		},
		["Western Plaguelands"] = {
			["Darrowmere Lake"] = { 60, 73 },
			["Sorrow Hill"] = { 51, 78 },
			["Thondroril River"] = { 69, 47 },
		},
		["Westfall"] = {
			["Gold Coast Quarry"] = { 32, 43 },
		},
		["Wetlands"] = {
			["Grim Batol"] = { 77, 47 },
			["Mosshide Fen"] = { 58, 53 },
		},
		["Winterspring"] = {
			["Timbermaw Post"] = { 40, 42 },
			["Everlook"] = { 61, 37 },
		},
	},
}
