-- VoiceLines (ModuleScript)
-- Lugar en Studio: ReplicatedStorage > Shared > VoiceLines
-- Datos de las voces: donde esta cada frase dentro de los audios largos ("sprites") de cada idioma.
-- Lo lee Shared/Voice.lua. Con los datos vacios no suena nada y nada da error.
--
--   Sprites.en[1] = "rbxassetid://..."          audios largos subidos a Roblox (uno o varios por idioma)
--   Lines["N_Louie_1"] = {en = {s = 1, t = 12.34, d = 2.8}, es = {s = 1, t = 3.2, d = 3.1}}
--       s = numero de sprite, t = segundo donde empieza la frase, d = lo que dura
--
-- Los bloques DATA y GENERATED los escribe tools/voice/sync_lines.py (DATA solo si se le pasa --manifest).
-- Guion completo: tools/voice/lines.json.

local VoiceLines = {}

-- BEGIN DATA
VoiceLines.Sprites = {en = {}, es = {}}
VoiceLines.Lines = {}
-- END DATA

-- BEGIN GENERATED (tools/voice/sync_lines.py, no editar a mano)
VoiceLines.Speakers = {
	Narrator = {Pitch = 1.0},
	Alice = {Pitch = 0.97},
	Smiler = {Pitch = 0.95},
	MrTony = {Pitch = 1.0},
	MrsMartha = {Pitch = 0.98},
	Louie = {Pitch = 1.04},
	MrsRose = {Pitch = 0.98},
	MrJoe = {Pitch = 0.95},
	MissJune = {Pitch = 1.0},
	Ned = {Pitch = 1.02},
	MrsTheresa = {Pitch = 0.97},
	MrBob = {Pitch = 0.97},
	Penny = {Pitch = 1.08},
	ProfRay = {Pitch = 1.0},
	GrandpaGus = {Pitch = 0.95},
	MsDiana = {Pitch = 1.0},
	MrHank = {Pitch = 0.97},
	Lily = {Pitch = 1.02},
	Sam = {Pitch = 1.0},
	MrsChen = {Pitch = 0.9},
	DrPatel = {Pitch = 1.0},
	MrOmar = {Pitch = 0.93},
	GrannyMae = {Pitch = 0.88},
}

-- texto de la frase (en ingles o en espanol) -> id. La clave es un hash del texto ("djb2:largo"), no el texto,
-- para no duplicar el guion en el juego. Voice.IdForText calcula el mismo hash.
VoiceLines.Index = {
	["3519296006:64"] = "NAR_1", -- NAR_1 en
	["806963883:73"] = "NAR_1", -- NAR_1 es
	["1243641295:82"] = "NAR_2", -- NAR_2 en
	["1247367773:80"] = "NAR_2", -- NAR_2 es
	["4003649670:52"] = "NAR_3", -- NAR_3 en
	["3163205408:56"] = "NAR_3", -- NAR_3 es
	["67277159:49"] = "NAR_4", -- NAR_4 en
	["2905764576:41"] = "NAR_4", -- NAR_4 es
	["1145635877:69"] = "NAR_5", -- NAR_5 en
	["1473191207:80"] = "NAR_5", -- NAR_5 es
	["525633930:59"] = "NAR_6", -- NAR_6 en
	["1387480425:66"] = "NAR_6", -- NAR_6 es
	["165054294:47"] = "NAR_7", -- NAR_7 en
	["3914296722:47"] = "NAR_7", -- NAR_7 es
	["2395469337:60"] = "NAR_8", -- NAR_8 en
	["2856175085:60"] = "NAR_8", -- NAR_8 es
	["1888048448:34"] = "NAR_9", -- NAR_9 en
	["210822755:31"] = "NAR_9", -- NAR_9 es
	["3643684053:62"] = "N_MrTony_1", -- N_MrTony_1 en
	["3602119912:74"] = "N_MrTony_1", -- N_MrTony_1 es
	["2099255841:47"] = "N_MrTony_2", -- N_MrTony_2 en
	["18178573:50"] = "N_MrTony_2", -- N_MrTony_2 es
	["3731803959:55"] = "N_MrTony_3", -- N_MrTony_3 en
	["3202514718:65"] = "N_MrTony_3", -- N_MrTony_3 es
	["3587544013:43"] = "N_MrTony_T", -- N_MrTony_T en
	["3200821005:49"] = "N_MrTony_T", -- N_MrTony_T es
	["3074425256:38"] = "N_MrTony_H", -- N_MrTony_H en
	["4030749912:46"] = "N_MrTony_H", -- N_MrTony_H es
	["2954144844:50"] = "N_MrsMartha_1", -- N_MrsMartha_1 en
	["1799728869:59"] = "N_MrsMartha_1", -- N_MrsMartha_1 es
	["2951263089:55"] = "N_MrsMartha_2", -- N_MrsMartha_2 en
	["1898030027:64"] = "N_MrsMartha_2", -- N_MrsMartha_2 es
	["1898313978:40"] = "N_MrsMartha_3", -- N_MrsMartha_3 en
	["1932797437:59"] = "N_MrsMartha_3", -- N_MrsMartha_3 es
	["2222531840:33"] = "N_MrsMartha_T", -- N_MrsMartha_T en
	["4155608978:35"] = "N_MrsMartha_T", -- N_MrsMartha_T es
	["1326421133:42"] = "N_MrsMartha_H", -- N_MrsMartha_H en
	["2683011242:41"] = "N_MrsMartha_H", -- N_MrsMartha_H es
	["1578372192:39"] = "N_Louie_1", -- N_Louie_1 en
	["83271496:52"] = "N_Louie_1", -- N_Louie_1 es
	["3732868772:49"] = "N_Louie_2", -- N_Louie_2 en
	["1929283074:49"] = "N_Louie_2", -- N_Louie_2 es
	["3437122317:50"] = "N_Louie_3", -- N_Louie_3 en
	["2800278800:57"] = "N_Louie_3", -- N_Louie_3 es
	["826920514:36"] = "N_Louie_T", -- N_Louie_T en
	["3143551259:37"] = "N_Louie_T", -- N_Louie_T es
	["2589677067:42"] = "N_Louie_H", -- N_Louie_H en
	["2298875388:53"] = "N_Louie_H", -- N_Louie_H es
	["592957770:44"] = "N_MrsRose_1", -- N_MrsRose_1 en
	["3052874702:49"] = "N_MrsRose_1", -- N_MrsRose_1 es
	["3964515650:50"] = "N_MrsRose_2", -- N_MrsRose_2 en
	["3865453326:58"] = "N_MrsRose_2", -- N_MrsRose_2 es
	["3839818400:39"] = "N_MrsRose_3", -- N_MrsRose_3 en
	["1176183428:47"] = "N_MrsRose_3", -- N_MrsRose_3 es
	["1129187185:53"] = "N_MrsRose_T", -- N_MrsRose_T en
	["3983474933:53"] = "N_MrsRose_T", -- N_MrsRose_T es
	["1721216543:51"] = "N_MrsRose_H", -- N_MrsRose_H en
	["215011756:48"] = "N_MrsRose_H", -- N_MrsRose_H es
	["4226366236:28"] = "N_MrJoe_1", -- N_MrJoe_1 en
	["2339957514:38"] = "N_MrJoe_1", -- N_MrJoe_1 es
	["3860047330:42"] = "N_MrJoe_2", -- N_MrJoe_2 en
	["1193003898:47"] = "N_MrJoe_2", -- N_MrJoe_2 es
	["1918858615:50"] = "N_MrJoe_3", -- N_MrJoe_3 en
	["3896994366:54"] = "N_MrJoe_3", -- N_MrJoe_3 es
	["1941784627:45"] = "N_MrJoe_T", -- N_MrJoe_T en
	["1038783115:39"] = "N_MrJoe_T", -- N_MrJoe_T es
	["3960918939:34"] = "N_MrJoe_H", -- N_MrJoe_H en
	["2876578682:47"] = "N_MrJoe_H", -- N_MrJoe_H es
	["2351349383:56"] = "N_MissJune_1", -- N_MissJune_1 en
	["2072291961:56"] = "N_MissJune_1", -- N_MissJune_1 es
	["1019740325:46"] = "N_MissJune_2", -- N_MissJune_2 en
	["1637375250:59"] = "N_MissJune_2", -- N_MissJune_2 es
	["441302942:48"] = "N_MissJune_3", -- N_MissJune_3 en
	["112589662:56"] = "N_MissJune_3", -- N_MissJune_3 es
	["2160659599:31"] = "N_MissJune_T", -- N_MissJune_T en
	["3701216585:42"] = "N_MissJune_T", -- N_MissJune_T es
	["4257903591:41"] = "N_MissJune_H", -- N_MissJune_H en
	["1084854761:58"] = "N_MissJune_H", -- N_MissJune_H es
	["3569363126:44"] = "N_Ned_1", -- N_Ned_1 en
	["131603621:42"] = "N_Ned_1", -- N_Ned_1 es
	["3907913979:57"] = "N_Ned_2", -- N_Ned_2 en
	["3135482475:59"] = "N_Ned_2", -- N_Ned_2 es
	["4223467997:52"] = "N_Ned_3", -- N_Ned_3 en
	["3412991798:59"] = "N_Ned_3", -- N_Ned_3 es
	["2224130851:46"] = "N_Ned_T", -- N_Ned_T en
	["3435111807:46"] = "N_Ned_T", -- N_Ned_T es
	["1978376981:52"] = "N_Ned_H", -- N_Ned_H en
	["3800304468:40"] = "N_Ned_H", -- N_Ned_H es
	["1555883877:62"] = "N_MrsTheresa_1", -- N_MrsTheresa_1 en
	["4186477905:62"] = "N_MrsTheresa_1", -- N_MrsTheresa_1 es
	["266908989:47"] = "N_MrsTheresa_2", -- N_MrsTheresa_2 en
	["543106499:44"] = "N_MrsTheresa_2", -- N_MrsTheresa_2 es
	["1963768949:48"] = "N_MrsTheresa_3", -- N_MrsTheresa_3 en
	["351679226:66"] = "N_MrsTheresa_3", -- N_MrsTheresa_3 es
	["3194760299:43"] = "N_MrsTheresa_T", -- N_MrsTheresa_T en
	["132356064:46"] = "N_MrsTheresa_T", -- N_MrsTheresa_T es
	["2792050579:54"] = "N_MrsTheresa_H", -- N_MrsTheresa_H en
	["1249840374:56"] = "N_MrsTheresa_H", -- N_MrsTheresa_H es
	["157211068:34"] = "N_MrBob_1", -- N_MrBob_1 en
	["683776555:32"] = "N_MrBob_1", -- N_MrBob_1 es
	["1317590086:47"] = "N_MrBob_2", -- N_MrBob_2 en
	["480986879:58"] = "N_MrBob_2", -- N_MrBob_2 es
	["2239589597:46"] = "N_MrBob_3", -- N_MrBob_3 en
	["2712709348:53"] = "N_MrBob_3", -- N_MrBob_3 es
	["3938602178:37"] = "N_MrBob_T", -- N_MrBob_T en
	["2344293914:49"] = "N_MrBob_T", -- N_MrBob_T es
	["2332506783:43"] = "N_MrBob_H", -- N_MrBob_H en
	["509219783:45"] = "N_MrBob_H", -- N_MrBob_H es
	["2301230245:40"] = "N_Penny_1", -- N_Penny_1 en
	["3335342678:39"] = "N_Penny_1", -- N_Penny_1 es
	["1537077666:53"] = "N_Penny_2", -- N_Penny_2 en
	["1075472277:55"] = "N_Penny_2", -- N_Penny_2 es
	["3576419375:55"] = "N_Penny_3", -- N_Penny_3 en
	["2008133906:66"] = "N_Penny_3", -- N_Penny_3 es
	["3681421369:44"] = "N_Penny_T", -- N_Penny_T en
	["1881887602:43"] = "N_Penny_T", -- N_Penny_T es
	["3685348593:44"] = "N_Penny_H", -- N_Penny_H en
	["1703366450:53"] = "N_Penny_H", -- N_Penny_H es
	["4065110775:64"] = "N_ProfRay_1", -- N_ProfRay_1 en
	["1385990282:75"] = "N_ProfRay_1", -- N_ProfRay_1 es
	["2745089725:59"] = "N_ProfRay_2", -- N_ProfRay_2 en
	["3891611993:61"] = "N_ProfRay_2", -- N_ProfRay_2 es
	["614157551:60"] = "N_ProfRay_3", -- N_ProfRay_3 en
	["1738372932:62"] = "N_ProfRay_3", -- N_ProfRay_3 es
	["3685495960:49"] = "N_ProfRay_T", -- N_ProfRay_T en
	["2000552178:55"] = "N_ProfRay_T", -- N_ProfRay_T es
	["544740563:48"] = "N_ProfRay_H", -- N_ProfRay_H en
	["4106927634:54"] = "N_ProfRay_H", -- N_ProfRay_H es
	["3435358456:37"] = "N_GrandpaGus_1", -- N_GrandpaGus_1 en
	["3866019775:47"] = "N_GrandpaGus_1", -- N_GrandpaGus_1 es
	["2536730698:32"] = "N_GrandpaGus_2", -- N_GrandpaGus_2 en
	["425692566:38"] = "N_GrandpaGus_2", -- N_GrandpaGus_2 es
	["3105468715:52"] = "N_GrandpaGus_3", -- N_GrandpaGus_3 en
	["3751517034:73"] = "N_GrandpaGus_3", -- N_GrandpaGus_3 es
	["600119126:41"] = "N_GrandpaGus_T", -- N_GrandpaGus_T en
	["962195424:50"] = "N_GrandpaGus_T", -- N_GrandpaGus_T es
	["148470120:42"] = "N_GrandpaGus_H", -- N_GrandpaGus_H en
	["470878589:54"] = "N_GrandpaGus_H", -- N_GrandpaGus_H es
	["266186950:55"] = "N_MsDiana_1", -- N_MsDiana_1 en
	["2035729007:56"] = "N_MsDiana_1", -- N_MsDiana_1 es
	["4054912184:52"] = "N_MsDiana_2", -- N_MsDiana_2 en
	["1446014003:61"] = "N_MsDiana_2", -- N_MsDiana_2 es
	["1465387892:48"] = "N_MsDiana_3", -- N_MsDiana_3 en
	["1816278282:49"] = "N_MsDiana_3", -- N_MsDiana_3 es
	["129428176:36"] = "N_MsDiana_T", -- N_MsDiana_T en
	["2309563058:47"] = "N_MsDiana_T", -- N_MsDiana_T es
	["2977680511:44"] = "N_MsDiana_H", -- N_MsDiana_H en
	["1863201065:52"] = "N_MsDiana_H", -- N_MsDiana_H es
	["3199262994:60"] = "N_MrHank_1", -- N_MrHank_1 en
	["978154595:69"] = "N_MrHank_1", -- N_MrHank_1 es
	["2535448305:53"] = "N_MrHank_2", -- N_MrHank_2 en
	["766127382:55"] = "N_MrHank_2", -- N_MrHank_2 es
	["3696371011:61"] = "N_MrHank_3", -- N_MrHank_3 en
	["1133464169:63"] = "N_MrHank_3", -- N_MrHank_3 es
	["3912619685:58"] = "N_MrHank_T", -- N_MrHank_T en
	["3721552760:64"] = "N_MrHank_T", -- N_MrHank_T es
	["972266495:45"] = "N_MrHank_H", -- N_MrHank_H en
	["2497568614:60"] = "N_MrHank_H", -- N_MrHank_H es
	["1478084468:48"] = "N_Lily_1", -- N_Lily_1 en
	["3237239950:57"] = "N_Lily_1", -- N_Lily_1 es
	["1590503898:49"] = "N_Lily_2", -- N_Lily_2 en
	["3025763242:63"] = "N_Lily_2", -- N_Lily_2 es
	["2658077562:53"] = "N_Lily_3", -- N_Lily_3 en
	["1520784913:57"] = "N_Lily_3", -- N_Lily_3 es
	["643662494:54"] = "N_Lily_T", -- N_Lily_T en
	["2213810653:54"] = "N_Lily_T", -- N_Lily_T es
	["1964205156:41"] = "N_Lily_H", -- N_Lily_H en
	["2780944085:38"] = "N_Lily_H", -- N_Lily_H es
	["30687799:40"] = "N_Sam_1", -- N_Sam_1 en
	["443496102:45"] = "N_Sam_1", -- N_Sam_1 es
	["3708110554:50"] = "N_Sam_2", -- N_Sam_2 en
	["2088071062:51"] = "N_Sam_2", -- N_Sam_2 es
	["1367346578:49"] = "N_Sam_3", -- N_Sam_3 en
	["3561189822:48"] = "N_Sam_3", -- N_Sam_3 es
	["630630254:30"] = "N_Sam_T", -- N_Sam_T en
	["372027699:30"] = "N_Sam_T", -- N_Sam_T es
	["3136876168:43"] = "N_Sam_H", -- N_Sam_H en
	["325317153:47"] = "N_Sam_H", -- N_Sam_H es
	["3314470923:42"] = "N_MrsChen_1", -- N_MrsChen_1 en
	["2080929625:60"] = "N_MrsChen_1", -- N_MrsChen_1 es
	["3513127014:43"] = "N_MrsChen_2", -- N_MrsChen_2 en
	["1276424242:51"] = "N_MrsChen_2", -- N_MrsChen_2 es
	["3592922982:45"] = "N_MrsChen_3", -- N_MrsChen_3 en
	["1020397950:48"] = "N_MrsChen_3", -- N_MrsChen_3 es
	["2950630804:54"] = "N_MrsChen_T", -- N_MrsChen_T en
	["335932047:54"] = "N_MrsChen_T", -- N_MrsChen_T es
	["1551180426:48"] = "N_MrsChen_H", -- N_MrsChen_H en
	["1394186271:60"] = "N_MrsChen_H", -- N_MrsChen_H es
	["4133902100:50"] = "N_DrPatel_1", -- N_DrPatel_1 en
	["1035262352:63"] = "N_DrPatel_1", -- N_DrPatel_1 es
	["1586408140:53"] = "N_DrPatel_2", -- N_DrPatel_2 en
	["3131294956:54"] = "N_DrPatel_2", -- N_DrPatel_2 es
	["4265789831:62"] = "N_DrPatel_3", -- N_DrPatel_3 en
	["1217054987:76"] = "N_DrPatel_3", -- N_DrPatel_3 es
	["3915493941:42"] = "N_DrPatel_T", -- N_DrPatel_T en
	["2829357914:44"] = "N_DrPatel_T", -- N_DrPatel_T es
	["1603797288:42"] = "N_DrPatel_H", -- N_DrPatel_H en
	["498055708:54"] = "N_DrPatel_H", -- N_DrPatel_H es
	["2805893347:49"] = "N_MrOmar_1", -- N_MrOmar_1 en
	["2235367816:56"] = "N_MrOmar_1", -- N_MrOmar_1 es
	["1923977231:65"] = "N_MrOmar_2", -- N_MrOmar_2 en
	["1293960063:63"] = "N_MrOmar_2", -- N_MrOmar_2 es
	["3626213173:62"] = "N_MrOmar_3", -- N_MrOmar_3 en
	["3762203113:65"] = "N_MrOmar_3", -- N_MrOmar_3 es
	["164815952:46"] = "N_MrOmar_T", -- N_MrOmar_T en
	["4034666817:50"] = "N_MrOmar_T", -- N_MrOmar_T es
	["2600806947:46"] = "N_MrOmar_H", -- N_MrOmar_H en
	["3577488051:48"] = "N_MrOmar_H", -- N_MrOmar_H es
	["845086077:54"] = "N_GrannyMae_1", -- N_GrannyMae_1 en
	["3416653029:61"] = "N_GrannyMae_1", -- N_GrannyMae_1 es
	["3037974515:55"] = "N_GrannyMae_2", -- N_GrannyMae_2 en
	["449418148:69"] = "N_GrannyMae_2", -- N_GrannyMae_2 es
	["372340241:51"] = "N_GrannyMae_3", -- N_GrannyMae_3 en
	["3526583307:63"] = "N_GrannyMae_3", -- N_GrannyMae_3 es
	["1613853348:56"] = "N_GrannyMae_T", -- N_GrannyMae_T en
	["3656559801:56"] = "N_GrannyMae_T", -- N_GrannyMae_T es
	["4189186732:47"] = "N_GrannyMae_H", -- N_GrannyMae_H en
	["1627732800:65"] = "N_GrannyMae_H", -- N_GrannyMae_H es
	["1175795313:565"] = "A_Note1", -- A_Note1 en
	["296226052:598"] = "A_Note1", -- A_Note1 es
	["229851901:229"] = "A_Note2", -- A_Note2 en
	["734781742:238"] = "A_Note2", -- A_Note2 es
	["2082555096:240"] = "A_Note3", -- A_Note3 en
	["662331391:247"] = "A_Note3", -- A_Note3 es
	["1910983403:172"] = "A_Note4", -- A_Note4 en
	["305858815:181"] = "A_Note4", -- A_Note4 es
	["2852669219:154"] = "A_Note5", -- A_Note5 en
	["885786289:140"] = "A_Note5", -- A_Note5 es
	["1200723505:81"] = "A_Keys_Line", -- A_Keys_Line en
	["1863064463:81"] = "A_Keys_Line", -- A_Keys_Line es
	["2427049730:45"] = "A_Keys_Impatient", -- A_Keys_Impatient en
	["2147165587:55"] = "A_Keys_Impatient", -- A_Keys_Impatient es
	["312717852:60"] = "A_Keys_Clue", -- A_Keys_Clue en
	["821022425:60"] = "A_Keys_Clue", -- A_Keys_Clue es
	["3991656704:101"] = "A_Lost_Line", -- A_Lost_Line en
	["1663655116:124"] = "A_Lost_Line", -- A_Lost_Line es
	["554150740:39"] = "A_Lost_Impatient", -- A_Lost_Impatient en
	["4086122854:56"] = "A_Lost_Impatient", -- A_Lost_Impatient es
	["3654863651:57"] = "A_Lost_Clue", -- A_Lost_Clue en
	["4163909261:54"] = "A_Lost_Clue", -- A_Lost_Clue es
	["1232810891:78"] = "A_Count_Line", -- A_Count_Line en
	["667385651:74"] = "A_Count_Line", -- A_Count_Line es
	["1853113463:43"] = "A_Count_Impatient", -- A_Count_Impatient en
	["291592752:47"] = "A_Count_Impatient", -- A_Count_Impatient es
	["3171278060:43"] = "A_Count_Clue", -- A_Count_Clue en
	["1694198745:37"] = "A_Count_Clue", -- A_Count_Clue es
	["4204693796:21"] = "A_Fake_Thanks", -- A_Fake_Thanks en
	["720936087:20"] = "A_Fake_Thanks", -- A_Fake_Thanks es
	["3473867967:28"] = "A_Fake_Wait", -- A_Fake_Wait en
	["3098317700:32"] = "A_Fake_Wait", -- A_Fake_Wait es
	["1744998124:180"] = "A_Keys_End", -- A_Keys_End en
	["1343159096:192"] = "A_Keys_End", -- A_Keys_End es
	["729447324:132"] = "A_Lost_End", -- A_Lost_End en
	["270437900:134"] = "A_Lost_End", -- A_Lost_End es
	["889975169:170"] = "A_Count_End", -- A_Count_End en
	["2189701681:180"] = "A_Count_End", -- A_Count_End es
	["3071356818:12"] = "S_1", -- S_1 en
	["450117842:9"] = "S_1", -- S_1 es
	["2337494050:15"] = "S_2", -- S_2 en
	["2507614488:12"] = "S_2", -- S_2 es
	["2147896552:12"] = "S_3", -- S_3 en
	["2792436397:15"] = "S_3", -- S_3 es
}

-- END GENERATED

return VoiceLines
