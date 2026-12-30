extends RefCounted
## Stable IDs travel over the wire. A path contains multiple independent sets.
const L = preload("res://i18n/catalog.gd")
const Economy = preload("res://economy.gd")
const CLASSIC := 3
const PATHS := [
	"deck.path.frost", "deck.path.green", "deck.path.host", "deck.path.tide",
	"deck.path.fair", "deck.path.arcane", "deck.path.craft", "deck.path.trail"
]
const FAMILIES := [
	"suits.winter", "suits.groves", "suits.assembly",
	"deck.set.brine", "deck.set.fair", "deck.set.glass",
	"deck.set.joiners", "deck.set.dry", "deck.set.rime",
	"deck.set.bees", "deck.set.standard", "deck.set.dock",
	"deck.set.mint", "deck.set.stars", "deck.set.stone",
	"deck.set.falcon", "deck.set.fjord", "deck.set.riparian",
	"deck.set.citadel", "deck.set.coral", "deck.set.spice",
	"deck.set.roots", "deck.set.clock", "deck.set.rain",
	"deck.set.white", "deck.set.canopy", "deck.set.guard",
	"deck.set.isles", "deck.set.guild", "deck.set.mirror",
	"deck.set.bellows", "deck.set.steppe", "deck.set.pack",
	"deck.set.mycelium", "deck.set.wall", "deck.set.whaling",
	"deck.set.bank", "deck.set.comet", "deck.set.ink",
	"deck.set.oasis", "deck.set.sled", "deck.set.vines",
	"deck.set.rams", "deck.set.beacon", "deck.set.charter",
	"deck.set.moon", "deck.set.wind", "deck.set.rangers",
	"deck.set.sleet", "deck.set.marsh", "deck.set.veterans",
	"deck.set.pirates", "deck.set.wagon", "deck.set.alchemy",
	"deck.set.timber", "deck.set.pilgrims", "deck.set.aurora",
	"deck.set.spring", "deck.set.legion", "deck.set.currents",
	"deck.set.harvest", "deck.set.runes", "deck.set.earth",
	"deck.set.desert", "deck.set.snowfield", "deck.set.mushroom",
	"deck.set.council", "deck.set.sails", "deck.set.spires",
	"deck.set.spirits", "deck.set.levers", "deck.set.horizon",
	"deck.set.floes", "deck.set.coppice", "deck.set.vigil",
	"deck.set.anchorage", "deck.set.embassy", "deck.set.weave",
	"deck.set.kiln", "deck.set.outriders", "deck.set.hoardice",
	"deck.set.terraces", "deck.set.rally", "deck.set.breakwater",
	"deck.set.bazaarroad", "deck.set.refuge", "deck.set.treadle",
	"deck.set.homeland", "deck.set.rimework", "deck.set.heirloom",
	"deck.set.cadets", "deck.set.firstsail", "deck.set.timberfair",
	"deck.set.clockstar", "deck.set.stonecut", "deck.set.pathfinders",
	"deck.set.icepact", "deck.set.folks", "deck.set.civic",
	"deck.set.quays", "deck.set.fairsday", "deck.set.echoes",
	"deck.set.posthouse", "deck.set.barters", "deck.set.thaw",
	"deck.set.rescue", "deck.set.bannerlaw", "deck.set.seafoam",
	"deck.set.creditor", "deck.set.mirrors", "deck.set.belltower",
	"deck.set.rangeroad", "deck.set.bluenight", "deck.set.native",
	"deck.set.regiments", "deck.set.grainroute", "deck.set.dutyfree",
	"deck.set.hearthfire", "deck.set.waterwheel", "deck.set.waystone"
]
const BONUSES := [
	"rules.winter_road", "rules.the_forest_wakes", "rules.call_to_arms",
	"deck.bonus.brine", "deck.bonus.fair", "deck.bonus.glass",
	"deck.bonus.joiners", "deck.bonus.dry", "deck.bonus.rime",
	"deck.bonus.bees", "deck.bonus.standard", "deck.bonus.dock",
	"deck.bonus.mint", "deck.bonus.stars", "deck.bonus.stone",
	"deck.bonus.falcon", "deck.bonus.fjord", "deck.bonus.riparian",
	"deck.bonus.citadel", "deck.bonus.coral", "deck.bonus.spice",
	"deck.bonus.roots", "deck.bonus.clock", "deck.bonus.rain",
	"deck.bonus.white", "deck.bonus.canopy", "deck.bonus.guard",
	"deck.bonus.isles", "deck.bonus.guild", "deck.bonus.mirror",
	"deck.bonus.bellows", "deck.bonus.steppe", "deck.bonus.pack",
	"deck.bonus.mycelium", "deck.bonus.wall", "deck.bonus.whaling",
	"deck.bonus.bank", "deck.bonus.comet", "deck.bonus.ink",
	"deck.bonus.oasis", "deck.bonus.sled", "deck.bonus.vines",
	"deck.bonus.rams", "deck.bonus.beacon", "deck.bonus.charter",
	"deck.bonus.moon", "deck.bonus.wind", "deck.bonus.rangers",
	"deck.bonus.sleet", "deck.bonus.marsh", "deck.bonus.veterans",
	"deck.bonus.pirates", "deck.bonus.wagon", "deck.bonus.alchemy",
	"deck.bonus.timber", "deck.bonus.pilgrims", "deck.bonus.aurora",
	"deck.bonus.spring", "deck.bonus.legion", "deck.bonus.currents",
	"deck.bonus.harvest", "deck.bonus.runes", "deck.bonus.earth",
	"deck.bonus.desert", "deck.bonus.snowfield", "deck.bonus.mushroom",
	"deck.bonus.council", "deck.bonus.sails", "deck.bonus.spires",
	"deck.bonus.spirits", "deck.bonus.levers", "deck.bonus.horizon",
	"deck.bonus.floes", "deck.bonus.coppice", "deck.bonus.vigil",
	"deck.bonus.anchorage", "deck.bonus.embassy", "deck.bonus.weave",
	"deck.bonus.kiln", "deck.bonus.outriders", "deck.bonus.hoardice",
	"deck.bonus.terraces", "deck.bonus.rally", "deck.bonus.breakwater",
	"deck.bonus.bazaarroad", "deck.bonus.refuge", "deck.bonus.treadle",
	"deck.bonus.homeland", "deck.bonus.rimework", "deck.bonus.heirloom",
	"deck.bonus.cadets", "deck.bonus.firstsail", "deck.bonus.timberfair",
	"deck.bonus.clockstar", "deck.bonus.stonecut", "deck.bonus.pathfinders",
	"deck.bonus.icepact", "deck.bonus.folks", "deck.bonus.civic",
	"deck.bonus.quays", "deck.bonus.fairsday", "deck.bonus.echoes",
	"deck.bonus.posthouse", "deck.bonus.barters", "deck.bonus.thaw",
	"deck.bonus.rescue", "deck.bonus.bannerlaw", "deck.bonus.seafoam",
	"deck.bonus.creditor", "deck.bonus.mirrors", "deck.bonus.belltower",
	"deck.bonus.rangeroad", "deck.bonus.bluenight", "deck.bonus.native",
	"deck.bonus.regiments", "deck.bonus.grainroute", "deck.bonus.dutyfree",
	"deck.bonus.hearthfire", "deck.bonus.waterwheel", "deck.bonus.waystone"
]
const CARDS := [
	"cards.white_trail", "cards.shore_ice", "cards.ice_drift",
	"cards.sacks_of_seed", "cards.forest_post", "cards.dense_thicket",
	"cards.assembly_bell", "cards.wandering_city", "cards.golden_roofs",
	"deck.card.brine_1", "deck.card.brine_2", "deck.card.brine_3",
	"deck.card.fair_1", "deck.card.fair_2", "deck.card.fair_3",
	"deck.card.glass_1", "deck.card.glass_2", "deck.card.glass_3",
	"deck.card.joiners_1", "deck.card.joiners_2", "deck.card.joiners_3",
	"deck.card.dry_1", "deck.card.dry_2", "deck.card.dry_3",
	"deck.card.rime_1", "deck.card.rime_2", "deck.card.rime_3",
	"deck.card.bees_1", "deck.card.bees_2", "deck.card.bees_3",
	"deck.card.standard_1", "deck.card.standard_2", "deck.card.standard_3",
	"deck.card.dock_1", "deck.card.dock_2", "deck.card.dock_3",
	"deck.card.mint_1", "deck.card.mint_2", "deck.card.mint_3",
	"deck.card.stars_1", "deck.card.stars_2", "deck.card.stars_3",
	"deck.card.stone_1", "deck.card.stone_2", "deck.card.stone_3",
	"deck.card.falcon_1", "deck.card.falcon_2", "deck.card.falcon_3",
	"deck.card.fjord_1", "deck.card.fjord_2", "deck.card.fjord_3",
	"deck.card.riparian_1", "deck.card.riparian_2", "deck.card.riparian_3",
	"deck.card.citadel_1", "deck.card.citadel_2", "deck.card.citadel_3",
	"deck.card.coral_1", "deck.card.coral_2", "deck.card.coral_3",
	"deck.card.spice_1", "deck.card.spice_2", "deck.card.spice_3",
	"deck.card.roots_1", "deck.card.roots_2", "deck.card.roots_3",
	"deck.card.clock_1", "deck.card.clock_2", "deck.card.clock_3",
	"deck.card.rain_1", "deck.card.rain_2", "deck.card.rain_3",
	"deck.card.white_1", "deck.card.white_2", "deck.card.white_3",
	"deck.card.canopy_1", "deck.card.canopy_2", "deck.card.canopy_3",
	"deck.card.guard_1", "deck.card.guard_2", "deck.card.guard_3",
	"deck.card.isles_1", "deck.card.isles_2", "deck.card.isles_3",
	"deck.card.guild_1", "deck.card.guild_2", "deck.card.guild_3",
	"deck.card.mirror_1", "deck.card.mirror_2", "deck.card.mirror_3",
	"deck.card.bellows_1", "deck.card.bellows_2", "deck.card.bellows_3",
	"deck.card.steppe_1", "deck.card.steppe_2", "deck.card.steppe_3",
	"deck.card.pack_1", "deck.card.pack_2", "deck.card.pack_3",
	"deck.card.mycelium_1", "deck.card.mycelium_2", "deck.card.mycelium_3",
	"deck.card.wall_1", "deck.card.wall_2", "deck.card.wall_3",
	"deck.card.whaling_1", "deck.card.whaling_2", "deck.card.whaling_3",
	"deck.card.bank_1", "deck.card.bank_2", "deck.card.bank_3",
	"deck.card.comet_1", "deck.card.comet_2", "deck.card.comet_3",
	"deck.card.ink_1", "deck.card.ink_2", "deck.card.ink_3",
	"deck.card.oasis_1", "deck.card.oasis_2", "deck.card.oasis_3",
	"deck.card.sled_1", "deck.card.sled_2", "deck.card.sled_3",
	"deck.card.vines_1", "deck.card.vines_2", "deck.card.vines_3",
	"deck.card.rams_1", "deck.card.rams_2", "deck.card.rams_3",
	"deck.card.beacon_1", "deck.card.beacon_2", "deck.card.beacon_3",
	"deck.card.charter_1", "deck.card.charter_2", "deck.card.charter_3",
	"deck.card.moon_1", "deck.card.moon_2", "deck.card.moon_3",
	"deck.card.wind_1", "deck.card.wind_2", "deck.card.wind_3",
	"deck.card.rangers_1", "deck.card.rangers_2", "deck.card.rangers_3",
	"deck.card.sleet_1", "deck.card.sleet_2", "deck.card.sleet_3",
	"deck.card.marsh_1", "deck.card.marsh_2", "deck.card.marsh_3",
	"deck.card.veterans_1", "deck.card.veterans_2", "deck.card.veterans_3",
	"deck.card.pirates_1", "deck.card.pirates_2", "deck.card.pirates_3",
	"deck.card.wagon_1", "deck.card.wagon_2", "deck.card.wagon_3",
	"deck.card.alchemy_1", "deck.card.alchemy_2", "deck.card.alchemy_3",
	"deck.card.timber_1", "deck.card.timber_2", "deck.card.timber_3",
	"deck.card.pilgrims_1", "deck.card.pilgrims_2", "deck.card.pilgrims_3",
	"deck.card.aurora_1", "deck.card.aurora_2", "deck.card.aurora_3",
	"deck.card.spring_1", "deck.card.spring_2", "deck.card.spring_3",
	"deck.card.legion_1", "deck.card.legion_2", "deck.card.legion_3",
	"deck.card.currents_1", "deck.card.currents_2", "deck.card.currents_3",
	"deck.card.harvest_1", "deck.card.harvest_2", "deck.card.harvest_3",
	"deck.card.runes_1", "deck.card.runes_2", "deck.card.runes_3",
	"deck.card.earth_1", "deck.card.earth_2", "deck.card.earth_3",
	"deck.card.desert_1", "deck.card.desert_2", "deck.card.desert_3",
	"deck.card.snowfield_1", "deck.card.snowfield_2", "deck.card.snowfield_3",
	"deck.card.mushroom_1", "deck.card.mushroom_2", "deck.card.mushroom_3",
	"deck.card.council_1", "deck.card.council_2", "deck.card.council_3",
	"deck.card.sails_1", "deck.card.sails_2", "deck.card.sails_3",
	"deck.card.spires_1", "deck.card.spires_2", "deck.card.spires_3",
	"deck.card.spirits_1", "deck.card.spirits_2", "deck.card.spirits_3",
	"deck.card.levers_1", "deck.card.levers_2", "deck.card.levers_3",
	"deck.card.horizon_1", "deck.card.horizon_2", "deck.card.horizon_3",
	"deck.card.floes_1", "deck.card.floes_2", "deck.card.floes_3",
	"deck.card.coppice_1", "deck.card.coppice_2", "deck.card.coppice_3",
	"deck.card.vigil_1", "deck.card.vigil_2", "deck.card.vigil_3",
	"deck.card.anchorage_1", "deck.card.anchorage_2", "deck.card.anchorage_3",
	"deck.card.embassy_1", "deck.card.embassy_2", "deck.card.embassy_3",
	"deck.card.weave_1", "deck.card.weave_2", "deck.card.weave_3",
	"deck.card.kiln_1", "deck.card.kiln_2", "deck.card.kiln_3",
	"deck.card.outriders_1", "deck.card.outriders_2", "deck.card.outriders_3",
	"deck.card.hoardice_1", "deck.card.hoardice_2", "deck.card.hoardice_3",
	"deck.card.terraces_1", "deck.card.terraces_2", "deck.card.terraces_3",
	"deck.card.rally_1", "deck.card.rally_2", "deck.card.rally_3",
	"deck.card.breakwater_1", "deck.card.breakwater_2", "deck.card.breakwater_3",
	"deck.card.bazaarroad_1", "deck.card.bazaarroad_2", "deck.card.bazaarroad_3",
	"deck.card.refuge_1", "deck.card.refuge_2", "deck.card.refuge_3",
	"deck.card.treadle_1", "deck.card.treadle_2", "deck.card.treadle_3",
	"deck.card.homeland_1", "deck.card.homeland_2", "deck.card.homeland_3",
	"deck.card.rimework_1", "deck.card.rimework_2", "deck.card.rimework_3",
	"deck.card.heirloom_1", "deck.card.heirloom_2", "deck.card.heirloom_3",
	"deck.card.cadets_1", "deck.card.cadets_2", "deck.card.cadets_3",
	"deck.card.firstsail_1", "deck.card.firstsail_2", "deck.card.firstsail_3",
	"deck.card.timberfair_1", "deck.card.timberfair_2", "deck.card.timberfair_3",
	"deck.card.clockstar_1", "deck.card.clockstar_2", "deck.card.clockstar_3",
	"deck.card.stonecut_1", "deck.card.stonecut_2", "deck.card.stonecut_3",
	"deck.card.pathfinders_1", "deck.card.pathfinders_2", "deck.card.pathfinders_3",
	"deck.card.icepact_1", "deck.card.icepact_2", "deck.card.icepact_3",
	"deck.card.folks_1", "deck.card.folks_2", "deck.card.folks_3",
	"deck.card.civic_1", "deck.card.civic_2", "deck.card.civic_3",
	"deck.card.quays_1", "deck.card.quays_2", "deck.card.quays_3",
	"deck.card.fairsday_1", "deck.card.fairsday_2", "deck.card.fairsday_3",
	"deck.card.echoes_1", "deck.card.echoes_2", "deck.card.echoes_3",
	"deck.card.posthouse_1", "deck.card.posthouse_2", "deck.card.posthouse_3",
	"deck.card.barters_1", "deck.card.barters_2", "deck.card.barters_3",
	"deck.card.thaw_1", "deck.card.thaw_2", "deck.card.thaw_3",
	"deck.card.rescue_1", "deck.card.rescue_2", "deck.card.rescue_3",
	"deck.card.bannerlaw_1", "deck.card.bannerlaw_2", "deck.card.bannerlaw_3",
	"deck.card.seafoam_1", "deck.card.seafoam_2", "deck.card.seafoam_3",
	"deck.card.creditor_1", "deck.card.creditor_2", "deck.card.creditor_3",
	"deck.card.mirrors_1", "deck.card.mirrors_2", "deck.card.mirrors_3",
	"deck.card.belltower_1", "deck.card.belltower_2", "deck.card.belltower_3",
	"deck.card.rangeroad_1", "deck.card.rangeroad_2", "deck.card.rangeroad_3",
	"deck.card.bluenight_1", "deck.card.bluenight_2", "deck.card.bluenight_3",
	"deck.card.native_1", "deck.card.native_2", "deck.card.native_3",
	"deck.card.regiments_1", "deck.card.regiments_2", "deck.card.regiments_3",
	"deck.card.grainroute_1", "deck.card.grainroute_2", "deck.card.grainroute_3",
	"deck.card.dutyfree_1", "deck.card.dutyfree_2", "deck.card.dutyfree_3",
	"deck.card.hearthfire_1", "deck.card.hearthfire_2", "deck.card.hearthfire_3",
	"deck.card.waterwheel_1", "deck.card.waterwheel_2", "deck.card.waterwheel_3",
	"deck.card.waystone_1", "deck.card.waystone_2", "deck.card.waystone_3"
]

# The first three trios use their existing map and combat rules. All following
# rows are three cards, then their set bonus. Values are permanent per copy,
# nested objects pay out on events or require a second path (with_N).
const RULES := [
	[{"harbor": {"food": 3}}, {"navy": 1, "work": {"wood": 1}}, {"trade": 1, "speed": 9}, {"navy": 1, "harbor": {"gold": 2}}], # brine
	[{"market": {"food": 3}}, {"market": {"wood": 3}}, {"gold": 1}, {"market": {"gold": 3}, "trade": 1}], # fair
	[{"new": {"gold": 1}}, {"science": 1}, {"fort": 1, "new": {"wood": 1}}, {"trio": {"squads": 3}, "with_0": {"science": 2}}], # glass
	[{"claim": 4, "build": 16}, {"work": {"wood": 2}}, {"build": 20}, {"build": 24, "city": {"squads": 1}}], # joiners
	[{"speed": 9, "hunger": {"food": 2}}, {"city": {"food": 3}}, {"take": {"moves": 1}, "claim": 3}, {"season": {"moves": 1}, "speed": 13}], # dry
	[{"fort": 1, "with_1": {"growth": 24}}, {"bridge": {"food": 3}, "navy": 1}, {"speed": 13, "take": {"freeze": 15}}, {"draw": {"freeze": 24}, "with_3": {"navy": 1}}], # rime
	[{"growth": 26, "fort": 1}, {"forest": {"gold": 2}}, {"new": {"food": 2}, "speed": 8}, {"field": {"food": 3}, "with_4": {"trade": 2}}], # bees
	[{"repel": {"squads": 1}, "defense": 1}, {"empty": {"squads": 2}}, {"supply": 2}, {"capture": {"squads": 2}, "attack": 1}], # standard
	[{"build": 17, "navy": 1}, {"navy": 2}, {"harbor": {"wood": 2}, "trade": 1}, {"trade": 2, "harbor": {"moves": 1}}], # dock
	[{"pin": {"gold": 1}}, {"mine": 1}, {"take": {"gold": 4}, "build": 15}, {"mine": 1, "pin": {"gold": 2}}], # mint
	[{"academy": {"gold": 2}}, {"claim": 5, "speed": 9}, {"science": 1, "academy": {"food": 2}}, {"science": 1, "with_7": {"claim": 12}}], # stars
	[{"fort": 1}, {"build": 18, "mine": 1}, {"walled": {"wood": 2}}, {"fort": 1, "walled": {"wood": 3}}], # stone
	[{"claim": 7}, {"speed": 14}, {"small": {"squads": 1}, "supply": 1}, {"defense": 1, "season": {"moves": 1}}], # falcon
	[{"harbor": {"freeze": 24}}, {"navy": 1, "with_6": {"siege": 1}}, {"bridge": {"gold": 2}, "trade": 1}, {"harbor": {"freeze": 36}, "navy": 2}], # fjord
	[{"mill": {"wood": 2}, "build": 15}, {"city": {"wood": 2}, "growth": 20}, {"field": {"food": 3}}, {"growth": 40, "field": {"gold": 2}}], # riparian
	[{"defense": 1}, {"walled": {"food": 2}, "supply": 1}, {"work": {"gold": 1}, "siege": 1}, {"defense": 1, "with_6": {"fort": 1}}], # citadel
	[{"harbor": {"gold": 2}}, {"navy": 1, "growth": 24}, {"harbor": {"food": 2}, "supply": 1}, {"navy": 1, "with_1": {"growth": 48}}], # coral
	[{"trade": 1, "take": {"food": 3}}, {"market": {"gold": 2}, "speed": 9}, {"rich": {"wood": 3}}, {"rich": {"moves": 1}, "trade": 2}], # spice
	[{"pit": {"gold": 2}, "science": 1}, {"pit": {"food": 3}}, {"siege": 1, "with_7": {"speed": 13}}, {"mine": 2, "city": {"gold": 2}}], # roots
	[{"build": 16, "repeat": {"gold": 2}}, {"build": 17, "speed": 10}, {"academy": {"wood": 3}}, {"recruit": 1, "work": {"squads": 1}}], # clock
	[{"hunger": {"food": 4}}, {"city": {"food": 2}, "with_1": {"growth": 28}}, {"lost": {"squads": 1}, "growth": 22}, {"growth": 32, "hunger": {"gold": 3}}], # rain
	[{"bridge": {"wood": 2}}, {"science": 1, "new": {"freeze": 10}}, {"defense": 1, "hunger": {"food": 1}}, {"new": {"freeze": 30}, "with_5": {"science": 2}}], # white
	[{"forest": {"wood": 2}, "speed": 9}, {"growth": 32}, {"forest": {"food": 2}, "supply": 1}, {"forest": {"moves": 1}, "growth": 30}], # canopy
	[{"supply": 1, "defend": {"wood": 1}}, {"defend": {"food": 2}, "fort": 1}, {"walled": {"squads": 1, "gold": 1}}, {"repel": {"squads": 1}, "walled": {"food": 1}}], # guard
	[{"growth": 20, "harbor": {"food": 2}}, {"navy": 1, "claim": 4}, {"harbor": {"wood": 2}, "supply": 1}, {"navy": 1, "trade": 2}], # isles
	[{"mill": {"gold": 2}}, {"work": {"food": 2}, "trade": 1}, {"work": {"gold": 2}}, {"work": {"gold": 2}, "build": 19}], # guild
	[{"repeat": {"food": 2}}, {"repeat": {"wood": 2}, "with_0": {"speed": 10}}, {"pin": {"squads": 1}}, {"repeat": {"squads": 2}, "pin": {"gold": 2}}], # mirror
	[{"forest": {"wood": 2}, "siege": 1}, {"siege": 1, "supply": 1}, {"pit": {"wood": 2}, "build": 18}, {"siege": 2, "with_2": {"supply": 2}}], # bellows
	[{"speed": 11, "small": {"food": 2}}, {"new": {"wood": 2}, "claim": 3}, {"city": {"gold": 1}, "speed": 9}, {"claim": 9, "city": {"moves": 1}}], # steppe
	[{"speed": 11, "capture": {"food": 2}}, {"supply": 1, "bridge": {"food": 2}}, {"attack": 1}, {"attack": 1, "capture": {"freeze": 28}}], # pack
	[{"growth": 24, "lost": {"food": 3}}, {"low_wood": {"food": 3}, "forest": {"wood": 1}}, {"forest": {"gold": 1}, "claim": 5}, {"claim": 10, "lost": {"wood": 4}}], # mycelium
	[{"fort": 1, "low_wood": {"wood": 2}}, {"barracks": {"food": 3}}, {"walled": {"squads": 1}}, {"fort": 2, "walled": {"squads": 1}}], # wall
	[{"navy": 1, "food": 1}, {"navy": 1, "walled": {"wood": 1}}, {"trade": 1, "with_0": {"gold": 1}}, {"harbor": {"food": 4}, "with_4": {"gold": 1}}], # whaling
	[{"poor": {"gold": 3}}, {"take": {"gold": 5}, "supply": 1}, {"rich": {"food": 2}, "defense": 1}, {"rich": {"squads": 2}, "gold": 1}], # bank
	[{"siege": 1, "take": {"gold": 2}}, {"mine": 1, "new": {"wood": 1}}, {"trio": {"gold": 3}, "science": 1}, {"siege": 1, "pit": {"squads": 2}}], # comet
	[{"new": {"food": 1}, "science": 1}, {"build": 17, "academy": {"gold": 1}}, {"academy": {"moves": 1}}, {"science": 2, "trio": {"wood": 3}}], # ink
	[{"small": {"food": 3}, "growth": 20}, {"take": {"food": 4}, "growth": 26}, {"low_wood": {"food": 3}, "claim": 4}, {"small": {"gold": 3}, "growth": 36}], # oasis
	[{"speed": 10, "bridge": {"gold": 1}}, {"bridge": {"squads": 1}, "claim": 4}, {"take": {"moves": 1}, "speed": 10}, {"speed": 17, "bridge": {"moves": 1}}], # sled
	[{"field": {"wood": 2}, "fort": 1}, {"field": {"gold": 2}}, {"trade": 1, "field": {"food": 2}}, {"field": {"squads": 2}, "growth": 28}], # vines
	[{"siege": 1, "work": {"wood": 1}}, {"siege": 1, "speed": 9}, {"battery": {"wood": 3}}, {"siege": 2, "capture": {"wood": 3}}], # rams
	[{"fort": 1, "speed": 9}, {"trade": 1, "low_wood": {"wood": 2}}, {"navy": 1, "science": 1}, {"navy": 1, "fort": 1}], # beacon
	[{"pin": {"wood": 2}, "trade": 1}, {"large": {"gold": 2}}, {"city": {"gold": 2}, "claim": 3}, {"trade": 1, "large": {"gold": 3}}], # charter
	[{"repel": {"freeze": 25}, "defense": 1}, {"draw": {"food": 1}, "growth": 22}, {"academy": {"squads": 1}}, {"growth": 40, "academy": {"squads": 2}}], # moon
	[{"mill": {"food": 2}, "speed": 9}, {"food": 1}, {"mill": {"squads": 1}}, {"speed": 15, "mill": {"gold": 3}}], # wind
	[{"claim": 4, "with_3": {"navy": 1}}, {"supply": 1, "speed": 10}, {"defense": 1, "with_1": {"claim": 5}}, {"claim": 8, "fort": 1}], # rangers
	[{"defend": {"wood": 2}, "defense": 1}, {"defend": {"freeze": 18}}, {"fort": 1, "bridge": {"wood": 2}}, {"fort": 1, "defend": {"freeze": 25}}], # sleet
	[{"low_wood": {"wood": 3}, "speed": 9}, {"growth": 24, "city": {"squads": 1}}, {"repel": {"gold": 2}}, {"claim": 8, "repel": {"moves": 1}}], # marsh
	[{"rout": {"squads": 1}}, {"battle": {"gold": 1}, "science": 1}, {"capture": {"gold": 2}, "supply": 1}, {"lost": {"squads": 3}, "recruit": 1}], # veterans
	[{"attack": 1, "with_2": {"navy": 1}}, {"capture": {"gold": 2}}, {"navy": 1, "lost": {"gold": 1}}, {"navy": 1, "battle": {"gold": 1}}], # pirates
	[{"supply": 1, "work": {"food": 1}}, {"supply": 1, "trade": 1}, {"battle": {"food": 2}}, {"supply": 3, "market": {"squads": 2}}], # wagon
	[{"mine": 1, "take": {"wood": 3}}, {"hunger": {"squads": 1}, "growth": 24}, {"low_wood": {"gold": 2}}, {"mine": 1, "low_wood": {"gold": 4}}], # alchemy
	[{"wood": 1}, {"navy": 1, "low_wood": {"wood": 1}}, {"store": {"wood": 3}}, {"wood": 1, "with_1": {"build": 22}}], # timber
	[{"trio": {"moves": 1}}, {"hunger": {"wood": 3}}, {"take": {"food": 3, "wood": 3}}, {"growth": 28, "lost": {"moves": 1}}], # pilgrims
	[{"new": {"freeze": 12}, "growth": 20}, {"pin": {"freeze": 24}}, {"trio": {"food": 3}, "fort": 1}, {"fort": 1, "trio": {"freeze": 60}}], # aurora
	[{"lost": {"wood": 3}, "growth": 20}, {"growth": 24, "build": 17}, {"claim": 4, "forest": {"squads": 1}}, {"growth": 38, "build": 22, "field": {"wood": 2}}], # spring
	[{"barracks": {"squads": 1}}, {"supply": 1, "with_6": {"attack": 1}}, {"rout": {"food": 2}, "speed": 9}, {"attack": 1, "recruit": 1}], # legion
	[{"trade": 1, "science": 1}, {"navy": 1, "take": {"moves": 1}}, {"speed": 9, "with_7": {"trade": 1}}, {"navy": 1, "with_5": {"speed": 15}}], # currents
	[{"mill": {"gold": 1}, "trade": 1}, {"granary": {"gold": 2}}, {"granary": {"squads": 1}, "supply": 1}, {"trade": 1, "granary": {"gold": 3}}], # harvest
	[{"defense": 1, "with_1": {"growth": 22}}, {"pin": {"wood": 2}, "science": 1}, {"repeat": {"moves": 1}}, {"trio": {"squads": 3}, "with_2": {"attack": 1}}], # runes
	[{"claim": 4, "science": 1}, {"claim": 4, "city": {"wood": 2}}, {"build": 17, "fort": 1}, {"claim": 10, "large": {"wood": 3}}], # earth
	[{"trio": {"gold": 2}, "speed": 9}, {"small": {"wood": 3}}, {"trade": 1, "season": {"moves": 1}}, {"speed": 17, "with_4": {"gold": 1}}], # desert
	[{"claim": 5, "pin": {"food": 2}}, {"with_7": {"claim": 5}, "take": {"freeze": 32}}, {"hunger": {"wood": 2}, "defense": 1}, {"bridge": {"squads": 2}, "with_7": {"speed": 13}}], # snowfield
	[{"claim": 4, "growth": 24}, {"lost": {"food": 3}, "repel": {"food": 1}}, {"trio": {"gold": 4}}, {"new": {"gold": 2}, "with_5": {"science": 1}}], # mushroom
	[{"siege": 1, "science": 1}, {"trio": {"squads": 2}}, {"defend": {"gold": 1}, "speed": 11}, {"supply": 2, "defend": {"squads": 2, "food": 1}}], # council
	[{"navy": 1, "new": {"food": 1}}, {"trade": 1, "repeat": {"gold": 1}}, {"claim": 4, "harbor": {"moves": 1}}, {"speed": 13, "navy": 1, "draw": {"wood": 1}}], # sails
	[{"walled": {"gold": 2}}, {"trade": 1, "growth": 24}, {"mine": 1, "with_5": {"science": 1}}, {"gold": 1, "with_6": {"build": 21}}], # spires
	[{"poor": {"food": 3}}, {"low_wood": {"wood": 3}, "growth": 20}, {"empty": {"squads": 1}, "work": {"gold": 1}}, {"repel": {"wood": 3}, "lost": {"squads": 2}}], # spirits
	[{"build": 18, "battery": {"food": 2}}, {"pit": {"gold": 2}, "growth": 22}, {"build": 17, "trade": 1}, {"build": 24, "work": {"gold": 2}, "with_4": {"trade": 1}}], # levers
	[{"small": {"food": 2}, "claim": 4}, {"claim": 4, "large": {"squads": 1}}, {"city": {"moves": 1}}, {"speed": 12, "claim": 7, "large": {"food": 2}}], # horizon
	[{"calm": {"freeze": 24}, "speed": 8}, {"harbor": {"freeze": 18}, "with_3": {"navy": 1}}, {"bridge": {"gold": 2}, "with_4": {"trade": 1}}, {"pact": {"freeze": 35}, "bridge": {"food": 3}}], # floes
	[{"both": {"food": 3}, "growth": 15}, {"solo": {"wood": 2}, "with_6": {"fort": 1}}, {"city": {"wood": 2}, "both": {"gold": 1}}, {"both": {"squads": 1}, "defense": 1}], # coppice
	[{"calm": {"squads": 1}, "food": 1}, {"active": {"food": 3}, "speed": 8}, {"full": {"gold": 2}, "with_6": {"supply": 1}}, {"repel": {"squads": 2}, "calm": {"wood": 2}}], # vigil
	[{"solo": {"gold": 2}, "navy": 1}, {"pact": {"wood": 3}, "trade": 1}, {"calm": {"gold": 1}, "harbor": {"food": 2}}, {"pact": {"gold": 3}, "with_4": {"navy": 2}}], # anchorage
	[{"pact": {"gold": 2}, "science": 1}, {"pact": {"food": 3}, "new": {"wood": 1}}, {"pact": {"wood": 2}, "with_1": {"food": 1}}, {"pact": {"moves": 1}, "trade": 1}], # embassy
	[{"mix": {"gold": 2}, "growth": 15}, {"mix": {"freeze": 20}, "with_0": {"speed": 10}}, {"mix": {"moves": 1}, "new": {"food": 2}}, {"mix": {"squads": 1}, "science": 1}], # weave
	[{"bread": {"food": 3}, "build": 10}, {"solo": {"wood": 2}, "build": 15}, {"market": {"gold": 1}, "bread": {"wood": 3}}, {"bread": {"gold": 3}, "growth": 22}], # kiln
	[{"active": {"gold": 2}, "claim": 4}, {"active": {"food": 3}, "with_2": {"speed": 9}}, {"active": {"moves": 1}, "supply": 1}, {"active": {"squads": 1}, "claim": 6}], # outriders
	[{"bread": {"freeze": 25}, "food": 1}, {"solo": {"freeze": 25}, "defense": 1}, {"calm": {"freeze": 22}, "with_5": {"science": 1}}, {"solo": {"squads": 1}, "bridge": {"wood": 3}}], # hoardice
	[{"pit": {"food": 3}, "both": {"wood": 2}}, {"bread": {"wood": 3}, "growth": 16}, {"pact": {"food": 3}, "with_4": {"trade": 1}}, {"both": {"gold": 2}, "bread": {"food": 4}}], # terraces
	[{"war": {"food": 3}, "speed": 9}, {"war": {"squads": 1}, "empty": {"food": 2}}, {"pact": {"squads": 1}, "defense": 1}, {"war": {"wood": 3}, "attack": 1}], # rally
	[{"war": {"gold": 2}, "navy": 1}, {"calm": {"wood": 3}, "with_1": {"navy": 1}}, {"full": {"wood": 3}, "fort": 1}, {"war": {"freeze": 24}, "harbor": {"squads": 1}}], # breakwater
	[{"mix": {"food": 3}, "trade": 1}, {"both": {"gold": 2}, "market": {"wood": 2}}, {"pact": {"moves": 1}, "with_7": {"trade": 1}}, {"mix": {"gold": 3}, "pact": {"food": 4}}], # bazaarroad
	[{"solo": {"food": 3}, "lost": {"wood": 2}}, {"solo": {"moves": 1}, "speed": 10}, {"solo": {"squads": 1}, "with_2": {"fort": 1}}, {"solo": {"freeze": 30, "gold": 3}}], # refuge
	[{"both": {"wood": 2}, "build": 17}, {"pact": {"wood": 2}, "with_3": {"navy": 1}}, {"calm": {"gold": 2}, "market": {"food": 2}}, {"mix": {"wood": 3}, "trade": 1, "build": 15}], # treadle
	[{"solo": {"moves": 1}, "claim": 5}, {"calm": {"food": 3}, "growth": 18}, {"active": {"wood": 3}, "growth": 16}, {"solo": {"gold": 2}, "active": {"food": 4}}], # homeland
	[{"age": {"freeze": 32}, "build": 14}, {"mix": {"wood": 3}, "with_5": {"science": 1}}, {"active": {"freeze": 25}, "speed": 8}, {"age": {"squads": 2}, "mix": {"freeze": 24}}], # rimework
	[{"age": {"food": 4}, "growth": 16}, {"solo": {"food": 3}, "city": {"gold": 1}}, {"bread": {"gold": 2}, "with_6": {"build": 15}}, {"age": {"moves": 1}, "both": {"food": 4}}], # heirloom
	[{"age": {"squads": 2}, "supply": 1}, {"active": {"wood": 2}, "defense": 1}, {"full": {"gold": 2}, "science": 1}, {"age": {"food": 4}, "war": {"squads": 2}}], # cadets
	[{"age": {"moves": 1}, "navy": 1}, {"active": {"wood": 2}, "with_7": {"claim": 7}}, {"mix": {"food": 3}, "harbor": {"gold": 1}}, {"age": {"wood": 4}, "trade": 1, "speed": 12}], # firstsail
	[{"both": {"gold": 2}, "trade": 1}, {"pact": {"wood": 3}, "forest": {"food": 2}}, {"active": {"wood": 2}, "with_6": {"build": 15}}, {"both": {"wood": 4}, "age": {"gold": 3}}], # timberfair
	[{"age": {"gold": 3}, "science": 1}, {"age": {"freeze": 32}, "with_3": {"trade": 1}}, {"season": {"gold": 2}, "mix": {"wood": 2}}, {"age": {"squads": 2, "moves": 1}}], # clockstar
	[{"age": {"wood": 4}, "fort": 1}, {"active": {"food": 2}, "build": 16}, {"full": {"wood": 2}, "with_2": {"fort": 1}}, {"age": {"gold": 3}, "walled": {"squads": 1}}], # stonecut
	[{"age": {"moves": 1}, "speed": 10}, {"solo": {"wood": 2}, "claim": 5}, {"active": {"gold": 2}, "with_4": {"trade": 1}}, {"age": {"food": 4}, "active": {"wood": 3}}], # pathfinders
	[{"war": {"freeze": 25}, "fort": 1}, {"pact": {"food": 3}, "bridge": {"moves": 1}}, {"pact": {"gold": 2}, "with_3": {"navy": 1}}, {"pact": {"squads": 1}, "war": {"freeze": 30}}], # icepact
	[{"pact": {"wood": 3}, "growth": 18}, {"calm": {"food": 3}, "with_5": {"science": 1}}, {"mix": {"squads": 1}, "forest": {"food": 2}}, {"pact": {"gold": 2}, "both": {"squads": 1}}], # folks
	[{"full": {"wood": 3}, "build": 15}, {"full": {"food": 3}, "bread": {"gold": 2}}, {"full": {"moves": 1}, "claim": 5}, {"full": {"gold": 3}, "calm": {"food": 3}}], # civic
	[{"calm": {"gold": 2}, "trade": 1}, {"bread": {"gold": 2}, "navy": 1}, {"pact": {"moves": 1}, "harbor": {"wood": 2}}, {"calm": {"wood": 3}, "pact": {"squads": 1}}], # quays
	[{"bread": {"gold": 2}, "trade": 1}, {"bread": {"food": 3}, "with_6": {"wood": 1}}, {"mix": {"moves": 1}, "market": {"gold": 1}}, {"bread": {"squads": 1}, "calm": {"gold": 2}}], # fairsday
	[{"both": {"wood": 3}, "with_1": {"science": 1}}, {"solo": {"gold": 2}, "age": {"food": 3}}, {"war": {"squads": 1}, "with_7": {"speed": 10}}, {"age": {"gold": 3}, "mix": {"squads": 1}}], # echoes
	[{"active": {"wood": 2}, "speed": 9}, {"pact": {"moves": 1}, "science": 1}, {"full": {"food": 3}, "with_7": {"speed": 10}}, {"pact": {"gold": 2}, "active": {"moves": 1}}], # posthouse
	[{"solo": {"food": 3}, "trade": 1}, {"active": {"gold": 2}, "market": {"wood": 2}}, {"mix": {"wood": 2}, "with_4": {"trade": 1}}, {"active": {"moves": 1}, "both": {"gold": 2}}], # barters
	[{"both": {"freeze": 25}, "food": 1}, {"season": {"freeze": 25}, "with_1": {"growth": 22}}, {"full": {"freeze": 18}, "wood": 1}, {"both": {"gold": 2}, "season": {"wood": 4}}], # thaw
	[{"war": {"food": 3}, "forest": {"wood": 2}}, {"war": {"moves": 1}, "growth": 16}, {"war": {"squads": 1}, "with_2": {"speed": 10}}, {"war": {"gold": 2}, "both": {"wood": 3}}], # rescue
	[{"solo": {"squads": 1}, "fort": 1}, {"solo": {"gold": 2}, "defense": 1}, {"solo": {"food": 3}, "defend": {"wood": 2}}, {"solo": {"wood": 3}, "war": {"squads": 1}}], # bannerlaw
	[{"solo": {"food": 3}, "navy": 1}, {"calm": {"gold": 2}, "with_5": {"science": 1}}, {"active": {"moves": 1}, "harbor": {"food": 2}}, {"active": {"gold": 3}, "navy": 2}], # seafoam
	[{"war": {"gold": 2}, "with_2": {"supply": 1}}, {"full": {"gold": 2}, "trade": 1}, {"age": {"wood": 4}, "with_6": {"build": 15}}, {"war": {"food": 4}, "full": {"wood": 3}}], # creditor
	[{"pact": {"squads": 1}, "with_2": {"supply": 1}}, {"pact": {"freeze": 24}, "new": {"gold": 1}}, {"pact": {"food": 3}, "science": 1}, {"pact": {"wood": 3}, "mix": {"gold": 3}}], # mirrors
	[{"full": {"gold": 2}, "build": 17}, {"war": {"squads": 1}, "walled": {"food": 2}}, {"calm": {"food": 3}, "growth": 22, "with_4": {"trade": 1}}, {"war": {"wood": 3}, "calm": {"gold": 2}}], # belltower
	[{"both": {"food": 3}, "claim": 5}, {"active": {"freeze": 25}, "with_3": {"speed": 10}}, {"bread": {"moves": 1}, "supply": 1}, {"both": {"moves": 1}, "city": {"food": 3}}], # rangeroad
	[{"full": {"freeze": 25}, "fort": 1}, {"mix": {"freeze": 24}, "science": 1}, {"war": {"freeze": 22}, "with_5": {"defense": 1}}, {"mix": {"gold": 2}, "bridge": {"squads": 1}}], # bluenight
	[{"active": {"food": 3}, "growth": 15}, {"both": {"gold": 2}, "with_3": {"trade": 1}}, {"full": {"food": 3}, "wood": 1}, {"active": {"wood": 3}, "bread": {"gold": 3}}], # native
	[{"both": {"squads": 1}, "with_1": {"speed": 9}}, {"mix": {"squads": 1}, "supply": 1}, {"bread": {"food": 2}, "defense": 1}, {"mix": {"wood": 3}, "pact": {"squads": 1}}], # regiments
	[{"bread": {"wood": 2}, "harbor": {"gold": 1}}, {"full": {"food": 3}, "navy": 1}, {"bread": {"freeze": 24}, "with_0": {"trade": 1}}, {"bread": {"squads": 1}, "active": {"gold": 2}}], # grainroute
	[{"calm": {"moves": 1}, "trade": 1}, {"solo": {"wood": 2}, "with_3": {"trade": 1}}, {"pact": {"gold": 2}, "full": {"food": 3}}, {"calm": {"squads": 1}, "harbor": {"gold": 3}}], # dutyfree
	[{"bread": {"food": 3}, "science": 1}, {"calm": {"wood": 3}, "with_2": {"defense": 1}}, {"war": {"food": 3}, "with_6": {"build": 15}}, {"calm": {"gold": 2}, "war": {"moves": 1}}], # hearthfire
	[{"mix": {"wood": 3}, "build": 18}, {"both": {"wood": 2}, "mill": {"food": 2}}, {"solo": {"gold": 2}, "bread": {"wood": 2}}, {"bread": {"gold": 3}, "mix": {"moves": 1}}], # waterwheel
	[{"mix": {"moves": 1}, "speed": 9}, {"war": {"wood": 3}, "claim": 5}, {"calm": {"food": 3}, "active": {"wood": 2}}, {"mix": {"squads": 1}, "active": {"food": 4}}], # waystone
]

const BUILDINGS := [
	"", "mill", "store", "walled", "harbor", "pit", "market", "barracks",
	"battery", "academy", "harbor", "granary"
]
# Only stable, immutable lookup data is cached. The owned cards (and therefore
# the available triggers) always belong to the current match, never a menu demo.
static var _index := {}
static var _partners := {}


static func path(k: int) -> int:
	return k % PATHS.size()


static func total(cards: Array) -> int:
	var count := 0
	for n in cards:
		count += n
	return count


static func rank(cards: Array, k: int) -> int:
	var i := k * 3
	return mini(cards[i], mini(cards[i + 1], cards[i + 2]))


static func _rule(id: int) -> Dictionary:
	var k := int(id / 3)
	if k < CLASSIC or k >= FAMILIES.size():
		return {}
	return RULES[k - CLASSIC][id % 3]


static func _bonus_rule(k: int) -> Dictionary:
	return RULES[k - CLASSIC][3] if k >= CLASSIC and k < FAMILIES.size() else {}


static func _modifier(key: String, amount: int) -> String:
	# Frontier multiplies cost by 100 / (100 + efficiency) before rounding.
	# Quote the upper bound of the saving, even beyond 100 points of efficiency.
	if key == "claim":
		amount = ceili(100. * amount / (100. + amount))
	return L.t("deck.mod." + key) % amount


static func _describe(rule: Dictionary, n: int, mask := 0, immediate := "") -> String:
	var parts := PackedStringArray()
	for key: String in rule:
		var item = rule[key]
		if item is int:
			parts.append(_modifier(key, item * n))
			continue
		if key == "take" and immediate:
			parts.append(immediate)
			continue
		var gift := PackedStringArray()
		var synergy := key.begins_with("with_")
		for stat: String in item:
			# On-pick gifts are paid once per choice. A second copy never
			# retroactively grants the first copy's gift again.
			var value: int = item[stat] * (1 if key == "take" else n)
			var detail := _modifier(stat, value) if synergy else L.t("deck.gift." + stat) % value
			if synergy and not detail.begins_with("+"):
				detail = detail.left(1).to_lower() + detail.substr(1)
			gift.append(detail)
		if synergy and mask & (1 << int(key.right(1))):
			parts.append(L.t("deck.paired") % [L.t(PATHS[int(key.right(1))]), ", ".join(gift)])
		else:
			parts.append(L.t("deck.when." + key) % ", ".join(gift))
	return ". ".join(parts) + "." if parts else ""


static func desc(id: int, n: int) -> String:
	return _describe(_rule(id), n)


static func bonus(k: int, n: int, mask := 0) -> String:
	return _describe(_bonus_rule(k), n, mask)


static func _presence(cards: Array) -> int:
	var mask := 0
	for i in cards.size():
		if cards[i] > 0:
			mask |= 1 << path(int(i / 3))
	return mask


static func _add(out: Dictionary, rule: Dictionary, n: int, mask: int) -> void:
	if n < 1:
		return
	for key: String in rule:
		var value = rule[key]
		if value is int:
			out[key] = out.get(key, 0) + value * n
		elif key.begins_with("with_") and mask & (1 << int(key.right(1))):
			_add(out, value, n, 0)


# Compute on acquisition, not per town or per frame. Passive stats are
# additive. Triggered payouts never enter the passive income forecast.
static func effects(cards: Array) -> Dictionary:
	var out := {}
	var mask := _presence(cards)
	for k in range(CLASSIC, mini(int(cards.size() / 3), FAMILIES.size())):
		for slot in 3:
			var n: int = cards[k * 3 + slot]
			if n:
				_add(out, RULES[k - CLASSIC][slot], n, mask)
		_add(out, _bonus_rule(k), rank(cards, k), mask)
	return out


# These are the OTHER cards improved by acquiring a first card of a path.
# The new card's own conditions and a newly completed trio are described
# separately. Compute once per change of collection, not per frame.
static func connections(cards: Array) -> Dictionary:
	var mask := _presence(cards)
	var links := {}
	for k in range(CLASSIC, mini(int(cards.size() / 3), FAMILIES.size())):
		for slot in 4:
			var source := k * 3 + slot if slot < 3 else -k
			var n := _copies(cards, source)
			if not n:
				continue
			var rule: Dictionary = RULES[k - CLASSIC][slot]
			for key: String in rule:
				if not key.begins_with("with_"):
					continue
				var route := int(key.right(1))
				if mask & (1 << route):
					continue
				if not links.has(route):
					links[route] = {"sources": [], "stats": {}}
				links[route].sources.append(source)
				_add(links[route].stats, rule[key], n, 0)
	return {"mask": mask, "links": links}


static func _member(g, cards: Array, k: int, skip: int) -> int:
	# Guide a pinned set to its next complete layer. When every copy in the
	# set is even, its other members can already start the next layer.
	var low := -1
	var options := []
	for i in range(k * 3, k * 3 + 3):
		if i == skip:
			continue
		var n: int = cards[i]
		if low < 0 or n < low:
			low = n
			options = [i]
		elif n == low:
			options.append(i)
	return g.rand_from(options)


# A third of the time, use the last free slot to offer a card whose
# cross-path bonus is already active, or that unlocks a bonus we own.
# Keep the ordinary pool for the opening hand and for all other slots.
static func _explore(g, pool: Array, hand: Array, owned: Array) -> int:
	var avoid := 0
	for i in hand:
		avoid |= 1 << path(int(i / 3))
	var away := []
	for i in pool:
		if (avoid & (1 << path(int(i / 3)))) == 0:
			away.append(i)
	var choices := away if away else pool
	if hand.size() == 2 and owned and g.rng.randi_range(0, 2) == 0:
		_prepare()
		var have := 0
		var wanted := 0
		for id in owned:
			have |= 1 << path(int(id / 3))
			wanted |= int(_partners.get(id, 0))
		var pairs := []
		for id in choices:
			var bit := 1 << path(int(id / 3))
			if (bit & wanted & ~have) or (have & int(_partners.get(id, 0))):
				pairs.append(id)
		if pairs:
			return g.rand_from(pairs)
	return g.rand_from(choices)


static func draw(g, f: int) -> void:
	var p: Dictionary = g.s.f[f]
	var taken := []
	var fresh := []
	for i in CARDS.size():
		if p.cards[i] > 0:
			taken.append(i)
		else:
			fresh.append(i)
	var hand := []
	var guided := -1
	var pinned: bool = p.pin in taken
	if not taken.is_empty():
		var anchor: int = p.pin if pinned else p.last if p.last in taken else g.rand_from(taken)
		var base := int(anchor / 3)
		var copy: int = anchor if pinned else g.rand_from(taken)
		hand.append(copy)
		var complete := rank(p.cards, base)
		var partial: bool = false
		for i in range(base * 3, base * 3 + 3):
			if p.cards[i] > complete:
				partial = true
		if pinned or partial:
			guided = _member(g, p.cards, base, copy)
			hand.append(guided)
			fresh.erase(guided)
	var owned := taken.duplicate()
	for i in hand:
		taken.erase(i)
	while hand.size() < 3:
		var pool: Array = fresh if fresh else taken
		var choice := _explore(g, pool, hand, owned if fresh else [])
		hand.append(choice)
		pool.erase(choice)
	# Shuffle with the authoritative match RNG, independent of Array.shuffle()
	# and the global random state of music, animations or the title screen.
	for j in [2, 1]:
		var pick: int = g.rng.randi_range(0, j)
		var swap: int = hand[j]
		hand[j] = hand[pick]
		hand[pick] = swap
	var finishers := []
	var new_cards := []
	for i in hand:
		if g.upgrade(f, i):
			finishers.append(i)
		if p.cards[i] == 0:
			new_cards.append(i)
	p.hand = hand
	if finishers:
		p.auto = g.rand_from(finishers)
	elif pinned:
		p.auto = p.pin
	elif guided >= 0 and p.cards[guided] == 0:
		p.auto = guided
	else:
		p.auto = g.rand_from(new_cards if new_cards else hand)
	p.draft = g.s.deal

# Index each trigger by the cards or full sets that can cause it. Most checks
# then visit only two or three entries, regardless of the size of the deck.
static func _prepare() -> void:
	if _index:
		return
	for row in RULES.size():
		for slot in 4:
			var rule: Dictionary = RULES[row][slot]
			for key: String in rule:
				if slot < 3 and key.begins_with("with_"):
					var id := (CLASSIC + row) * 3 + slot
					_partners[id] = int(_partners.get(id, 0)) | (1 << int(key.right(1)))
					continue
				if rule[key] is not Dictionary or key.begins_with("with_") or key == "take":
					continue
				if not _index.has(key):
					_index[key] = []
				var k := CLASSIC + row
				var source := k * 3 + slot if slot < 3 else -k
				_index[key].append([source, rule[key]])


static func _copies(cards: Array, source: int) -> int:
	return cards[source] if source >= 0 else rank(cards, -source)


static func _wants(cards: Array, event: String) -> bool:
	for entry in _index[event]:
		if _copies(cards, entry[0]) > 0:
			return true
	return false


static func _gift(batch: Dictionary, rewards: Dictionary, n: int) -> void:
	for name: String in rewards:
		batch[name] = batch.get(name, 0) + n * rewards[name]


static func _trigger(batch: Dictionary, cards: Array, event: String, times: int = 1) -> void:
	for entry in _index[event]:
		var n := _copies(cards, entry[0])
		if n > 0:
			_gift(batch, entry[1], times * n)


static func _freeze(g, f: int, seconds: int) -> void:
	# All players can use the new ice. Visit each crossing only once, even
	# between two friendly towns, and refresh rather than duplicate a road.
	for a in g.s.who.size():
		if g.s.who[a] != f or a == g.BEACON:
			continue
		for b in g.adj[a]:
			if (g.s.who[b] != f or b > a) and g.cross(a, b):
				g.freeze(a, b, seconds)


static func _pay(g, f: int, batch: Dictionary) -> void:
	if batch.is_empty():
		return
	var p: Dictionary = g.s.f[f]
	if batch.has("food") or batch.has("wood") or batch.has("gold"):
		var limits := Economy.capacity(g, f)
		p.g += Economy.amount(p, 0, batch.get("food", 0), limits.x, true)
		p.w += Economy.amount(p, 1, batch.get("wood", 0), limits.y, true)
		p.gold += Economy.amount(p, 2, batch.get("gold", 0), limits.z, true)
	p.move += batch.get("moves", 0)
	if batch.has("squads"):
		p.u = maxi(p.u, mini(g.cap(f), p.u + batch.squads))
	if batch.has("freeze"):
		_freeze(g, f, batch.freeze)


# Called after the chosen card was added. A stack advances a set precisely
# when the chosen member is its unique new minimum or tied at that minimum.
static func _rewards(cards: Array, pin: int, id: int) -> Dictionary:
	_prepare()
	var n: int = cards[id]
	var batch := {}
	_gift(batch, _rule(id).get("take", {}), 1)
	_trigger(batch, cards, "draw")
	_trigger(batch, cards, "new" if n == 1 else "repeat")
	if id == pin:
		_trigger(batch, cards, "pin")
	if n == rank(cards, int(id / 3)):
		_trigger(batch, cards, "trio")
	return batch


static func on_pick(g, f: int, id: int) -> void:
	var p: Dictionary = g.s.f[f]
	_pay(g, f, _rewards(p.cards, p.pin, id))


# Compare the same combined packet the host actually sends to storage.
# A direct gift, a pin and a trio can all share one rounding remainder.
static func payout(g, f: int, id: int) -> Dictionary:
	var p: Dictionary = g.s.f[f]
	var cards: Array = p.cards.duplicate()
	cards[id] += 1
	var batch := _rewards(cards, p.pin, id)
	var values := {}
	var surplus := 0
	var limits := Economy.capacity(g, f)
	for kind in 3:
		var name: String = ["food", "wood", "gold"][kind]
		if batch.has(name):
			var paid := Economy.amount(p, kind, batch[name], limits[kind])
			values[name] = paid
			surplus += batch[name] - paid
	return {"resources": values, "surplus": surplus}


static func _periodic(g, f: int, batch: Dictionary) -> void:
	var p: Dictionary = g.s.f[f]
	var cards: Array = p.cards
	var towns: int = g.count(f)
	var fighting := false
	var ally := false
	for other in g.seats:
		if other == f or not g.alive(other):
			continue
		fighting = fighting or g.at_war(f, other)
		ally = ally or g.allied(f, other) or g.treaties.alliance(g, f, other)
	var checks := {
		"calm": not fighting, "war": fighting, "pact": ally,
		"solo": towns == 1, "full": p.u >= g.cap(f),
		"hunger": p.g < 6, "low_wood": p.w < 6, "empty": p.u < 3,
		"poor": p.gold < 5, "rich": p.gold >= 10, "small": towns <= 3, "large": towns >= 5
	}
	if _wants(cards, "mix"):
		var mask := _presence(cards)
		var paths := 0
		for path_id in PATHS.size():
			paths += (mask >> path_id) & 1
		checks.mix = paths >= 3
	for claim in g.s.claims:
		if claim.f == f and claim.start <= g.s.t and g.s.t < claim.end:
			checks.active = true
			break
	if _wants(cards, "bridge"):
		for road in g.s.bridges:
			if g.s.who[road.a] == f or g.s.who[road.b] == f:
				checks.bridge = true
				break
	# A condition pays once, not once per building. This also keeps returns
	# on large maps in line with those in a two-player bay.
	for b in g.s.works:
		if b.f == f and b.kind > 0 and b.kind < BUILDINGS.size() and g.Works.operational(g, b):
			checks[BUILDINGS[b.kind]] = true
	for i in g._network(f).towns:
		if i != g.capital(f):
			checks["field" if g.is_crop(i) else "forest"] = true
		var kind: int = g.s.build[i]
		if kind > 0 and kind < BUILDINGS.size():
			checks[BUILDINGS[kind]] = true
	checks.both = checks.has("forest") and checks.has("field")
	checks.bread = checks.has("mill") and checks.has("granary")
	for key in checks:
		if checks[key]:
			_trigger(batch, cards, key)


# Only the host pays out. All predicates read the same pre-payout state:
# a food award and a shortage check cannot race each other across peers.
static func on_tick(g, f: int, ages: int = 0) -> void:
	var s: Dictionary = g.s
	if s.t <= 0 or not g.alive(f):
		return
	_prepare()
	var p: Dictionary = s.f[f]
	var cards: Array = p.cards
	var batch := {}
	if ages > 0:
		_trigger(batch, cards, "age", ages)
	if s.t % 45 == 0:
		_periodic(g, f, batch)
		if s.t % 90 == 0:
			_trigger(batch, cards, "season")
	if _wants(cards, "city"):
		for i in g._network(f).towns:
			if s.villages[i].get("born", 0) == s.t:
				_trigger(batch, cards, "city")
	if _wants(cards, "work"):
		for b in s.works:
			if b.f == f and b.end == s.t and g.Works.operational(g, b):
				_trigger(batch, cards, "work")
	if _wants(cards, "defend"):
		for j in s.jobs:
			if j.kind == g.ATTACK and s.who[j.b] == f and j.start == s.t - 1:
				_trigger(batch, cards, "defend")
	# The six rows retained for the HUD must never limit same-tick payouts.
	var battles: Array = g.outcomes(f)
	if battles.is_empty():
		battles = p.reports
	for report in battles:
		if report.time < s.t:
			break
		if report.time != s.t or not report.has("won"):
			continue
		_trigger(batch, cards, "battle")
		if report.attacker == f:
			_trigger(batch, cards, "capture" if report.won else "rout")
		elif report.defender == f:
			_trigger(batch, cards, "lost" if report.won else "repel")
	_pay(g, f, batch)
