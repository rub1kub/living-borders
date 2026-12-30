extends RefCounted
## Small pixel paintings. A card and its insignia share the same brush and
## outline colours. Only textures requested by the current session are made.
const PAINT := {
	"#": Color("11212b"), "k": Color("263343"), "v": Color("334765"), "a": Color("5283a6"),
	"c": Color("8bbac4"), "i": Color("b6e1dc"), "w": Color("fff5d4"), "l": Color("ffdc79"),
	"g": Color("e8ae44"), "o": Color("bc6f33"), "b": Color("784125"), "t": Color("492c27"),
	"s": Color("97634a"), "d": Color("c59162"), "e": Color("f2cb91"), "r": Color("bd4934"),
	"p": Color("772d32"), "f": Color("f17a4e"), "m": Color("224945"), "n": Color("498452"),
	"y": Color("99bd60"), "u": Color("403860"), "z": Color("8e65a7"), "h": Color("cc9ac9")
}
const BADGES := ["ice", "leaf", "army", "sea", "trade", "magic", "craft", "nomads"]
const SIGNS := {
	"gold": [
		"....######.........", "...#ogllgo#........", "..#glwwllgg#.......", "..#boggggob#.......",
		"..#gobbbbog#.......", "..#bolllgob#.......", "..#og#booo###......", "..#bo#golgllg#.....",
		"..#go#ogllwlgo#....", "..#bo#bolgggob#....", "..#gl#goobbbbo#....", "..#bo#oolllgo##....",
		".#ggg#bog#####go#..", "#glwwlgo#glolwllo#.", "#boolggo#lolggblg#.",
		".##oobb#glgbbgggo#.", "...#####ogllllgo#..", "........#bggggo#...", ".........######...."
	],
	"science": [
		"........#........", ".......#w#.......", "......#gli#......", "......#wwg#......",
		".......#g#.......", ".###...#o#...###.", "#eli##.....##eli#", "#dwlll#####lwied#",
		"#dwggel#iwllged#", "#delddw#widddwd#", "#dwlllw#wiellwd#", "#dwdddw#widdwwd#",
		"#dwlllw#widddwd#", "#deeiww#wwiiied#", "#bdeeee#eeeeedb#", ".###dddgddd###..",
		"....###g###.....", ".......#........"
	],
	"army": [
		"....#######......", "...#llgggoo#.....", "..#llggggoro#....", ".#ggg###g###o#...",
		".##og#wwccaa##...", "..#rg#icavvv#....", "..#ro#lc#l#l#....", "...##loiooolg#...",
		"....#gc####gg#...", "....#gc#ii#ag#...", "....#ia#ca#vg#...", "...#oc#va##g#....",
		".##ggo#####ogg##.", "#gclgggvavglllag#", "#cg##ggv#vggo#va#", "#avkkoovvvookkkv#",
		".###kk##g##kk###.", "....##kkgkk##....", "......#####......"
	],
	"diplomacy": [
		"........#.........", ".......#w#........", "...#..#glg#..#....", "..#w#..#o#..#w#...",
		".#ogl#.....#glo#..", "#g#loo##.##ogl#g#.", ".#rolgg###lgoic#..", ".#rfrolgigoaica#..",
		".#rrpr#lge#iavv#..", ".#rp##lg#lo##av#..", ".###olgo#olgo###..", ".#llgo#.##oglg#...",
		".#ggo#.###.#og#...", "..####llglg###....", "....#gooooog#.....", "...#olggggglo#....",
		"...###########...."
	],
	"layers": [
		"........##........", "......##gl##......", "....##ygnyyy##....", "..##nyynynyygn##..",
		"##nynnnyngngglgo##", "#b###nnnnnngo###s#", "##ddb###nny###ddb#", "##obbddb###ddbbbo#",
		"#c##bbbdddbbbb##a#", "##i##ooobboo##aca#", "#vacia######icavv#", "##aavviiicaaavva##",
		"..##avvaavaava##..", "....##vaavav##....", "......##av##......", "........##........"
	],
	"trade": [
		"........#.........", ".......#l#........", ".......#g#........", ".######gio######..",
		"#llggllwwwllgggl#.", ".#go###bgb###og#..", ".#dg#..#g#..#go#..", "#d#gd#.#g#.#og#o#.",
		"#d#gd#.#g#.#dg#o#.", "#d#gd#.#g#.#dg#o#.", "#lgll#.#g#.#llgl#.",
		".#go#..#g#..#go#..", "..##..#ogl#..##...", ".....#olggg#......", "....#olggggo#.....",
		"....#########....."
	],
	"alarm": [
		".......##........", "......#go#.......", "......#ll#.......", ".....#oolg#......",
		"...##llgggo##....", "..#lgogllggoo#...", "..#gbgolgggoo#...",
		"..#go#gooolbo#...", "..#oo#lg#lgbo#...", "..#ggglg#lgog#...", ".#oggllgggggoo#..",
		"#olllgggggggggo#.", ".#bbggggggggbb#..", "..##bbogggob##...", "....####l###.....",
		"......#ol#.......", ".......##........"
	],
	"defence": [
		".......###.......", ".....##llg##.....", "...##llcccll##...", ".##llciv#vcllg##.",
		"#llcccav#vccgggo#", "#gciiva#l#vcaago#", "#gciivaglgvaavgo#", "#gcaaggglgggavgo#",
		"#ocgglwwwwwlgggo#", ".#oaaggglgggago#.", ".#gavagllgvvago#.", "..#gavgllgvago#..",
		"..#ogvgglgvggo#..", "...#ogvllgvgo#...", "....#ogllggo#....", ".....#ogggo#.....",
		"......#ogo#......", ".......###......."
	],
	"attack": [
		"..........######.", "........##wwwgg#.", ".......#wiigloo#.", "......#wiigloo#..",
		".....#wiigloo#...", "....#wiigloo#....", "...#wiigloo#.....", ".##wiigloo#......",
		"#lg#igloo#.......", "#ogllgoo#........", ".#ooill#.........", "...#goll#........",
		"..#og##lg#.......", ".#oro#.##........", "#ogro#...........", "#wgo#............",
		".###............."
	],
	"era": [
		".#############.", "#llggggggggggo#", ".#ogoooooooob#.", ".#g#ciwwwii#g#.",
		".#g#ogggggo#g#.", ".#g#cooggoo#g#.", ".#go#clgoi#g##.", ".#g#.#cgo#.#g#.",
		".#g#..#g#..#g#.", ".#g#..#g#..#g#.", ".#g#.#cgc#.#g#.", ".#go#ciwlc#og#.",
		".#g#ciiilgc#g#.", ".#g#ccigllg#g#.", ".#g#ggllggo#g#.", ".#g#ooooooo#g#.",
		".#ogoooooooob#.", "#llggggggggggo#", ".#############."
	],
	"sea": [
		"........##........", ".......#lg#.......", "......#wog##......", ".....#we#ogw#.....",
		"....#iwl#oge#.....", "...#iwle#ogwe#....", "..#wllle#ogwe#....", ".#iwlled#oglee#...",
		".#iiwid##ogeii#...", "..####..#og###....", "##.#####ogl######.", "#lgwwllggggglglo#.",
		".#oodddbbbbbdoo#..", "..#bbsssttttbb#...", ".#ii#####bb###ia#.", "#aaacii##iiaaacc#.",
		".###vvcaavvaa##...", "....#########....."
	],
	"magic": [
		"........#........", ".......#w#.......", "......#lih#......", ".....#llihz#.....",
		"....#lwiihzz#....", "....#wiilhzz#....", "....#cihlhzu#....", "....#vhhlzuu#....",
		".#..#zihzuuv#..#.", ".#l#.#ziuzv#.#l#.", "..#gl##zuu##lg#..", "...#oglo#olgo#...",
		"....##oggggo#....", "......#llg#......", ".....#ogggg#.....", "....#gllllgg#....",
		"....#########...."
	],
	"craft": [
		".....###........", "...##wlc##......", "..#wiiigla##....", ".#wcccalglvi#...",
		".#caavaooglc#...", "..#vvlglg#av#...", "...##ogoo#v##...", "....#ogol##a#...",
		"...#ogogg#.##...", "...#ogob#.......", "..#ogob#........", "..#ogob#........",
		".#glgb#.........", ".#oog#..........", "#glgo#..........", "#goo#...........",
		".###............"
	],
	"nomads": [
		"........#........", ".......#g#.......", "......#glg#......", ".....#wedpe#.....",
		"....#weldrpe#....", "...#wldodfrpe#...", "..#weldoldfrpe#..", ".#wlllooodrroee#.",
		"#glglggllgooollo#", ".##ddrt#ttredr##.", "..#ldrt##tredr#..", "..#ldrt##tredr#..",
		"..#loor##troor#..", ".#gggo#..#googg#.", "######....#######"
	]
}

# Every trio gets its own three settings. Positions correspond to Deck.CARDS.
const PAINTINGS := [
	["shore shell", "grove pine", "ship lantern"],
	["stall cloth", "stall craft", "counter trade"],
	["sky comet", "altar magic", "river gate"],
	["river bridge", "forge nails", "yard beams"],
	["dunes flask", "hay wheat", "cart nomads"],
	["frost cottage", "shore fish", "sled cargo"],
	["garden apple", "grove hive", "garden bee"],
	["camp defence", "camp fire", "camp flags"],
	["forge bowl", "ship shield", "yard sea"],
	["counter coin", "mine gem", "counter mint"],
	["sky tower", "sky star", "tower lens"],
	["tower stone", "mine lift", "yard bricks"],
	["dunes map", "dunes feather", "dunes hawk"],
	["shore flag", "ship ice", "shore buoy"],
	["river mill", "garden willow", "meadow wheat"],
	["gate tower", "stall barrel", "forge jug"],
	["shore gem", "shore coral", "shore kelp"],
	["counter spices", "dunes stall", "cart cloth"],
	["mine magic", "mine mushroom", "mine cart"],
	["bench pendulum", "cart spring", "desk era"],
	["river jug", "cart jug", "tent herbs"],
	["frost lantern", "desk storm", "frost bear"],
	["grove bridge", "grove cottage", "grove nuts"],
	["gate guard", "tower alarm", "camp army"],
	["river stilt", "ship pennant", "shore house"],
	["counter seal", "bench loom", "bench jug"],
	["altar horn", "altar glass", "portal gate"],
	["forge fire", "forge bellows", "bench coin"],
	["rider mail", "desk scroll", "camp post"],
	["frost wolf", "frost cap", "frost fang"],
	["grove mushroom", "bench mushroom", "grove lantern"],
	["gate oak", "camp bowl", "camp bell"],
	["ship whale", "ship rope", "counter fang"],
	["counter book", "desk seal", "counter gold"],
	["sky ember", "sky crater", "altar star"],
	["desk ink", "desk type", "bench science"],
	["pool water", "pool palm", "dunes nuts"],
	["sled wood", "desk map", "sled wolf"],
	["garden gate", "bench grapes", "yard barrel"],
	["yard ram", "bench wheel", "forge barrel"],
	["tower fire", "stall lantern", "desk compass"],
	["counter ink", "counter stamp", "desk charter"],
	["sky eclipse", "garden moon", "altar disc"],
	["mill hill", "bench millstone", "mill water"],
	["river map", "cart ox", "grove ranger"],
	["gate frost", "frost ranger", "frost house"],
	["river path", "river reed", "pool net"],
	["camp helmet", "desk science", "counter medal"],
	["ship black", "shore chest", "shore cave"],
	["bench axle", "dunes mule", "tent bowl"],
	["mine ore", "altar flask", "forge gold"],
	["mill saw", "river log", "yard shed"],
	["sky map", "tent fire", "dunes sack"],
	["frost rune", "tower frost", "gate hall"],
	["grove ember", "garden seed", "meadow ant"],
	["camp line", "bench boots", "camp drum"],
	["desk tide", "shore oars", "ship gale"],
	["mill seal", "meadow sun", "stall grain"],
	["altar home", "altar book", "altar trail"],
	["dunes chain", "dunes post", "desk tower"],
	["dunes era", "dunes well", "rider cloth"],
	["frost trail", "frost peak", "tent snow"],
	["grove path", "bench herbs", "grove bloom"],
	["desk flags", "gate council", "rider banner"],
	["stall sails", "counter luck", "desk chart"],
	["gate toll", "stall house", "counter gem"],
	["bench milk", "yard loft", "forge spirit"],
	["bench gear", "mine pump", "yard lift"],
	["meadow deer", "meadow road", "tent clan"],
	["drift first", "shore house", "barge craft/market coin"],
	["garden seed", "fence woven", "grove path"],
	["gate guard", "tower alarm", "camp flags"],
	["wharf coin", "wharf flags", "barge craft/hut0 gull"],
	["desk seal", "counter chest", "yard shed"],
	["ritual knot", "ritual mirror", "ritual dream"],
	["bench bowl", "yard bricks", "bench jug"],
	["campus boundary", "bench sack", "herd horse"],
	["frost cottage", "sky eclipse", "frost lantern"],
	["garden apple", "river path", "farm wheat"],
	["cart ox", "camp army", "rider banner"],
	["tower fire", "barge beams craft/logs", "river gate"],
	["counter spices", "stall barrel", "cart cloth"],
	["ritual hearth", "portal gate", "gate frost"],
	["bench loom", "wharf cloth", "stall cloth"],
	["bench rope", "herd deer", "tent fire"],
	["drift rock", "altar glass", "frost trail"],
	["meadow wheat", "garden lineage", "grove hive"],
	["campus yard", "gate oak", "desk science"],
	["desk chart", "shore flag", "barge craft/stack leaf"],
	["counter book", "river log", "yard beams"],
	["bench pendulum", "ritual bridge", "ritual rain"],
	["mine lift", "river bridge", "gate hall"],
	["desk map", "tent clan", "campus fair"],
	["tower frost", "sled cargo", "drift tribute"],
	["grove cottage", "grove lantern", "bench herbs"],
	["forge nails", "oven service", "meadow road"],
	["tower alarm", "barge grain wheat", "barge mail scroll"],
	["stall grain", "oven bakery", "camp drum"],
	["garden runes", "altar disc", "mound ember"],
	["dunes post", "rider mail", "herd relay"],
	["bench milk", "rider cloth", "stall sack"],
	["farm winter", "drift melt", "sled wood"],
	["grove nuts", "grove path", "grove ranger"],
	["gate tower", "tower stone", "camp line"],
	["shore stilt", "wharf diver", "ship black"],
	["counter mint", "desk purse", "forge bowl"],
	["ritual twins", "altar diplomacy", "desk scroll"],
	["forge fire", "tower alarm", "camp bell"],
	["meadow deer", "barge ford ox", "herd ox"],
	["gate frost", "altar book", "drift seal"],
	["garden willow", "stall grapes", "river jug"],
	["grove army", "camp flags", "cart jug"],
	["river stilt", "wharf crew", "ship ice"],
	["desk charter", "shore buoy", "wharf chest"],
	["altar loaf", "altar fire", "ritual circle"],
	["mill water", "river trough", "bench millstone"],
	["desk map", "mound stone", "tent snow"]
]

const MOTIFS := {
	"loaf": [
		".....#######.....", "...##lllllgg##...", "..#wweelgggggo#..", ".#weolggooggggo#.",
		"#wlolggoggggoogo#", "#goggogggggoggoo#", "#ggggggoggggoooo#", ".#ooooooobboobb#.",
		"..#############.."
	],
	"shell": [
		".....##..##.....", "..###iw##wi###..", ".#licewllwlecl#.", "#wiiawlewlewciw#",
		"#iawcawewwacwia#", "#cacciwllwiccac#", ".##avvsddsvva##.", "...##o####o##...",
		"..##wiibiiiw##..", ".#opwiiibiiipo#.", "#do#bcaibca#bod#", ".#eoo######ooe#.",
		"..##eeddddee##..", "....########...."
	],
	"fish": [
		".##....######....", ".#c#.##ciiwll##..", ".#ii#iwccaagffg#.", ".#accciaacv#wwli#",
		".#vvaccavag#lkog#", "..#kaciiiigioogg#", ".#aa#wwiieeeeeo#.", ".#ic#b#gggggo##..",
		".#v##..##aro#....", ".##......###....."
	],
	"flag": [
		"...#...........", "...#g#####......", "..#lfefrfp##...", "...#grrrrpfp##..",
		"...#frrppprfp#.", "...##ppprrrp##.", "...#t####pp#...", "...#d#...##....",
		"...#d#.........", "...#d#.........", "...#s#.........", "...#s#.........",
		"...#t#........."
	],
	"buoy": [
		".....##.....", "....#lg#....", ".....#o#....", "....####....",
		"...#lwlg#...", "...#olig#...", "...#ggog#...", "..#ffrrro#..",
		"..#wwweee#..", ".#ffrrrppp#.", ".#wwweeeee#.", "#pffrrrrppp#",
		".#bttttttb#.", "..########.."
	],
	"gem": [
		"......##......", ".....#wi#.....", "....#iwii#....", "...#wliicc#...",
		"..#wlwciica#..", ".#llwcivciaa#.", "#wllwviiiaccv#", "#cllwiicaaavv#",
		".#awciiaaavv#", "..#vaccavvv#...", "...#vacvvv#....", "....#vavv#.....",
		".....#vv#......", "......##......."
	],
	"coral": [
		"..#...##..#....", ".#f#.#ff##f#...", ".#rf##rr#ff#.#.", "..#frf#f#rp##f#",
		".#rprp#rfp##r#.", ".#p#r#rf#prfp#.", "....#rfp#rrp#..", "..#.#rfppfr#...",
		".#f##prrfp#..#.", "..#fp#frp#.#f#.", "...#rrfp#prr#..", "...#prrppp##...",
		"..#dbrrbbbd#...", ".#ddeeeeeedd#..", "..##########..."
	],
	"kelp": [
		"....##....##....", "...#ny#..#my#...", ".#.#yn#..#yn#.#.", "#y##nm#.#ny##y#.",
		"#ny#my#.#nm#yn#.", ".#ny#m#.#m#yn#..", "..#n#mn#mn#ny#..", "..#n##nym#ny#...",
		"...#m#yyn#m#..#.", "....#nmnym###y#.", "..##.#nyym#yn#..", ".#yy##mnyynn#...",
		"..#mnnmnyyn#....", "...##mnnmmb#....", "....#######....."
	],
	"chest": [
		"...############...", "..#eggwllgllegg#..", ".#odglgooogooggg#.", ".#goooddssosssgo#.",
		".#gsslddssosssgo#.", "##olllllllllllloo#", "#ebbt#ttttttt#bbs#", "#dgll##o##lo#glgs#",
		"#oobbg#o##lo#bbgo#", "#gttsb#ogloo#stog#", "#gottbb#oog#bttgo#", "#gogggggggggggogo#",
		".#bbbbbbbbbboobb#.", "..##############.."
	],
	"oars": [
		"#wi#........#al#", "#cel#......#alg#", ".#del#....#alg#.", "..#dee#..#alg#..",
		"...#dlo##alg#...", "....#dlddlo#....", ".....#dldo#.....", "......#lo#......",
		".....#g#ld#.....", "....#g#.#ld#....", "...#g#...#ld#...", "..#lg#....#lo#..",
		"..#lg#....#lo#..", "...##......##..."
	],
	"hive": [
		".....####.....", "...##ylgl##...", "..#glwllegb#..", "..#goooooob#..",
		".#glwwlggggo#.", ".#boooooooob#.", ".#llwllggggo#.", ".#boo####oob#.",
		"#glgg#kk#gggo#", "#oooog##gooob#", "#llgggggggggo#", ".############."
	],
	"nuts": [
		".....###..##.....", "..###lll##yg##...", ".#edbbegoynedd#..", ".##dsto#libbdd##.",
		"#glgo#llll##deggo#", "#ebbbgloobbggbbbo#", ".#ddddwwlllldddd#.", ".#bssdddddsssttt#.",
		"..#dbdbdbdbdbdb#..", "..#sbdbdbdbdbtb#..", "...#otbsbstsbb#...", "....##########...."
	],
	"mushroom": [
		".......####......", ".....##ggor##....", "....#lffforrr#...", "..##ffwwrrpiir#..",
		".#ufrrrrrrrriir#.", "#ogwwroorrrrpppr#", "#bfifrrrrrrpppbp#", ".#lfiirrrrrrppp#.",
		"..#weeeiiiieed#..", "...#bdwwlloo##...", "....#dwwie#......", "...#diweee#......",
		"..#dweeeied#.....", "..#deecddcd#.....", "...########......"
	],
	"lantern": [
		".....###.....", "....#daa#....", "....#d#a#....", ".....###.....",
		"...##ggg##...", "..#cglllgg#..", "..#bogggob#..", "..#rfglgof#..",
		"..#olwlwlo#..", "..#olwwwlo#..", "..#ogwwwgo#..", "..#ofllgfo#..",
		"..#rogogor#..", "..#ggggggo#..", "...#######..."
	],
	"fire": [
		".......#........", "......#g#..#....", "....#.#lg##g#...", "...#r##glggo#...",
		".#.#foogllg#.#..", ".r##ffgglwg#o#..", ".gfffrlllwlgog#.", ".#ffglllwwllgo#.",
		".#fgllwwwwwlgr#.", "..#oggllwllgo#..", "..#boooroooob#..", ".#dlbggoooobbob#",
		".#stbbbbbbbst#..", "..#bsgggllgds#..", "..###########..."
	],
	"bee": [
		".####.....####.", "#wcci#...#icii#", "#wliic#.#cicci#", ".#cwwcc#ciicca#",
		".##awcc#iwwic#.", ".######g#####..", "#w#l#lg#llo###.", "#l#lg#gg#ggg#p#",
		"#k#gg#gg#ooo#..", ".##oo#oo#bbb#..", "..#bb#######...", "..#.#..#.#.....",
		".##.##.#.##...."
	],
	"bloom": [
		"......##......", "..##.#ww#.##..", ".#yh##lf##hl#.", "#whffywyfzhw#.",
		".#hzollyyozh#.", ".##zzlwwlzz##.", "#yhhzyllyyhhw#", ".#mlhooozhlm#.",
		"..##yyzyyy##..", "..#ny#yh#yn#..", ".#nn#.#m##mn#.", ".###..#n#.###.",
		"......#y#.....", ".....#n#......"
	],
	"coin": [
		".....######.....", "...##glwlgg##...", "..#llglassggo#..", ".#owggooolllgo#.",
		".#lgogllglgogo#.", "#glggloogglbggo#", "#llgog#ooogbogo#", "#gogoo#gliobogg#",
		"#globbo#glgbbgo#", "#glgoooogggbogo#", ".#gggoglgobogo#.", ".#oggbbbbboooo#.",
		"..#oggggggggo#..", "...##oggggo##...", ".....######....."
	],
	"spices": [
		".....######.....", "....#elgggo#....", "..##gffrrpgo##..", ".#lgfoorgoglggo#",
		"#llggooollfoggo#", "#ddsggggggggors#", ".#dseerrlggrbb#.", ".#ebddsrrggobs#.",
		"..#deebssboob#..", "..#dbserrbobs#..", "..#sdeeddooob#..", "...#esbbbobb#...",
		"....########...."
	],
	"seal": [
		"...#######......", "..#lwllgeo#.....", ".#leggoogggo#...", ".#errrrrrolo#...",
		".#leggolloob#...", "..#dggglgob#....", "...#ogggob#.....", "....#dglg#......",
		"....#dlgg#......", "...#glglgg#.....", "..#oggggggo#....", "..#bbooooob#....",
		".###ooooooo###..", "#rfgglllllgfrpp#", "..############.."
	],
	"medal": [
		".###......###.", "#frr#....#rrp#", ".#frp#..#vrr#.", "..#rrp##vrp#..",
		"...#rrvvrr#...", "....#rrrp#....", "...##glgg##...", "..#glwlwggg#..",
		".#glgooogogo#.", ".#gogwlllloo#.", ".#gogoogogbo#.", "..#ogbglobo#..",
		"...#olgggo#...", "....######...."
	],
	"ink": [
		"..........##.", ".........#wi#", ".......##wca#", "......#wwia#.",
		".....#wwcca#.", ".....#wicv#..", "....#gcaa#...", "...##gv##....",
		"..#clig#.....", "..#gggg#.....", "..#vvuk#.....", ".#cwvvkk#....",
		"#wcvkkkvv#...", "#cvvuuukv#...", "#avuuukkv#...", ".########...."
	],
	"stamp": [
		".......##....", ".#####.##.#..", "#edeel###le#.", "#wiiiiwwwgl#.",
		"#wddiiiciic#.", "#wiiiidllgd#.", "#wddiifrrrd#.", "#wiicrrggrp#.",
		"#wddcfforrp#.", "#wiicirrrpb#.", "#wiicirprpd#.", "#wddirp#rrd#.",
		"#wiiid##rrd#.", ".#eeeddddd#..", "..########..."
	],
	"horn": [
		".#######.........", "#edlgggl####.....", "#dlgoohhzoog##...", "#lgolhlozzgooo##.",
		".#ggwe######obb#.", ".#oglg#..##gobb#.", "..#gglobbbgoob#..", "...#ooggolgoob#..",
		"....##ogggoob#...", "......#boobb#....", ".......#gog#.....", ".......#glo#.....",
		"......#gllob#....", "......#######...."
	],
	"glass": [
		"......###........", ".....#iwc#.......", "...##iwccaa#.....", "..#iwiccaaa#.....",
		".#iwwlicaaav#....", "#wwliciaavvv#....", ".#lwciaavv##..#..", "..#icaava##..#ii#",
		"...#iavv#...#cca#", "....#vv#....#av#.", ".....##......##..", "..##.......#.....",
		".#wi#.....#ca#...", "..##.......##...."
	],
	"flask": [
		"....####.....", "...#ddll#....", "...#bboo#....", "...#gliw#....",
		"...#dggc#....", "...#eicv#....", "..#lwweea#...", ".#wwerrrpo#..",
		"#iierffrrpp#.", "#iwrrgfrppp#.", "#wfrrrfrprp#.", "#ifrrrfpppp#.",
		".#crrrrppp#..", "..#caappv#...", "...#######..."
	],
	"star": [
		"......##.......", "......ll.......", "..##.#ww#.##...", "..#liiwwilg#...",
		"...#cwwwil#....", "..##wwwiig##...", "#llliwwwiiogll#", "..##iiwnig##...",
		"...#liwwiig#...", "..#glcwloig#...", "..##.#il#.##...", ".....#lg#......",
		"......gl.......", "......##......."
	],
	"scroll": [
		".############...", "#eiwlllllleld#..", "#llg#bbbbbgob#..", ".##dleeeeee#...",
		"...#wbddssed#...", "...#wlleeedd#...", "...#wdddsled#...", "...#elddbded#...",
		"...#wlleeped#...", "...#eeddrrre#...", ".##elggrfrop##..", "#oggggooorrpgo#.",
		"#ttdddddggggbb#.", ".#############.."
	],
	"map": [
		"....##...##......", "..##el###el###...", "##diyeeedeiile##.", "#wlyymweeaiiiiw#.",
		"#dyynmliiaavciw#.", "#wlmnmeliaaiynl#.", "#wlyneeliayyynl#.", "#ileneeeiyyndel#.",
		"#diaaiwiigyyyew#.", "#iiaaivewlyeegw#.", "#wiaiiaweweelyw#.", "#ldeaiileedyee#..",
		".##leeeeddg###...", "...##e###ed#.....", ".....#...##......"
	],
	"compass": [
		".......###.......", "......#lgg#......", "...###ggog##.....", "..#ligoooggl##...",
		".#lgoaaggavagl#..", ".#goaiiggiiaog#..", "#lgvaicrgciavog#.", "#oovcagrgacivog#.",
		"#gglgiglglgllgo#.", "#oovcaigvcaavog#.", "#lgvicivvcaivoo#.", ".#gooaaovaooob#..",
		".#ggoovvvogggb#..", "..#ogggggggob#...", "...###goo###.....", "......###........"
	],
	"type": [
		"......#####......", ".....#wcccaa#....", ".####wcaaavk#....", "#clllgkvvvvk##...",
		"#glggokkkk##cw#..", "#ogvvkk###ccig#..", "#oookk#ccoaoog#..", ".####ccgggl##g#..",
		"#caaavkgovvkkg#..", "#aaiiakgavvgkk#..", "#alglkkggoookk#..", "#gooovkkkkkkk#...",
		"#gggvkk#...##....", ".######.........."
	],
	"jug": [
		".....#####......", "....#oeedb#.....", "....#goooo#.....", ".....#ded#......",
		"....#ledsb###...", "...#lwdssbbdo#..", "..#wleddssb#d#..", ".#woorrrrobs#d#.",
		".#glggglloobt#..", ".#lregeeorrbb#..", ".#grrrrroobb#...", "..#ggoogobbb#...",
		"...#oooobbb#....", "....#######....."
	],
	"bowl": [
		".#...#..#.....", "..#.#..#......", "..#..#..#.#...", ".##ogllggo##..",
		"#owwwwlglgglo#", "#glreegoldllo#", "###rrrrrrobb##", ".#gggggggggo#.",
		"..#bbgggobb#..", "...#bbbbbb#...", "....######...."
	],
	"nails": [
		"..........###...", ".......###wwca#.", "....###iiwvvaa#.", "..##cwiavvkk##..",
		".#cciavkkko#....", ".#avi##ggo#.....", ".#cvk#ogo#......", ".####lggo#......",
		"....#lgo#.###...", "...#ogb#.##ii##..", "..#dlb#...#c#...", ".#dlb#..#.#c#...",
		"#edo#.##c##c#.#.", "#do#...#c##v###.", ".##....##.#..#.."
	],
	"bellows": [
		".......##....", "......#lo#...", ".....#llgo##.", "....#goldseo#",
		"...#goalgee#.", "..#glglges#..", ".#dgogese#...", "#boogese#....",
		"#togese#.....", "#tgese#......", ".#ttt#.......", ".#go#........",
		"#lg#.........", "###.........."
	],
	"pendulum": [
		".....#####....", "....#gooog#...", "....#olwgo#...", ".....#glo#....",
		"......#g#.....", "......#g#.....", "......#g#.....", "......#g#.....",
		".....#lg#.....", "...##llg##....", "..#llwlgoo#...", ".#glwlgollo#..",
		".#gweggggoo#..", ".#geoggoobb#..", "..#ogooooo#...", "...#######...."
	],
	"loom": [
		".###........###.", "#led#......#led#", "#loo########dgb#", "#loedddeeedegbb#",
		"#sd#ogggllgo#bs#", "#lo#rfirrrir#gb#", "#lo#origgiro#gb#", "#lo#olgwwlio#gb#",
		"#lo#orrggrio#gb#", "#lo#irfifrrf#gb#", "#lo#ooggggoo#gb#", "#lo##########gb#",
		"#eg##########bb#", "###..........###"
	],
	"grapes": [
		"....#a.#........", "....#n#tynn#....", ".#nytyngmnyn#...", "#yyynnntnnnm#...",
		".#nygmh#hz#n##..", "..###hzhhzm#....", "...#zhzuuzuh#...", "..#hzzhzhzhz#...",
		"...#uuhzuuz#....", "...#hzuhhzu#....", "....#zzhzu#.....", "....#hzzzu#.....",
		".....#hzu#......", "......###......."
	],
	"boots": [
		".....##...##...", "....#de###de#..", "...#desb#desb#.", "...#ssbt#ssbt#.",
		"...#glgo#glgo#.", "...#dsbo#dsbo#.", "...#ssbo#ssbo#.", "..#dddso#dssb#.",
		".#dssb##dssbb#.", "#eddsb#edsbbb#.", "#dssbb#dsbbbb#.", "#obbt#obbbbtb#.",
		".####.#######.."
	],
	"herbs": [
		"...##..#..##...", "..#yny#y##ny#..", "..#myynyynym#..", "...#nynnyym#...",
		".##.#ynnmm#....", "#ynn#nynm##yy#.", ".#mnnnyynnyy#..", "..##mnyynn##...",
		"....#egll#.....", "....#obbo#.....", "....#gllg#.....", "....#nyyn#.....",
		"...#ny#nyn#....", "...###.####...."
	],
	"milk": [
		"...########....", "..#wllleeed#...", "..#ddsssssb#...", "...#wwiceed#...",
		"...#wliiiic#...", "..#wliiiiicc#..", ".#lwwiiiiicca#.", "#wieeiiiiiccca#",
		"#wgggggllooggc#", "#wlliiceeeiaac#", "#wrrrppprrppoc#", "#ilgioroggoggg#",
		".#ciaaaavvvvv#.", "..###########.."
	],
	"feather": [
		"...........###..", "..........#iwc#.", ".........#wwic#.", "........#iwia#..",
		"......##wwiaa#..", ".....#wwiacv#...", "....#illccvv#...", "...#wliicvv#....",
		"...#wlicva#.....", "..#wlcci##......", "..#iiia#........", ".#wcca#.........",
		".#ca##..........", "#c##............", "##.............."
	],
	"hawk": [
		"..###..........#", "..#cg##.......#a", "..#icva##...##cv", ".#cvi#lvl###cav#",
		"#accva##ciaaaav#", ".#vca####ceavv#.", "..#vcaa##eee##..", "...##vaaaiic#...",
		".....#vvicv#....", ".....#vcv##.....", "......##v##.....", "......#clgv#....",
		".....##ogooo#...", ".......#####...."
	],
	"fang": [
		"........##.......", ".......#ic#......", "......#wwi#......", ".....#wicc#......",
		"....#wiicc#......", "...#wwicc#.......", "..#wwwiic#.......", ".#wlweic#...##...",
		"#wwweiic####w#...", "#gggiiiiiwwic#...", "#googgeeeela#....", ".#ogooggggo#.....",
		"..#lwooggg#......", "...#######......."
	],
	"sack": [
		"....##.###......", "...#d##dlo#.....", "...#edwlde#.....", "....#glgg#......",
		"...#sgllgo#.....", "...#eedddob#....", "..#edddllbbb#...", ".#elddddgssbb#..",
		".#edggsssssbb#..", "#eddooooooobbb#.", "#ebsddsgggggbb#.", "#ddggggggoosbb#.",
		".#sbddbbbsbsss#.", "..############.."
	],
	"drum": [
		"...........##...", ".##....####go#..", "#ed####ddsggo#..", ".#obbbbbbs##b#..",
		"..###eee##b##...", ".#eggggggggg##..", "#wweeeeeeeeeeo#.", "#ggggeeelloodb#.",
		"#pffgggggggrpr#.", "#rpprgppggrgpp#.", "#prrrgrrrgrrrp#.", "#rpgrrrgrgprrp#.",
		".#ggggggggggo#..", "..#oooooooobb#..", "...##########..."
	],
	"rune": [
		"....####........", "...#lvav#.......", "..#cwcvav#......", ".#cicicavv#.....",
		".#cvglgava#.....", "#cvvigilvvv#....", "#ovvciiivvv#....", "#iavvilivvk#....",
		"#iacviwivvk#....", "#iivcwiiivv#....", "#civvvccvvv#....", "#ciavvvvvvk#....",
		".##########....."
	],
	"wolf": [
		"................#..#...", "...............#a##a#..", "...............#vicca#.", "..##.........##ca#cia##",
		".#vc##......#iccaaciiv#", "#vcava######cccaavkk##.", ".##vaacciiiciicvvv##...", "...#aciiiiiiacvvva#....",
		"...#avaccccvaavvv#.....", "..#cavvaavvvvvvva#.....", "..#ac#a######v#va#.....", "..#ac#ca#...#v##a#.....",
		"..#ak#ic#...#v##a#.....", "..#c#.#ci#..#va#va#....", "..###..###..###.###...."
	],
	"bear": [
		"...##..##.............", "..#bb##so#............", "..#odlsoo#..###.......", ".#ld#loob###ggg##.....",
		"#llloobtdggggebgo##...", "#kwegobbbbboogooggo#..", ".###oobbgogbgoggggo#..", "...#gosdgosbbbbboob#..",
		"...#bsssssobbbbbbbb#..", "...#bbbbbbbbbbbbbbo#..", "...#obbsbbbbbtbbbbo#..", "...#obb#tb###bt#bbb#..",
		"...#bob#bb#..#b#tbo#..", "..#llsb#sb#.#bb#ggb#..", "..#####.##..###.###..."
	],
	"deer": [
		".#...#.#.............", ".##.#..##............", "..##..##.............", "..#t##t#.##..........",
		"#e##dto##de#.........", ".#egglss##...........", ".#wl#edb#...........#", "##leddb#..........#e#",
		"#iedeoo###edd###.#oe#", ".###doogedwdoedeedd#.", "...#obbbgooolodoggb#.", "....#bobsddsdggggob#.",
		"....#obblooobbgggbo#.", "....#ds######b#ggg#..", "....#sb#....#t#gs#...", "....#s##...#t#.#d#...",
		"....#d#...#t#..#s#...", "....##....##...###..."
	],
	"horse": [
		"....###.#.............", "...#b#db#.............", "..#deeed#.............", ".#dle#bdb##...........",
		".#llgdbbgg#...........", "#ibgtobodg#...........", "#bboobdoog######..###.", ".###gdddooeeddee##ssd#",
		"...#dsodsggggggdgs##b#", "...#dedsdsfpfpdgdo##t#", "...#ossbbrrrprddoo##t#", "....#bsodgoolloobb#..#",
		"....#sbobbbbbbbbbo#...", "....#sb#s####bt#bb#...", "....#d##s#..#bb##o#...", "....#s..#s...#b##s#...",
		"....#s#.#s#..#bb.#s#..", "....###.###..###.###.."
	],
	"ox": [
		"..#.....#..............", ".#d#...#e#.............", ".#ww###we#..........#..", "..#deddd###.......##d#.",
		"#bdsdggggb#######ec#s#.", "..#d#gl#obddddouggo#b#.", "..#gddoodggglgooggob#..", "..#eiiibbbgggrooggbo#..",
		"..#svvsbbosbggoeedbo#..", "...#bbbdssbbbbbbbgbo#..", "....#boob#tttbbbggob#..", "....#sbob#....#bbobs#..",
		"....#sb#s#....#bt#ss#..", "....#ss#b#....#bt#ss#..", "....##.###....##..##..."
	],
	"ant": [
		"...#.....#...........", "..#s#...#s#..........", "...#s#.#s#..........", "....#rrpp#.....####..",
		"...#foogpr#..##frrp#.", "...#ol#llp###fggorp#.", "...#grrrrp#fporrrp##.", "...#rrprppprpprpp#...",
		"...##rrpp##p#pp##....", "..#sk###tb#b#tb#.....", ".#s#..#tb##b##tb#....", "##....##..##..###...."
	],
	"cap": [
		".....######.....", "...##cciiww##...", "..#iwweeddobb#..", ".#wweeedddbbb#..",
		".#ieddgedssbbb#.", ".#ssedgggbobbb#.", ".##looggoobbbc#.", "#llwwweeeeeiii##",
		"#wwweeiceicicca#", "#eveedboosibbba#", "#b##otttttto##b#", "#s#..........#b#",
		"#e#..........#d#", ".#............#."
	],
	"rope": [
		"...##########....", "..#gelgglggo##...", ".#gwowggggglo##..", "#lg#glgggooogo#.",
		"#lo#eg####o#ggo#", "#gl#dg###go#ogo#", "#ol#ooooogo#lgo#", ".#ggggloo##llgo#",
		"..#gblggglllgoo#", ".#ggo#oooogggo#.", "#glo#..######...", "#go#............",
		"##.............."
	],
	"buccaneer": [
		"....###......", "..##cwc##....", ".#ciwwcca#...", "#iiwcciaiv#..",
		"#w#k#c#kkv#..", "#ckkkaakvv#..", ".#acvkvva#...", "..#ililiv#...",
		"..##k#k###...", ".#...#....#..", ".###...####..", "...##v##.....",
		".###...###...", "##.......##.."
	],
	"wheat": [
		".#.......##....", "#lw#....#lg#...", ".#lg#..#olg#...", "#g#gg#og#lg#...",
		".#gl#lg#ogo#.#.", "..#ggllgoo##gg#", ".#l##gggg##og#.", "..#g#glg#ogl#...",
		"...#ggogoog#....", "....#goo#gg#....", "...#orrrrro#....", "...#llglglg#....",
		"..#gggggggoo#...", "..#oogoobobo#...", "..##########...."
	],
	"chain": [
		"........####....", "......##gggo#...", ".....#ol##lg#...", "....#gg#.#go#...",
		"...#ll#.#gg#....", "...#og##lg#.....", ".##g##ogo#......", "#gg##g##g#......",
		"#lo#gg#.#go#....", "#llgg#..#goo#...", "#goo#....#go#...", ".###....#go#....",
		"........###....."
	],
	"berry": [
		"...#...#.##......", "..#y##.n##yy#....", "..#nyyy#ynnn#....", "...##yy#nn##....",
		"..#####n#####...", ".#gffffrrfrro#..", ".#lwwgffffrrrp#.", "#flwfrrffffrrrp#",
		"#ffgrrrggfrrprp#", "#grrrffrrfrprpp#", ".#rrrffrrrprpp#.", ".#rrrfrppppppp#.",
		"..##rppppppp##..", "....########...."
	],
	"barrel": [
		"...##########...", "..#dgllllggoo#..", ".#ollgoogoogoo#.", ".#ddeeeeddddbs#.",
		"#clwwcicccaaavv#", "#caaacaaavvvaav#", "#ddsdodsbdsbbsb#", "#ddsdodsbdsbbsb#",
		"#ddsdodsbdsbbsb#", "#clwwcicccaaavv#", "#caaacaaavvvaav#", ".#edsoosbdssbs#.",
		".#dssoosbbsttb#.", "..#bbbboooooo#..", "...##########..."
	],
	"grain": [
		".....#..#..#.....", "..###glwlgig##...", ".#gwlwllleglllo#.", "#ddgggllglogggog#",
		"#ggolowllwlglggo#", ".#oggggglggogoo#..", ".#lddssssssdbo#..", "..#dwd#oo#sbb#...",
		"..#lddbllloob#...", "..#gdlbooobob#...", "..#lddbddbboo#...", ".#obdsssssbbbo#..",
		".##############.."
	],
	"beams": [
		".......########", "..#####deeeddo#", ".#esdddledstdb#", ".#lblodgbbtbos#",
		".#glgdggbbbbo#.", ".####bbborb##..", "..###########..", ".##ogedeeeddg##",
		"#elgoobbbbbollo#", "#gbgbgddeeedbbo#", "#glgogddddsbobo#", "####tttttbbb##..",
		"..##########...."
	],
	"axe": [
		"......###........", "..####icc##......", ".#wwiiicaav###...", "#ciiiivlavvcwa#..",
		"#ciaaavgvvvvva#..", "#iivvvogbbba##...", ".#aavlgob.##....", "..#valgb#.......",
		"...#dlgb#........", "..#dlgb#.........", ".#dlgbo#........", "#lggbo#.........",
		"#gbbo#..........", ".###............"
	],
	"helm": [
		".......###.......", ".....##ggg##.....", "...##ciaaalll##...", "..#iiwwwicooog#..",
		"..#wa#ciooaoag#..", "..#ciiccaaagggo#.", ".#aaacccaaaoooo#.", ".#clllllgggggoo#.",
		"#iiiggiiggkkgggo#", ".###ac#o###gk##..", "...#ac#gg##avo#..", "...#av#bo##vak#..",
		"...#av####vvaa#..", "...#ac#...#vo#...", "....##.....##...."
	],
	"book": [
		".......###.......", "......#lg#.......", ".....#gllg#......", ".....#######.....",
		"..###eeeeed##....", ".#wydeeddddde##..", ".#lerprppprrggo#.", ".#lrrrgggrrrboo#.",
		".#lrrglwlgrrgbo#.", ".#lrrggggrrrgbb#.", ".#lrrrrrrrrrgoo#.", ".#loooooooolobb#.",
		".#oeeeeeiiieedb#.", "..#ttttttttttbb#.", "...############.."
	],
	"post": [
		".....##........", "....#lg#.......", ".....##........", "..###########..",
		".#edlgggdddsb#.", "..#dddsssbbb#..", "..###########..", "..##########...",
		".#edllldssbt#..", ".##########....", ".....#sb#......", ".....#sb#......",
		".....#sb#......", ".....#sb#......", ".....#sb#......", ".....####......"
	],
	"ember": [
		".......#........", "...#..#g#.......", "..#g#.#gl#..#...", "..#lg#ogol##o#..",
		".#oglooofggo#...", ".#olwgfgogol##..", "#olrfglfffggo#.", "#offfffroorro#.",
		"#rrrreicavaoff#", "#ffrwiiikkaoop#", ".#g#ikvkkkkao#..", ".#f#vikvvkkva#..",
		"..##kkkkkavv#...", "...##vvvvkk#....", "....#######....."
	],
	"leaf": [
		"...#..........", "..#yn#........", "..#ynm#...###.", "..#yynm###yyn#",
		".#nyynm#yyynm#", ".#nnmnmyyynmm#", "..#nmmnynmm##.", "...##nymmm#...",
		".##.#mnyyn##..", "#yyn##ynnyyn#.", "#nyyn#nnmmnn#.", ".#mnn#mm##nn#.",
		"..##n#mn#.##..", "....#m##......", "....#n#......."
	]
}

# The sky and reflected light belong to the path. Individual scenes below
# choose the subject, weather, light direction and composition per card.
# Zenith, horizon, sun, distant ridges, ground, shadow, foliage.
const LAND := [
	["253c59","8ec3c6","e1ffef","4a788b","95bccd","1d405c","276064"],
	["306466","efc989","fff3bd","4b8160","87a848","17393a","42834e"],
	["873e3b","efa054","ffe387","905744","b67846","342435","574137"],
	["1e5475","7ecec1","ffeeb9","387589","367b91","173251","215766"],
	["654354","e8a361","ffd88a","9f6150","c48851","392531","704937"],
	["252545","936993","ffe0b4","533e6e","76526e","1c233e","3e4166"],
	["3f5661","dbac7f","ffdb98","846357","9b7655","2a3039","4d554d"],
	["4c6575","e5c076","ffe9a3","ad774c","ca9250","4c3543","8f6335"]
]


static var _art := {}
static var _icons := {}
static var _cards := {}


static func _stamp(img: Image, x: int, y: int, rows: Array, size := 1, mirror := false) -> void:
	var width := 0
	for row: String in rows:
		width = maxi(width, row.length())
	var left := x - int(width * size / 2)
	var top := y - rows.size() * size
	for j in rows.size():
		var row: String = rows[j]
		for i in row.length():
			var key := row[i]
			if key != ".":
				var xx := left + (width - i - 1 if mirror else i) * size
				img.fill_rect(Rect2i(xx, top + j * size, size, size), PAINT[key])


static func icon(key: String) -> Texture2D:
	if _icons.has(key):
		return _icons[key]
	if not SIGNS.has(key):
		var path := "res://art/icons/" + key + ".png"
		if not ResourceLoader.exists(path):
			push_error("Unknown emblem " + key)
			return null
		_icons[key] = load(path)
	else:
		var img := Image.create(20, 20, false, Image.FORMAT_RGBA8)
		_stamp(img, 10, 10 + ceili(SIGNS[key].size() * .5), SIGNS[key])
		_icons[key] = ImageTexture.create_from_image(img)
	return _icons[key]


static func badge(path: int) -> Texture2D:
	return icon(BADGES[path])


static func card(id: int, path: int) -> Texture2D:
	if not _cards.has(id):
		# A mod can supply its own picture for any card, including a new set.
		var file := "res://art/cards/%d.png" % id
		if ResourceLoader.exists(file, "Texture2D"):
			_cards[id] = load(file)
		else:
			_cards[id] = ImageTexture.create_from_image(_paint(id, path))
	return _cards[id]


static func _bar(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	if w > 0 and h > 0 and x < 120 and y < 54 and x + w > 0 and y + h > 0:
		img.fill_rect(Rect2i(x, y, w, h), c)


static func _circle(img: Image, x: int, y: int, r: int, c: Color, squash := 1.) -> void:
	var h := int(r * squash)
	for j in range(-h, h + 1):
		var w := floori(sqrt(maxf(0., r * r - j * j / (squash * squash))))
		_bar(img, x - w, y + j, 1 + 2 * w, 1, c)


static func _pine(img: Image, x: int, y: int, h: int, dark: Color, lit: Color) -> void:
	var top := y - h
	_bar(img, x, top, 1, h, dark)
	for i in range(1, h - 1):
		var w := int(.27 * i) - int(i % 4 == 0)
		_bar(img, x - w, top + i, w * 2 + 1, 1, dark)
		if w > 0 and i % 3 != 0:
			_bar(img, x - w, top + i, w, 1, lit)


static func _house(img: Image, x: int, y: int, w: int, c: Color, dark: Color, window: Color) -> void:
	_bar(img, x - w, y - w, w * 2, w, c)
	_bar(img, x + 1, y - w, w - 1, w, dark)
	for i in w + 1:
		_bar(img, x - i - 1, y - 2 * w + i, 2 * i + 2, 1, dark)
	_bar(img, x - w + 1, y - w + 2, 1, 2, window)
	if w > 4:
		_bar(img, x + 2, y - w + 2, 1, 2, window)
		_bar(img, x + 2, y - 2 * w, 1, 4, dark)


static func _sky(img: Image, p: Array, id: int, path: int, sun: Vector2i, rng) -> void:
	var night: bool = path == 5 or (path in [0, 3] and id % 3 == 2)
	var up: Color = p[0].darkened(.31 if night else .04)
	var down: Color = p[1].darkened(.24 if night else 0.)
	for j in 32:
		_bar(img, 0, j, 120, 1, up.lerp(down, int(j / 3) * .1))
	for j in 65:
		var x: int = rng.randi_range(0, 119)
		var y: int = rng.randi_range(1, 28)
		_bar(img, x, y, 1 + j % 3, 1, up.lerp(down, clampf((y - 1.) / 29., 0., 1.)))
	if night:
		for i in 45:
			var x: int = rng.randi_range(0, 119)
			var y: int = rng.randi_range(0, 22)
			var light: Color = up.lerp(p[2], rng.randf_range(.3, .83))
			_bar(img, x, y, 1, 1, light)
			if i % 19 == 0:
				_bar(img, x, y - 1, 1, 3, light)
				_bar(img, x - 1, y, 3, 1, light)
				_bar(img, x, y, 1, 1, p[2])
	var size := 5 + id % 6
	_circle(img, sun.x, sun.y, size + 3, p[1].lerp(p[2], .13))
	_circle(img, sun.x, sun.y, size + 1, p[1].lerp(p[2], .48))
	_circle(img, sun.x, sun.y, size, p[2])
	if path == 5 and id % 2 == 0:
		_circle(img, sun.x - 3, sun.y - 2, size - 1, up.lerp(down, .33))
	for j in 16:
		var x: int = rng.randi_range(-15, 119)
		var y: int = rng.randi_range(1, 26)
		var shade: Color = up.lerp(down, int(y / 3) * .1)
		var c: Color = shade.lerp(p[2] if j % 3 > 0 else p[5], .15)
		var w: int = rng.randi_range(6, 27)
		_bar(img, x, y, w, 1, c)
		if j % 3:
			_bar(img, x + 6, y - 1, w - 12, 1, c)
			_bar(img, x - 5, y + 2, int(w / 2), 1, c)
	if path in [1, 3, 4, 7] and id % 3 != 0:
		var near_sun := sun.x + (11 if sun.x < 60 else -27)
		for i in 3:
			var d := near_sun + i * 6
			var y := 9 + absi(1 - i) * 3 + i
			_bar(img, d - 2, y, 2, 1, p[5])
			_bar(img, d, y + 1, 1, 1, p[5])
			_bar(img, d + 1, y, 2, 1, p[5])


static func _ridge(img: Image, p: Array, id: int, path: int, rng) -> void:
	var peak: int = 10 if path == 0 else 5 if path == 7 else 3
	var scale: float = rng.randf_range(.04, .11)
	for x in 120:
		var ridge := 23 + roundi(peak * sin(id + scale * x)) + roundi(2. * sin(.33 * x))
		var high: Color = p[3].lerp(p[1], .33)
		_bar(img, x, ridge, 1, 32 - ridge, high)
		if path == 0 and ridge < 18:
			_bar(img, x, ridge, 1, 1 + x % 3, p[2].lerp(high, .57))
		var hill := 29 + roundi(2. * sin(.13 * x + id)) + (x * id) % 2
		_bar(img, x, hill, 1, 35 - hill, p[3])
	var shade: Color = p[3].lerp(p[5], .38)
	if path in [0, 1, 5]:
		for i in 77:
			var x: int = rng.randi_range(0, 119)
			_pine(img, x, 32, rng.randi_range(5, 15), shade, p[3])
	elif path != 7:
		var x: int = 9 if id % 2 else 97
		for j in 12:
			var w: int = rng.randi_range(3, 7)
			var xx: int = x + rng.randi_range(-18, 20)
			if path in [2, 4] and j % 4 == 0:
				_bar(img, xx - 1, 13, 3, 17, shade)
				_bar(img, xx - 2, 12, 5, 3, shade)
				_bar(img, xx, 8, 1, 4, shade)
				_bar(img, xx, 8, 5, 2, PAINT.r)
			_house(img, xx, 32, w, shade, shade.lerp(p[5], .22), p[2])
	_bar(img, 0, 31, 120, 2, shade)


static func _bank(img: Image, p: Array, path: int, water: bool, sun: Vector2i, rng) -> void:
	var c: Color = p[4] if not water else Color("347385").lerp(p[3], .46)
	for y in range(32, 54):
		_bar(img, 0, y, 120, 1, c.lerp(p[5], int((y - 32) / 3) * .094))
	for i in 170:
		var x: int = rng.randi_range(0, 119)
		var y: int = rng.randi_range(32, 53)
		var light: Color = c.lerp(p[1] if i % 2 else p[5], rng.randf_range(.24, .58))
		var w: int = rng.randi_range(1, 7)
		if water:
			if absf(x - sun.x) < 14:
				light = p[2].lerp(c, .43)
			_bar(img, x, y, w, 1, light)
		else:
			_bar(img, x, y, w - 3 if w > 3 else 1, 1, light)
			if i % 7 == 0:
				_bar(img, x + 1, y - 2, 1, 2, light)
	if water:
		_bar(img, 0, 32, 120, 1, p[1].lerp(c, .43))
		for y in range(32, 48):
			_bar(img, sun.x - rng.randi_range(0, 8), y, rng.randi_range(3, 9), 1, p[2].lerp(c, .39))
	elif path == 7:
		for j in 19:
			var x := 84 - j * 2 + roundi(8. * sin(j * .4))
			_bar(img, x, 33 + j, j + 1, 1, p[1].lerp(p[4], .6))


static func _fringe(img: Image, p: Array, path: int, rng) -> void:
	for right in [false, true]:
		var x := 114 if right else 6
		if path in [0, 1, 5]:
			for j in 5:
				var rise: int = rng.randi_range(16, 43)
				_pine(img, x + rng.randi_range(-7, 7), 41 + j * 2, rise, p[5], p[6])
			if path == 1:
				for i in 26:
					_circle(img, x + rng.randi_range(-16, 16), rng.randi_range(-5, 9), rng.randi_range(2, 6), p[5 + i % 2])
		elif path in [2, 4, 6]:
			_house(img, x, 40, 8, p[6], p[5], p[2])
		var d := 1 if right else -1
		if rng.randi_range(0, 4) == 1:
			continue
		var deep: Color = p[5].darkened(.19)
		for j in 24:
			var xx := x + (7 - j) * d
			var y := 43 + int(j * .4) + int(j % 3 == 0)
			_bar(img, xx, y, 1, 12, deep)
			_bar(img, xx, y + 1, 1, 1, p[4].lerp(p[5], .69))
		for i in 26:
			var xx: int = x + rng.randi_range(-6, 20) * -d
			var y: int = 49 + rng.randi_range(-2, 3) + int(absi(x - xx) / 3)
			var h: int = rng.randi_range(3, 9)
			var shade: Color = p[6] if i % 4 else p[5]
			var tilt: int = d * rng.randi_range(-3, 3)
			_line(img, xx, y, xx + tilt, y - h, shade)
			_bar(img, xx, y - 3, 1, 2, deep)
			if i % 5 == 0:
				_bar(img, xx + tilt, y - h, 2, 1, p[2])


static func _prop(img: Image, key: String, x: int, y: int, scale := 1, flip := false) -> void:
	if MOTIFS.has(key):
		_stamp(img, x, y, MOTIFS[key], scale, flip)
	elif SIGNS.has(key):
		_stamp(img, x, y, SIGNS[key], scale, flip)
	else:
		var name := "res://art/" + key + ".png"
		if not _art.has(name):
			var raw: Image = load(name).get_image()
			raw.convert(Image.FORMAT_RGBA8)
			if raw.has_mipmaps():
				raw.clear_mipmaps()
			_art[name] = raw
		var sprite: Image = _art[name]
		if flip or scale > 1:
			sprite = sprite.duplicate()
			if flip:
				sprite.flip_x()
			if scale > 1:
				sprite.resize(sprite.get_width() * scale, sprite.get_height() * scale, Image.INTERPOLATE_NEAREST)
		var offset := Vector2i(x - sprite.get_width() / 2, y - sprite.get_height())
		img.blit_rect_mask(sprite, sprite, Rect2i(Vector2i.ZERO, sprite.get_size()), offset)


static func _line(img: Image, x1: int, y1: int, x2: int, y2: int, color: Color) -> void:
	var length := maxi(1, maxi(absi(x1 - x2), absi(y1 - y2)))
	for i in length + 1:
		var f := float(i) / length
		_bar(img, roundi(lerpf(x1, x2, f)), roundi(lerpf(y1, y2, f)), 1, 1, color)


static func _wheel(img: Image, x: int, y: int, r: int, teeth := false) -> void:
	for i in 10:
		var a: float = i * TAU / 10.
		var xx := x + roundi(r * cos(a))
		var yy := y + roundi(r * sin(a))
		if teeth:
			_bar(img, xx - 3, yy - 3, 7, 7, PAINT.t)
			_bar(img, xx - 2, yy - 2, 5, 5, PAINT.g)
		_line(img, x, y, xx, yy, PAINT.t)
		_line(img, x, y + 1, xx, yy + 1, PAINT.o if teeth else PAINT.d)
	for i in range(8 * r):
		var a: float = i * TAU / (8 * r)
		for j in 4:
			var k := r - j
			var color: Color = [PAINT.t, PAINT.e if i > 4 * r else PAINT.s, PAINT.g if teeth else PAINT.b, PAINT.t][j]
			_bar(img, x + roundi(k * cos(a)), y + roundi(k * sin(a)), 1, 1, color)
	_circle(img, x, y, 3, PAINT.t)
	_circle(img, x, y, 2, PAINT.l)
	_circle(img, x + 1, y, 1, PAINT.b)


static func _timber(img: Image, y: int, dark: Color, edge: Color, rng) -> void:
	_bar(img, 0, y, 120, 54 - y, dark)
	for j in range(y + 1, 54, 4):
		_bar(img, 0, j, 120, 3, dark.lerp(edge, .31))
		_bar(img, 0, j, 120, 1, dark.lerp(edge, .68))
		for k in 20:
			_bar(img, rng.randi_range(0, 113), j + rng.randi_range(1, 2), rng.randi_range(1, 13), 1, dark.lerp(edge, rng.randf_range(.1, .49)))


static func _table(img: Image, x: int, scene: String, obj: String, p: Array, rng) -> void:
	var desk := scene == "desk"
	var market := scene == "counter"
	# Timber frame around the open workshop, with hanging goods or books.
	for left in [true, false]:
		var dx := 6 if left else 108
		for i in 3:
			_bar(img, dx - 6 + i * 5, 0, 6, 47, PAINT.t)
			_bar(img, dx - 5 + i * 5, 0, 4, 47, PAINT.b if i != 2 else PAINT.s)
		_line(img, dx, 14, dx + (15 if left else -15), 0, PAINT.e)
	_bar(img, 0, 0, 120, 2, PAINT.t)
	_bar(img, 0, 2, 120, 1, PAINT.b)
	if market:
		for i in 14:
			var light: bool = i % 2 == 0
			_bar(img, i * 9, 0, 9, 6, PAINT.w if light else PAINT.r)
			_circle(img, i * 9 + 4, 6, 4, PAINT.e if light else PAINT.p, .63)
	elif desk:
		for i in 2:
			var xx := 14 + i * 90
			_bar(img, xx, 0, 1, 10, PAINT.g)
			_prop(img, "lantern", xx, 22)
	else:
		_bar(img, 83, 0, 2, 9, PAINT.t)
		_prop(img, "craft", 82, 19)
	_timber(img, 34, p[5].lerp(PAINT.t, .63), PAINT.d, rng)
	_circle(img, x, 44, 22, PAINT.t, .16)
	if desk:
		_prop(img, "book" if obj != "science" else "scroll", 18, 46)
		_prop(img, "ink" if obj != "ink" else "feather", 96, 45)
	elif market:
		_prop(img, "spices" if obj != "spices" else "sack", 24, 45)
		_prop(img, "coin" if obj != "coin" else "seal", 99, 47)
	else:
		_prop(img, "craft" if obj != "herbs" else "sack", 17, 47)
		_prop(img, "craft/logs", 101, 47, 2)
	match obj:
		"purse":
			_prop(img, "sack", x - 8, 40, 2)
			for i in 3:
				_prop(img, "coin", x + 6 + 8 * i, 44 - i * 4)
		"millstone":
			_circle(img, x, 30, 16, PAINT.k)
			_circle(img, x - 2, 30, 15, PAINT.a)
			_circle(img, x - 3, 30, 13, PAINT.c)
			for i in 11:
				var a := i * TAU / 11.
				_line(img, x - 4, 30, x - 4 + int(12 * cos(a)), 30 + int(12 * sin(a)), PAINT.a)
			_circle(img, x - 3, 30, 4, PAINT.k)
		"wheel", "gear", "axle":
			if obj == "axle":
				_prop(img, "beams", x + 8, 45, 2)
				_wheel(img, x - 12, 32, 11)
			else:
				_wheel(img, x, 30, 15, obj == "gear")
		"mint", "luck":
			_prop(img, "coin", x - 7, 46, 2)
			_prop(img, "craft" if obj == "mint" else "star", x + 12, 44)
		"tide", "tower", "chart", "flags", "charter", "storm":
			_prop(img, "map" if obj != "charter" else "scroll", x - 3, 46, 2)
			_prop(img, {"tide":"sea", "tower":"village/tower", "chart":"compass", "flags":"flag", "charter":"seal", "storm":"rune"}[obj], x + 13, 44)
		_:
			_prop(img, obj, x, 45, 2)


static func _dock(img: Image, edge: int, y: int, right := false) -> void:
	for i in 4:
		var x := edge + i * 11 * (1 if right else -1)
		_bar(img, x - 2, y - 3, 5, 14, PAINT.t)
		_bar(img, x - 1, y - 1, 2, 11, PAINT.s)
		_bar(img, x - 2, y - 3, 5, 1, PAINT.e)
	_bar(img, edge if right else 0, y, 120 - edge if right else edge, 3, PAINT.b)
	_bar(img, edge if right else 0, y, 120 - edge if right else edge, 1, PAINT.e)


static func _bridge(img: Image, x: int, y: int) -> void:
	for j in range(-35, 36):
		var q := y + int(j * j / 230)
		if j % 9 == 0:
			_bar(img, x + j - 1, q - 7, 3, 22, PAINT.t)
			_bar(img, x + j - 1, q - 6, 1, 16, PAINT.d)
		_bar(img, x + j, q - 5, 1, 1, PAINT.e)
		_bar(img, x + j, q - 4, 1, 1, PAINT.t)
		_bar(img, x + j, q, 1, 4, PAINT.b if j % 4 == 0 else PAINT.s)
		_bar(img, x + j, q, 1, 1, PAINT.e)
		_bar(img, x + j, q + 3, 1, 1, PAINT.t)
	_prop(img, "craft/villager3_0", x - 12, y)
	_prop(img, "craft/wagon", x + 4, y + 1)


static func _ship(img: Image, x: int, obj: String, p: Array) -> void:
	var y := 43
	var black := obj == "black"
	var stripe: Color = PAINT.k if black else PAINT.r if obj in ["gale", "pennant"] else PAINT.o
	var sail: Color = PAINT.v if black else PAINT.w
	# Two rigged masts and a curved clinker-built hull.
	_line(img, x - 34, 27, x + 9, 38, PAINT.t)
	for j in range(-28, 27):
		var bottom := y - int(pow(float(j) / 27., 6.) * 11.)
		var top := y - 8 - int(pow(float(j) / 26., 6.) * 7.)
		_bar(img, x + j, top, 1, bottom - top + 1, PAINT.t)
		_bar(img, x + j, top + 1, 1, 2, PAINT.l)
		_bar(img, x + j, top + 3, 1, 3, PAINT.s if j % 5 else PAINT.g)
		if j % 6 == 0:
			_bar(img, x + j, top + 4, 2, 2, PAINT.k)
	for side in [-1, 1]:
		var xx: int = x + 9 * side
		var h := 24 if side == -1 else 17
		var top := y - 11 - h
		_bar(img, xx - 1, top - 4, 3, 38 - top, PAINT.t)
		_bar(img, xx - 1, top - 4, 1, 37 - top, PAINT.d)
		_line(img, xx - 2, top, xx - 17, 30, PAINT.b)
		_bar(img, xx - 9, top, 19, 2, PAINT.t)
		for j in h:
			var bend := roundi(3. * sin(PI * j / h))
			var left := xx - 7 - bend
			_bar(img, left, top + 1 + j, 16, 1, PAINT.t)
			_bar(img, left + 1, top + j, 14, 1, sail)
			_bar(img, left + 2, top + j, 3, 1, stripe if black else PAINT.e)
			_bar(img, left + 11, top + j, 2, 1, stripe)
			if j % 8 == 7:
				_bar(img, left + 1, top + j, 14, 1, PAINT.k if black else PAINT.d)
		_bar(img, xx + 1, top - 4, 12, 2, PAINT.r)
		_bar(img, xx + 6, top - 3, 5, 2, PAINT.p)
	if black:
		_prop(img, "buccaneer", x - 11, 29)
	elif obj == "whale":
		_circle(img, x + 33, 41, 11, p[5], .41)
		_bar(img, x + 33, 32, 1, 7, PAINT.i)
		for j in [-1, 1]:
			_line(img, x + 33, 32, x + 33 + j * 4, 29, PAINT.i)
	elif obj == "ice":
		for j in 14:
			_bar(img, x - 36 - j / 2, 32 + j, j + 1, 1, PAINT.w)
			_bar(img, x - 36, 32 + j, j / 2 + 1, 1, PAINT.c)
	else:
		var emblem: String = {"shield":"defence", "pennant":"flag", "gale":"star"}.get(obj, obj)
		_prop(img, emblem, x + 17, y - 4)
	for j in 18:
		_bar(img, x - 38 + j * 4, y + 1 + (j * 7) % 4, 4, 1, PAINT.i if j % 3 else p[2])

static func _tree(img: Image, x: int, y: int, p: Array, rng, willow := false, apples := false):
	var deep: Color = p[5].lerp(PAINT.m, .43)
	var crown: Color = p[6].lerp(PAINT.n, .55)
	var lit: Color = p[1].lerp(PAINT.y, .69)
	_bar(img, x - 3, y - 22, 7, 23, PAINT.t)
	_bar(img, x - 2, y - 20, 2, 20, PAINT.s)
	_bar(img, x - 5, y, 12, 2, PAINT.t)
	for i in 7:
		var dx: int = rng.randi_range(-13, 14)
		_line(img, x, y - 7, x + dx, y - 22, PAINT.t)
		_line(img, x, y - 8, x + dx, y - 23, PAINT.b)
	for i in 26:
		var xx: int = x + rng.randi_range(-15, 15)
		var yy: int = y - 21 - int(i / 3.) - rng.randi_range(0, 5) + int(absi(x - xx) / 4)
		var r: int = rng.randi_range(4, 8)
		_circle(img, xx, yy + 1, r, deep, .76)
		_circle(img, xx - 1, yy - 1, r - 1, crown, .73)
		for j in 7:
			_bar(img, xx + rng.randi_range(-4, 3), yy - rng.randi_range(1, 4), 2, 1, lit)
		if willow:
			var h: int = rng.randi_range(6, 18)
			_bar(img, xx - r, yy + 2, 2, h, crown)
			_bar(img, xx - r - 1, yy + 3, 1, h - 1, lit)
		if apples:
			_bar(img, xx, yy, 2, 2, PAINT.p)
			_bar(img, xx, yy, 1, 1, PAINT.f)


static func _gate(img: Image, x: int, obj: String, p: Array) -> void:
	var frost := obj == "frost"
	var y := 44
	var color: Color = PAINT.c if frost else PAINT.d if obj == "oak" else PAINT.a.lerp(p[1], .42)
	for i in range(-39, 39):
		var h := 17 + int((i + 40) % 7 < 4) * 3
		if absi(i) < 11:
			h = 24
		var end := y if absi(i) > 6 else 31 + int(i * i / 9.)
		_bar(img, x + i, y - h, 1, h + end - y, PAINT.k)
		for j in range(y - h + 1, end):
			if obj == "oak":
				if (i + 40) % 4:
					_bar(img, x + i, j, 1, 1, PAINT.b if i % 2 else PAINT.s)
			elif j % 4 and (i + 40 + (j / 4 % 2) * 3) % 6:
				_bar(img, x + i, j, 1, 1, color.darkened(.06 * ((i + 43) / 4 % 4)))
		_bar(img, x + i, y - h, 1, 1, PAINT.w if frost else PAINT.e)
		if frost and (i + 40) % 3 == 1:
			_bar(img, x + i, y - h, 1, (i + 41) % 5, PAINT.i)
	for xx in [x - 24, x + 24]:
		_prop(img, "village/tower", xx, y - 2)
		_prop(img, "flag", xx, y - 24, 1, xx > x)
	if obj == "guard":
		_prop(img, "army", x - 8, 45)
		_prop(img, "army", x + 10, 45, 1, true)
	elif obj == "toll":
		_prop(img, "craft/wagon", x - 10, 48, 2)
		_prop(img, "coin", x + 10, 47)
	elif obj in ["hall", "council"]:
		_prop(img, "village/town2" if obj == "hall" else "village/keep0", x, 30)
		_prop(img, "craft/villager3_0", x + 9, 47)
	else:
		_prop(img, "lantern" if frost else "defence", x, 27)


static func _yard(img: Image, x: int, obj: String, rng) -> void:
	_prop(img, "village/house2", 23, 39)
	_prop(img, "craft/scaff", 95, 43)
	_prop(img, "craft/logs", 21, 46, 2)
	if obj in ["shed", "loft"]:
		_prop(img, "village/store" if obj == "shed" else "village/house2", x, 45, 2)
		if obj == "loft":
			_prop(img, "craft/stack", x + 19, 44)
	elif obj == "bricks":
		for j in 6:
			for i in range(7 - int(j / 2)):
				var xx := x - 30 + i * 9 + int(j / 2) * 4
				_bar(img, xx, 42 - j * 5, 9, 5, PAINT.t)
				_bar(img, xx, 42 - j * 5, 8, 4, PAINT.r.lerp(PAINT.b, rng.randf()))
				_bar(img, xx, 42 - j * 5, 8, 1, PAINT.d)
	elif obj == "ram":
		for xx in [x - 10, x + 10]:
			_bar(img, xx, 24, 3, 18, PAINT.t)
			_wheel(img, xx, 41, 5)
		_bar(img, x - 19, 19, 37, 5, PAINT.b)
		_bar(img, x - 20, 18, 39, 2, PAINT.d)
		_bar(img, x - 24, 28, 43, 7, PAINT.t)
		_bar(img, x - 23, 29, 40, 4, PAINT.s)
		_bar(img, x - 23, 29, 7, 4, PAINT.c)
	elif obj == "lift":
		_bar(img, x + 4, 8, 5, 37, PAINT.t)
		_bar(img, x - 19, 9, 36, 3, PAINT.d)
		_bar(img, x - 17, 11, 1, 16, PAINT.t)
		_wheel(img, x + 5, 32, 9)
		_prop(img, "beams", x - 16, 37)
	else:
		_prop(img, obj, x, 45, 2)
	_prop(img, "craft/villager2_0", 89, 46)


static func _mill(img: Image, x: int, obj: String, water: bool) -> void:
	if water:
		_dock(img, x + 18, 41)
		_prop(img, "village/store", x - 8, 40, 2)
		_wheel(img, x + 13, 33, 12)
		if obj == "saw":
			_prop(img, "craft/logs", x - 22, 44, 2)
	else:
		_prop(img, "village/mill", x, 45, 2)
		for j in 4:
			var a := j * PI * .5 + PI * .24
			for z in range(2, 17):
				var w := 2 if z < 6 else 4
				_bar(img, x + roundi(z * cos(a)) - 1, 17 + roundi(z * sin(a)), w, 3, PAINT.e)
		_circle(img, x, 17, 2, PAINT.t)
		_prop(img, "seal" if obj == "seal" else "grain", x - 20, 46)


static func _mine(img: Image, x: int, obj: String, p: Array, rng) -> void:
	for i in 24:
		var xx: int = x + rng.randi_range(-37, 36)
		var yy: int = 21 + int(absf(x - xx) * .5) + rng.randi_range(-5, 2)
		var r: int = rng.randi_range(6, 13)
		_circle(img, xx, yy, r, p[5])
		_circle(img, xx - 1, yy - 2, r - 2, p[3])
		_bar(img, xx - 6, yy - 5, rng.randi_range(3, 8), 1, p[4])
	_circle(img, x, 35, 19, PAINT["#"])
	_bar(img, x - 17, 29, 35, 16, PAINT["#"])
	for xx in [x - 16, x + 14]:
		_bar(img, xx, 19, 5, 26, PAINT.t)
		_bar(img, xx + 1, 19, 2, 24, PAINT.s)
	_bar(img, x - 21, 16, 44, 5, PAINT.t)
	_bar(img, x - 22, 16, 46, 2, PAINT.d)
	_prop(img, "lantern", x + 14, 32)
	if obj == "lift":
		_bar(img, x, 8, 2, 26, PAINT.d)
		_wheel(img, x, 14, 7, true)
		_prop(img, "barrel", x, 43)
	elif obj == "pump":
		_wheel(img, x, 34, 12, true)
		_bar(img, x + 12, 30, 5, 15, PAINT.a)
	elif obj == "cart":
		_prop(img, "craft/wagon", x - 5, 44, 2)
		_prop(img, "craft/villager2_0", x + 7, 45)
	else:
		_prop(img, "ember" if obj == "ore" else obj, x - 2, 45, 2)


static func _stall(img: Image, x: int, obj: String) -> void:
	_prop(img, "village/house3", x - 25, 38)
	_prop(img, "craft/market", x, 45, 3)
	if obj in ["cloth", "sails"]:
		for i in 6:
			_bar(img, x - 20 + i * 7, 27, 6, 16 - i % 3 * 2, [PAINT.p, PAINT.k, PAINT.h, PAINT.g, PAINT.c, PAINT.r][i])
			_bar(img, x - 18 + i * 7, 27, 1, 16 - i % 3 * 2, PAINT.w)
		if obj == "sails":
			_prop(img, "sea", x + 24, 44)
	elif obj == "house":
		_prop(img, "village/store", x + 17, 46)
		_prop(img, "craft/wagon", x - 30, 43)
	else:
		for j in [-1, 0, 1]:
			_prop(img, obj, x + j * 15, 46 - int(j == 0))
	_prop(img, "craft/villager3_0", x + 30, 46)

static func _rover(img: Image, x: int, scene: String, obj: String, p: Array) -> void:
	if scene == "rider":
		var key: String = {"banner":"flag", "mail":"scroll", "cloth":"sack"}[obj]
		_prop(img, "craft/villager3_0", x, 29, 2)
		_prop(img, key, x + 10, 26, 1, true)
		_prop(img, "horse", x, 47, 2)
		return
	var sled := scene == "sled"
	var y := 41
	for i in range(-25, 26):
		_bar(img, x + i, y - 10, 1, 9, PAINT.b if i % 4 else PAINT.t)
		_bar(img, x + i, y - 8, 1, 1, PAINT.d)
	if sled:
		_bar(img, x - 27, 45, 56, 2, PAINT.t)
		_bar(img, x - 29, 44, 56, 1, PAINT.e)
		for xx in [x - 20, x, x + 20]:
			_bar(img, xx, 40, 3, 5, PAINT.t)
		_line(img, x - 30, 40, x - 27, 46, PAINT.b)
		_prop(img, "craft/logs" if obj == "wood" else "sack", x, 34, 2)
		if obj == "wolf":
			_prop(img, "wolf", x - 36, y + 7)
	else:
		_circle(img, x, y - 10, 20, PAINT.t, .74)
		_circle(img, x, y - 11, 19, PAINT.e, .68)
		_bar(img, x - 20, y - 10, 41, 10, PAINT.b)
		_bar(img, x - 21, y - 9, 42, 2, PAINT.d)
		for i in [-13, 0, 13]:
			_bar(img, x + i, y - 20, 1, 11, PAINT.s)
		for j in [-15, 15]:
			_wheel(img, x + j, y, 7, obj == "spring")
		for mark in [x - 20, x + 20]:
			_bar(img, mark, y - 14, 2, 11, PAINT.t)
		if obj == "ox":
			_prop(img, "ox", x - 28, y + 6)
		elif obj == "cloth":
			for j in 4:
				_bar(img, x - 12 + j * 6, 25, 5, 11, [PAINT.r, PAINT.g, PAINT.n, PAINT.v][j])
		else:
			_prop(img, "craft" if obj == "spring" else obj, x, y - 4)


static func _stargaze(img: Image, x: int, scene: String, obj: String, p: Array, rng) -> void:
	for i in 38:
		var a: float = rng.randf() * TAU
		var d: float = rng.randf_range(12., 23.)
		_bar(img, x + int(cos(a) * d * 1.4), 24 + int(sin(a) * d), 1, 1, PAINT.w)
	if scene == "altar":
		_bar(img, x - 9, 35, 18, 11, PAINT.k)
		for side in [-1, 1]:
			_bar(img, x + side * 7, 37, 2, 7, PAINT.g)
			_prop(img, "rune", x + side * 24, 44)
		for i in 3:
			_bar(img, x - 11 - i * 2, 44 + i * 2, 22 + 4 * i, 2, PAINT.v)
			_bar(img, x - 12 - i * 2, 44 + i * 2, 24 + 4 * i, 1, PAINT.c)
		_bar(img, x - 12, 35, 24, 2, PAINT.e)
		if obj == "disc":
			_circle(img, x, 21, 13, PAINT.v)
			_circle(img, x, 21, 12, PAINT.c)
			_circle(img, x, 21, 10, PAINT.i)
			_prop(img, "star", x, 27)
		elif obj == "home":
			_prop(img, "village/house3", x, 35, 2)
		elif obj == "trail":
			_prop(img, "rune", x, 35, 2)
			_prop(img, "boots", x + 11, 40)
		else:
			_prop(img, obj, x, 35, 2)
	elif scene == "portal":
		_circle(img, x, 27, 22, PAINT.u)
		_circle(img, x, 27, 20, PAINT.h)
		_circle(img, x, 27, 18, PAINT.z)
		_circle(img, x, 27, 16, p[5])
		_prop(img, "village/keep3", x, 44)
		_prop(img, "craft/villager3_0", x + 8, 46)
	elif obj == "crater":
		for i in 4:
			_circle(img, x, 41, 28 - i * 5, [PAINT.u, PAINT.r, PAINT.g, PAINT.p][i], .28)
		_prop(img, "ember", x, 41)
	elif obj in ["tower", "map"]:
		_prop(img, "village/tower" if obj == "tower" else "craft/villager3_0", x, 45, 2)
		var points := [Vector2i(28, 20), Vector2i(37, 13), Vector2i(45, 19), Vector2i(58, 4), Vector2i(75, 14), Vector2i(95, 8)]
		var last: Vector2i = points.front()
		for q in points:
			_line(img, last.x, last.y, q.x, q.y, PAINT.z)
			_bar(img, q.x, q.y - 1, 1, 3, PAINT.l)
			_bar(img, q.x - 1, q.y, 3, 1, PAINT.w)
			last = q
	elif obj == "eclipse":
		_circle(img, x, 21, 17, PAINT.p)
		_circle(img, x, 21, 16, PAINT.l)
		_circle(img, x + 1, 20, 15, PAINT.k)
	else:
		if obj != "star":
			for i in range(-4, 5):
				_line(img, x, 30 + i, x + 31 + absi(i) * 3, 1 + i * 2, PAINT.l if i % 2 else PAINT.z)
		_prop(img, "gem" if obj == "comet" else obj, x, 39, 2)


static func _woods(img: Image, x: int, scene: String, obj: String, p: Array, rng) -> void:
	var snow := scene == "frost"
	if obj == "pine":
		for i in 3:
			_pine(img, x - 18 + i * 18, 42, 31 if i != 1 else 41, p[5], p[6])
		_prop(img, "craft/logs", x, 46, 2)
		_prop(img, "axe", x + 19, 43)
	elif obj == "peak":
		for j in 34:
			_bar(img, x - j, 9 + j, 2 * j + 1, 1, PAINT.a)
			_bar(img, x - j, 9 + j, j + 1, 1, PAINT.c)
			_bar(img, x - j, 9 + j, maxi(0, 19 - j / 2), 1, PAINT.i)
			if j < 14:
				_bar(img, x - j, 9 + j, 2 * j + 1 - j / 4, 1, PAINT.w)
		_prop(img, "craft/villager4_0", x - 8, 44)
	elif obj in ["trail", "path"]:
		for i in 20:
			var dx := x + roundi(11 * sin(i * .39))
			_bar(img, dx - i, 33 + i, 2 * i + 1, 1, PAINT.i if snow else PAINT.e)
			if i % 2:
				_bar(img, dx + (3 if i % 4 == 1 else -3), 33 + i, 2, 1, p[5])
		_prop(img, "post", x + 25, 45, 2)
	elif obj in ["ranger", "house", "cottage"]:
		if not snow:
			_tree(img, x - 11, 42, p, rng)
		if obj == "ranger":
			_prop(img, "craft/villager2_0", x, 47, 3)
			_prop(img, "lantern" if snow else "leaf", x + 10, 43)
		else:
			_prop(img, "village/house3" if obj == "house" else "village/house0", x, 45, 2)
			if snow:
				_bar(img, x - 11, 19, 20, 2, PAINT.i)
				_bar(img, x - 15, 30, 29, 2, PAINT.w)
				_prop(img, "lantern", x + 18, 44)
			else:
				_prop(img, "craft/villager0_0", x + 18, 45)
	elif obj == "bridge":
		_tree(img, 27, 43, p, rng)
		_tree(img, 94, 43, p, rng)
		_bridge(img, 60, 24)
	elif obj in ["lineage","runes"]:
		_tree(img, x, 43, p, rng, false, true)
		if obj == "runes":
			_prop(img,"rune", x, 39)
		else:
			_prop(img,"craft/villager0_0", x + 15, 46, 2)
			_prop(img,"craft/villager4_0", x + 23, 47)
	elif obj in ["apple", "willow", "moon", "gate"]:
		_tree(img, x, 43, p, rng, obj == "willow", obj == "apple")
		if obj == "moon":
			_prop(img, "lantern", x - 18, 41)
		elif obj == "gate":
			_prop(img, "grapes", x + 10, 41)
			_prop(img, "village/tower", x - 19, 45)
	else:
		if not snow:
			_tree(img, x - 24, 44, p, rng)
			_tree(img, x + 26, 44, p, rng)
		if obj == "seed":
			_prop(img, "leaf", x, 44, 2)
		elif obj == "bee":
			_prop(img, "bloom", x - 9, 47)
			_prop(img, "bee", x + 3, 35, 2)
		else:
			_prop(img, obj, x, 45, 2)
	if snow:
		for i in 76:
			_bar(img, rng.randi_range(0, 119), rng.randi_range(0, 49), 1, 1, PAINT.w)

static func _harbor(img: Image, x: int, obj: String, p: Array) -> void:
	if obj == "gate":
		_prop(img, "village/keep3", x, 30)
		_prop(img, "village/boat", x - 20, 43)
		_dock(img, 86, 37, true)
	elif obj in ["bridge", "path"]:
		_dock(img, 27, 39)
		_dock(img, 94, 39, true)
		if obj == "bridge":
			_bridge(img, 60, 32)
		else:
			for j in range(30, 91, 4):
				_bar(img, j, 36 + (j % 3), 4, 2, PAINT.t)
				_bar(img, j, 35 + (j % 3), 4, 1, PAINT.d)
			_prop(img, "craft/villager0_0", x, 37)
	elif obj == "mill":
		_mill(img, x, obj, true)
	elif obj == "trough":
		for j in 7:
			_bar(img, x - 35 + j * 11, 22 + j * 2, 3, 24 - j * 2, PAINT.t)
		for j in 72:
			_bar(img, x - 38 + j, 17 + j / 6, 1, 8, PAINT.b)
			_bar(img, x - 38 + j, 18 + j / 6, 1, 3, PAINT.i)
		for j in 5:
			_bar(img, x + 33 + j, 30 + j, 1, 13, PAINT.c if j % 2 else PAINT.i)
		_circle(img, x + 36, 44, 10, PAINT.w, .23)
		_wheel(img, x - 14, 35, 12)
	elif obj == "cave":
		for j in range(-36, 70):
			var y := maxi(5, 10 + int(absf(j + 1) * .42) + j % 4)
			_bar(img, x + j, y, 1, 43 - y, p[5].darkened(.2))
			_bar(img, x + j, y, 1, 5 + absi(j % 7), p[3].darkened(.42))
			_bar(img, x + j, y, 1, 1, p[1].lerp(p[3], .56))
		for j in range(-16, 17):
			var y := 24 + int(absf(j) * .49) + (j * j) % 3
			_bar(img, x + j, y, 1, 43 - y, PAINT["#"])
			_bar(img, x + j, 42, 1, 2 + j % 2, p[4])
		for j in 7:
			_bar(img, x + j * 4, 39 + j, 8, 1, p[3])
		_dock(img, 28, 38)
		_prop(img, "village/boat", x, 44)
		_prop(img, "chest", 27, 39)
	elif obj in ["stilt", "house", "reed"]:
		_dock(img, x - 16, 40)
		_dock(img, x + 19, 38, true)
		_prop(img, "village/store" if obj == "house" else "craft/hut2" if obj == "reed" else "village/house0", x, 39, 2)
		_prop(img, "village/boat", x + 20, 48)
	elif obj == "log":
		for dx in [0, 9, -12]:
			_prop(img, "beams", x + dx, 45 + int(dx / 4))
		_prop(img, "craft/villager1_0", x + 2, 35)
	else:
		_dock(img, x - 21, 42)
		_prop(img, "craft/net", x - 32, 45)
		_prop(img, "craft/villager3_0", x - 26, 41)
		if obj in ["gem", "shell", "jug", "oars", "map", "chest", "flag"]:
			_dock(img, x + 25, 45)
		_prop(img, obj, x, 44, 2)


static func _camp(img: Image, x: int, obj: String, scene: String, p: Array, rng) -> void:
	var nomad := scene == "tent"
	if obj == "snow":
		_pine(img, x - 27, 43, 28, PAINT.v, PAINT.c)
		_pine(img, x + 22, 43, 26, PAINT.v, PAINT.c)
	for dx in [-21, 19]:
		_prop(img, "nomads" if nomad else "village/tower", x + dx, 40)
	if obj in ["flags", "line"]:
		for i in 5:
			_prop(img, "flag" if obj == "flags" else "army", x + i * 10 - 22, 29 + (i % 2) * 3)
		for i in 8:
			_prop(img, "village/person1", x + i * 7 - 26, 42, 2)
	elif obj in ["snow", "clan"]:
		_prop(img, "nomads", x, 45, 2)
		_prop(img, "craft/fire1", x + 18, 46)
		_prop(img, "craft/villager1_0", x + 25, 46)
	else:
		var tool: String = {"helmet":"helm", "bell":"alarm"}.get(obj, obj)
		if obj == "fire":
			_circle(img, x, 36, 17, PAINT.o.lerp(p[5], .63), .7)
			for j in 20:
				_bar(img, x + rng.randi_range(-12, 12), rng.randi_range(7, 32), 1, 1, PAINT.l)
		_prop(img, tool, x, 46, 2)
		_prop(img, "craft/villager1_0" if nomad else "village/person0", x - 22, 46, 2)


static func _prairie(img: Image, x: int, scene: String, obj: String, p: Array, rng) -> void:
	if scene == "pool" or obj == "well":
		_circle(img, x, 41, 39, p[2], .19)
		_circle(img, x, 40, 36, PAINT.c, .17)
		_circle(img, x, 39, 30, PAINT.a, .16)
		for i in 17:
			_bar(img, x + rng.randi_range(-27, 22), rng.randi_range(36, 43), 7, 1, PAINT.i)
		if obj == "well":
			_prop(img, "craft/well", x, 39, 2)
		elif obj == "net":
			_prop(img, "craft/net", x, 42, 2)
			_prop(img, "craft/villager1_0", x + 19, 40, 2)
		else:
			for q in [x - 26, x + 20]:
				var h := 28 if obj == "palm" else 19
				_bar(img, q, 39 - h, 4, h, PAINT.t)
				for i in range(0, h, 3):
					_bar(img, q + 1, 39 - i, 2, 2, PAINT.d)
				for sign_x in [-1, 1]:
					for j in range(1, 14):
						var y := 39 - h + int((j - 4) ** 2 / 10)
						_bar(img, q + sign_x * j, y, 1, 4, PAINT.m if j % 3 else PAINT.n)
						_bar(img, q + sign_x * j, y - 1, 1, 2, PAINT.y)
						_bar(img, q + sign_x * j, y - j / 2 - 3, 1, 3, PAINT.n)
			_prop(img, "berry" if obj == "palm" else "jug", x - 5, 46)
	elif scene == "meadow" or scene == "hay":
		for j in 85:
			var xx: int = rng.randi_range(12, 105)
			var y: int = rng.randi_range(35, 48)
			_bar(img, xx, y - 4, 1, 5, PAINT.o)
			_bar(img, xx, y - 7, 1, 4, PAINT.l)
			_bar(img, xx - 1, y - 4, 1, 2, PAINT.g)
		if scene == "hay":
			_prop(img, "craft/stack", x, 47, 3)
			_prop(img, "wheat", x + 18, 46)
		elif obj == "sun":
			_prop(img, "wheat", x, 47, 2)
			_prop(img, "coin", x + 13, 45)
		elif obj == "road":
			for j in 22:
				_bar(img, x - j + roundi(9 * cos(j * .4)), j + 32, 2 * j + 1, 1, PAINT.e)
			_prop(img, "post", x + 19, 46, 2)
		else:
			_prop(img, obj, x, 47, 2)
	else:
		_prop(img, "nomads", x - 31, 40)
		_prop(img, "craft/wagon", x + 25, 43)
		if obj == "hawk":
			_prop(img, "hawk", x, 33, 2)
			_prop(img, "post", x - 3, 46)
		else:
			var tool: String = {"mule":"horse", "stall":"craft/market"}.get(obj, obj)
			_prop(img, tool, x, 45, 2)


# Shallows and winter leads use flat-bottomed craft. The cargo changes
# the silhouette above the deck instead of replacing a sail with an emblem.
static func _shallows(img: Image, scene: String, obj: String, cargo: String, x: int) -> void:
	if scene == "drift":
		for j in [Vector3i(-28, 45, 10), Vector3i(27, 36, 9), Vector3i(0, 40, 23)]:
			var xx: int = x + j.x
			for k in 6:
				_circle(img, xx, j.y - k, j.z + k / 2, PAINT.a if k < 2 else PAINT.c, .2)
			_circle(img, xx, j.y - 6, j.z + 2, PAINT.w, .19)
		if obj in ["tribute", "seal"]:
			_prop(img, "chest" if obj == "tribute" else "seal", x, 36, 2)
		elif obj == "rock":
			_prop(img, "rune", x, 36, 2)
		else:
			_line(img, x + 13, 32, x - 3, 35, PAINT.a)
			_line(img, x - 3, 35, x, 42, PAINT.v)
			if obj == "melt":
				_prop(img, "village/boat", x + 25, 44)
			else:
				_prop(img, "wolf", x - 7, 34)
	elif scene == "wharf":
		_dock(img, x + 7, 39)
		_prop(img, "village/boat", x + 23, 44)
		if obj in ["flags", "cloth"]:
			for j in 3:
				var xx := x + 2 - 15 * j
				_bar(img, xx, 8 + j * 4, 2, 31 - j * 4, PAINT.t)
				_bar(img, xx + 1, 9 + j * 4, 13, 8, [PAINT.r, PAINT.w, PAINT.g][j])
				_bar(img, xx + 2, 11 + j * 4, 11, 2, PAINT.a if obj == "cloth" else PAINT.p)
			if obj == "cloth":
				_prop(img, "loom", x - 5, 45)
		elif obj == "crew":
			for j in 4:
				_prop(img, "craft/villager%d_0" % j, x - j * 11, 39, 2)
		elif obj == "diver":
			_prop(img, "craft/net", x - 10, 39, 2)
			_prop(img, "shell", x + 8, 50)
			for y in [40, 37, 32, 28]:
				_circle(img, x + 8 + y % 4, y, 1, PAINT.i)
		else:
			_prop(img, obj, x - 13, 39, 2)
			_prop(img, "craft/villager3_0", x + 3, 39)
	else:
		if obj == "ford":
			_prop(img, "ox", x, 45, 2)
			_prop(img, "ox", x + 26, 39)
			for n in 6:
				_bar(img, x - 12 + 4 * n, 41 + n % 2, 6, 2, PAINT.i)
			return
		for j in 6:
			_bar(img, x - 30 + j, 37 + j, 61 - j * 2, 1, PAINT.t if j % 3 == 2 else PAINT.d)
		_prop(img, "craft/villager1_0", x - 20, 37)
		if obj == "mail":
			_prop(img, "flag", x - 11, 32)
		elif obj == "grain":
			_prop(img, "sack", x - 2, 37, 2)
		else:
			_prop(img, obj, x - 1, 37, 2)
		if cargo != "gull":
			_prop(img, cargo, x + 16, 37)
		else:
			_prop(img, "village/boat", x + 27, 46)


static func _ritual(img: Image, x: int, obj: String) -> void:
	if obj == "rain":
		for j in 7:
			var point := Vector2i(12 + 15 * j, 10 + (j * 11) % 27)
			_line(img, point.x, point.y, point.x + 16, point.y - 14, PAINT.h)
			_circle(img, point.x, point.y, 2, PAINT.l)
			_bar(img, point.x, point.y, 1, 1, PAINT.w)
	elif obj in ["twins", "mirror"]:
		_circle(img, x, 25, 18, PAINT.g)
		_circle(img, x, 25, 16, PAINT.v)
		_circle(img, x, 25, 14, PAINT.c)
		_prop(img, "craft/villager3_0", x + 4, 36, 2, true)
		_prop(img, "craft/villager3_0", x - 16, 48, 3)
		if obj == "mirror":
			_line(img, x, 16, x - 9, 25, PAINT.w)
			_prop(img, "rune", x + 15, 45)
	else:
		if obj == "bridge":
			_bridge(img, x, 26)
		for j in 32:
			var phase := j * TAU / 32.
			var dx := roundi(cos(phase) * 24)
			var dy := roundi(sin(phase * (2 if obj == "knot" else 1)) * (6 if obj == "circle" else 15))
			if obj == "circle" and j % 4 == 0:
				_prop(img, "craft/fire1", x + dx, 40 + dy)
			else:
				_circle(img, x + dx, 23 + dy, 1 + j % 2, PAINT.h if j % 3 else PAINT.l)
		if obj != "bridge":
			_prop(img, {"dream":"star", "hearth":"fire", "knot":"loom", "circle":"rune"}[obj], x, 39, 2)


static func _settlers(img: Image, scene: String, obj: String, x: int, p: Array) -> void:
	match scene:
		"farm", "fence":
			_prop(img, "craft/hut2" if obj == "winter" else "craft/hut0", x + 18, 34, 2)
			for j in 5:
				var xx := x - 12 + j * 6
				_line(img, xx, 34, xx + (j - 2) * 8, 51, PAINT.w if obj == "winter" else PAINT.l)
			for j in 8:
				_bar(img, x - 30 + j * 8, 32, 2, 13, PAINT.t)
			for y in [35, 39]:
				_bar(img, x - 30, y, 59, 2, PAINT.s)
			_prop(img, "craft/villager0_0", x - 16, 48, 2)
			if obj == "wheat":
				_prop(img, "craft/stack", x + 11, 46, 2)
		"oven":
			_circle(img, x, 34, 18, PAINT.t)
			_circle(img, x, 34, 16, PAINT.r)
			_circle(img, x, 35, 11, PAINT.t)
			_bar(img, x - 21, 38, 42, 12, PAINT.b)
			_prop(img, "fire", x, 38)
			_prop(img, "loaf", x - 16, 45)
			_prop(img, "army" if obj == "service" else "wheat", x + 18, 45)
		"herd":
			for j in 4:
				_prop(img, "horse" if obj == "relay" else obj, x - 24 + j * 16, 36 + 3 * (j % 2))
			_prop(img, "craft/villager1_0", x + 21, 48, 2)
			if obj == "relay":
				_prop(img, "scroll", x + 9, 45)
		"mound":
			for y in range(32, 49):
				var width := roundi(10 + sqrt(y - 32.) * 7)
				_bar(img, x - width, y, width * 2, 1, p[6] if y < 36 else p[5])
			_prop(img, "ember" if obj == "ember" else "rune", x, 34, 2)
			_prop(img, "craft/villager2_0", x + 19, 45)
		"campus":
			for j in 3:
				_prop(img, {"fair":"craft/market", "yard":"village/tower", "boundary":"post"}[obj], x - 23 + 22 * j, 35, 1)
			for j in 4:
				_prop(img, "village/person0" if obj == "yard" else "craft/villager%d_0" % j, x - 18 + j * 12, 47, 2)


static func _subject(img: Image, scene: String, obj: String, x: int, p: Array, rng) -> void:
	match scene:
		"desk", "bench", "counter":
			_table(img, x, scene, obj, p, rng)
		"ship":
			_ship(img, x, obj, p)
		"river", "shore":
			_harbor(img, x, obj, p)
		"garden", "grove", "frost":
			_woods(img, x, scene, obj, p, rng)
		"gate":
			_gate(img, x, obj, p)
		"tower":
			_prop(img, "village/tower", x, 48, 2)
			_prop(img, "village/house0", x - 20, 43)
			if obj == "stone":
				_prop(img, "craft/scaff", x + 16, 46, 2)
			elif obj == "frost":
				_prop(img, "alarm", x, 30)
				for j in 4:
					_bar(img, x - 12 + j * 7, 8, 5, 2, PAINT.w)
			else:
				_prop(img, "compass" if obj == "lens" else obj, x, 26)
		"yard":
			_yard(img, x, obj, rng)
		"mill":
			_mill(img, x, obj, obj in ["water", "saw"])
		"mine":
			_mine(img, x, obj, p, rng)
		"stall":
			_stall(img, x, obj)
		"rider", "cart", "sled":
			_rover(img, x, scene, obj, p)
		"sky", "altar", "portal":
			_stargaze(img, x, scene, obj, p, rng)
		"tent", "camp":
			_camp(img, x, obj, scene, p, rng)
		"pool", "dunes", "meadow", "hay":
			_prairie(img, x, scene, obj, p, rng)
		"forge":
			_timber(img, 35, PAINT.t, PAINT.s, rng)
			_prop(img, "village/tower", x - 24, 36)
			_prop(img, "fire", x - 23, 40)
			_prop(img, "craft/logs", x + 19, 47, 2)
			if obj == "spirit":
				_prop(img, "craft/villager4_0", x, 44, 3)
				_prop(img, "star", x + 11, 27)
			else:
				_prop(img, obj, x, 45, 2)
		_:
			push_error("Missing card scene " + scene)


static func _paint(id: int, path: int) -> Image:
	var img := Image.create(120, 54, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7001 + id * 1973
	var p := []
	# Solar time differs across the nine trios in each path. Keep the original
	# local colours, especially the blue of ice and the violet of the stars.
	var weather := (id / 24 + path * 2) % 9
	var inks := ["e9b267", "375e84", "b8604e", "ecddaa", "293657", "917580", "75aa92", "e49a68", "322545"]
	var hues := [.1, .23, .18, .21, .38, .16, .28, .22, .37]
	for i in LAND[path].size():
		var weight: float = hues[weather] * (.15 if i == 2 else .5 if i > 4 else 1.)
		p.append(Color(LAND[path][i]).lerp(Color(inks[weather]), weight))
	var x := 69 + rng.randi_range(-6, 6) if id % 2 else 49 + rng.randi_range(-6, 6)
	var sun := Vector2i(28 if id % 2 else 92, rng.randi_range(10, 22))
	_sky(img, p, id, path, sun, rng)
	_ridge(img, p, id, path, rng)
	# New sets without art borrow the first composition on the same path.
	var row := id / 3 - 3
	if row < 0 or row >= PAINTINGS.size():
		row = posmod(path - 3, LAND.size())
	var subjects: PackedStringArray = PAINTINGS[row][id % 3].split(" ")
	var water := subjects[0] in ["river", "shore", "ship", "drift", "barge", "wharf"] or subjects[1] in ["water","saw"]
	_bank(img, p, path, water, sun, rng)
	_circle(img, x, 45, 18, p[5].lerp(p[4], .23), .18)
	match subjects[0]:
		"drift", "wharf", "barge":
			_shallows(img, subjects[0], subjects[1], subjects[2] if subjects.size() > 2 else "", x)
		"ritual":
			_ritual(img, x, subjects[1])
		"herd", "oven", "fence", "farm", "campus", "mound":
			_settlers(img, subjects[0], subjects[1], x, p)
		_:
			_subject(img, subjects[0], subjects[1], x, p, rng)
	_fringe(img, p, path, rng)
	return img
