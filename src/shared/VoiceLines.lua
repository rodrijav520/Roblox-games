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
VoiceLines.Sprites = {
	en = {"rbxassetid://111715031944604", "rbxassetid://80831171669850", "rbxassetid://88331113119607"},
	es = {"rbxassetid://96941117807413", "rbxassetid://122208280258141", "rbxassetid://103505522491531"},
}
VoiceLines.Lines = {
	NAR_1 = {en = {s = 1, t = 179.609, d = 2.962}, es = {s = 1, t = 194.045, d = 4.161}},
	NAR_2 = {en = {s = 1, t = 182.921, d = 5.903}, es = {s = 1, t = 198.556, d = 8.011}},
	NAR_3 = {en = {s = 1, t = 189.174, d = 2.334}, es = {s = 1, t = 206.917, d = 3.109}},
	NAR_4 = {en = {s = 1, t = 191.858, d = 2.751}, es = {s = 1, t = 210.376, d = 3.442}},
	NAR_5 = {en = {s = 1, t = 194.96, d = 3.584}, es = {s = 1, t = 214.169, d = 4.557}},
	NAR_6 = {en = {s = 1, t = 198.894, d = 3.294}, es = {s = 1, t = 219.076, d = 4.303}},
	NAR_7 = {en = {s = 1, t = 202.538, d = 2.544}, es = {s = 1, t = 223.729, d = 3.091}},
	NAR_8 = {en = {s = 1, t = 205.432, d = 3.328}, es = {s = 1, t = 227.17, d = 4.302}},
	NAR_9 = {en = {s = 1, t = 209.109, d = 2.173}, es = {s = 1, t = 231.822, d = 2.559}},
	N_MrTony_1 = {en = {s = 2, t = 125.83, d = 3.519}, es = {s = 2, t = 168.524, d = 4.238}},
	N_MrTony_2 = {en = {s = 2, t = 129.699, d = 3.922}, es = {s = 2, t = 173.112, d = 4.374}},
	N_MrTony_3 = {en = {s = 2, t = 133.972, d = 3.263}, es = {s = 2, t = 177.836, d = 3.424}},
	N_MrTony_T = {en = {s = 2, t = 140.762, d = 3.085}, es = {s = 2, t = 184.998, d = 3.466}},
	N_MrTony_H = {en = {s = 2, t = 137.585, d = 2.828}, es = {s = 2, t = 181.61, d = 3.038}},
	N_MrsMartha_1 = {en = {s = 2, t = 162.43, d = 4.056}, es = {s = 2, t = 208.891, d = 4.805}},
	N_MrsMartha_2 = {en = {s = 2, t = 166.836, d = 3.827}, es = {s = 2, t = 214.046, d = 4.129}},
	N_MrsMartha_3 = {en = {s = 2, t = 171.013, d = 2.454}, es = {s = 2, t = 218.526, d = 3.859}},
	N_MrsMartha_T = {en = {s = 2, t = 178.004, d = 2.643}, es = {s = 2, t = 226.816, d = 2.957}},
	N_MrsMartha_H = {en = {s = 2, t = 173.817, d = 3.837}, es = {s = 2, t = 222.735, d = 3.731}},
	N_Louie_1 = {en = {s = 2, t = 13.342, d = 2.811}, es = {s = 2, t = 43.35, d = 3.55}},
	N_Louie_2 = {en = {s = 2, t = 16.504, d = 3.196}, es = {s = 2, t = 47.25, d = 3.515}},
	N_Louie_3 = {en = {s = 2, t = 20.05, d = 4.053}, es = {s = 2, t = 51.115, d = 4.356}},
	N_Louie_T = {en = {s = 2, t = 28.564, d = 2.48}, es = {s = 2, t = 60.463, d = 3.225}},
	N_Louie_H = {en = {s = 2, t = 24.453, d = 3.761}, es = {s = 2, t = 55.821, d = 4.292}},
	N_MrsRose_1 = {en = {s = 2, t = 180.997, d = 2.692}, es = {s = 2, t = 230.122, d = 3.138}},
	N_MrsRose_2 = {en = {s = 2, t = 184.039, d = 3.449}, es = {s = 2, t = 233.61, d = 4.342}},
	N_MrsRose_3 = {en = {s = 2, t = 187.837, d = 3.107}, es = {s = 2, t = 238.302, d = 3.969}},
	N_MrsRose_T = {en = {s = 2, t = 196.42, d = 3.426}, es = {s = 2, t = 246.832, d = 4.167}},
	N_MrsRose_H = {en = {s = 2, t = 191.294, d = 4.775}, es = {s = 2, t = 242.621, d = 3.861}},
	N_MrJoe_1 = {en = {s = 2, t = 88.693, d = 2.989}, es = {s = 2, t = 125.706, d = 4.344}},
	N_MrJoe_2 = {en = {s = 2, t = 92.032, d = 2.967}, es = {s = 2, t = 130.399, d = 3.985}},
	N_MrJoe_3 = {en = {s = 2, t = 95.348, d = 3.462}, es = {s = 2, t = 134.734, d = 4.476}},
	N_MrJoe_T = {en = {s = 2, t = 102.476, d = 2.812}, es = {s = 2, t = 144.103, d = 3.295}},
	N_MrJoe_H = {en = {s = 2, t = 99.16, d = 2.966}, es = {s = 2, t = 139.56, d = 4.193}},
	N_MissJune_1 = {en = {s = 2, t = 31.394, d = 4.297}, es = {s = 2, t = 64.038, d = 3.833}},
	N_MissJune_2 = {en = {s = 2, t = 36.041, d = 3.134}, es = {s = 2, t = 68.221, d = 3.404}},
	N_MissJune_3 = {en = {s = 2, t = 39.525, d = 3.463}, es = {s = 2, t = 71.975, d = 3.369}},
	N_MissJune_T = {en = {s = 2, t = 47.091, d = 2.23}, es = {s = 2, t = 79.995, d = 2.564}},
	N_MissJune_H = {en = {s = 2, t = 43.339, d = 3.403}, es = {s = 2, t = 75.694, d = 3.951}},
	N_Ned_1 = {en = {s = 2, t = 239.439, d = 4.011}, es = {s = 3, t = 3.525, d = 3.864}},
	N_Ned_2 = {en = {s = 2, t = 243.8, d = 4.533}, es = {s = 3, t = 7.739, d = 4.4}},
	N_Ned_3 = {en = {s = 2, t = 248.683, d = 4.233}, es = {s = 3, t = 12.489, d = 4.776}},
	N_Ned_T = {en = {s = 2, t = 257.496, d = 3.08}, es = {s = 3, t = 21.295, d = 3.132}},
	N_Ned_H = {en = {s = 2, t = 253.266, d = 3.88}, es = {s = 3, t = 17.615, d = 3.33}},
	N_MrsTheresa_1 = {en = {s = 2, t = 200.195, d = 4.215}, es = {s = 2, t = 251.349, d = 3.823}},
	N_MrsTheresa_2 = {en = {s = 2, t = 204.76, d = 3.354}, es = {s = 2, t = 255.522, d = 3.197}},
	N_MrsTheresa_3 = {en = {s = 2, t = 208.464, d = 3.693}, es = {s = 2, t = 259.069, d = 4.101}},
	N_MrsTheresa_T = {en = {s = 2, t = 216.809, d = 2.8}, es = {s = 2, t = 267.399, d = 3.12}},
	N_MrsTheresa_H = {en = {s = 2, t = 212.507, d = 3.952}, es = {s = 2, t = 263.52, d = 3.529}},
	N_MrBob_1 = {en = {s = 2, t = 49.671, d = 3.495}, es = {s = 2, t = 82.909, d = 3.673}},
	N_MrBob_2 = {en = {s = 2, t = 53.516, d = 3.311}, es = {s = 2, t = 86.932, d = 3.603}},
	N_MrBob_3 = {en = {s = 2, t = 57.178, d = 4.091}, es = {s = 2, t = 90.886, d = 4.277}},
	N_MrBob_T = {en = {s = 2, t = 65.019, d = 2.8}, es = {s = 2, t = 99.021, d = 3.61}},
	N_MrBob_H = {en = {s = 2, t = 61.619, d = 3.051}, es = {s = 2, t = 95.513, d = 3.158}},
	N_Penny_1 = {en = {s = 2, t = 260.926, d = 3.691}, es = {s = 3, t = 24.777, d = 3.364}},
	N_Penny_2 = {en = {s = 2, t = 264.967, d = 4.695}, es = {s = 3, t = 28.491, d = 4.825}},
	N_Penny_3 = {en = {s = 2, t = 270.012, d = 4.347}, es = {s = 3, t = 33.666, d = 4.547}},
	N_Penny_T = {en = {s = 2, t = 278.842, d = 3.445}, es = {s = 3, t = 42.61, d = 3.34}},
	N_Penny_H = {en = {s = 2, t = 274.709, d = 3.783}, es = {s = 3, t = 38.563, d = 3.697}},
	N_ProfRay_1 = {en = {s = 2, t = 282.637, d = 5.326}, es = {s = 3, t = 46.3, d = 5.305}},
	N_ProfRay_2 = {en = {s = 3, t = 0.0, d = 4.233}, es = {s = 3, t = 51.956, d = 3.85}},
	N_ProfRay_3 = {en = {s = 3, t = 4.583, d = 5.419}, es = {s = 3, t = 56.156, d = 5.72}},
	N_ProfRay_T = {en = {s = 3, t = 14.484, d = 3.401}, es = {s = 3, t = 66.094, d = 3.515}},
	N_ProfRay_H = {en = {s = 3, t = 10.352, d = 3.782}, es = {s = 3, t = 62.226, d = 3.518}},
	N_GrandpaGus_1 = {en = {s = 1, t = 233.995, d = 3.759}, es = {s = 1, t = 257.707, d = 4.339}},
	N_GrandpaGus_2 = {en = {s = 1, t = 238.104, d = 4.118}, es = {s = 1, t = 262.396, d = 4.086}},
	N_GrandpaGus_3 = {en = {s = 1, t = 242.572, d = 4.146}, es = {s = 1, t = 266.831, d = 5.44}},
	N_GrandpaGus_T = {en = {s = 1, t = 250.768, d = 3.437}, es = {s = 1, t = 276.614, d = 4.026}},
	N_GrandpaGus_H = {en = {s = 1, t = 247.068, d = 3.35}, es = {s = 1, t = 272.621, d = 3.643}},
	N_MsDiana_1 = {en = {s = 2, t = 219.959, d = 3.628}, es = {s = 2, t = 270.869, d = 3.256}},
	N_MsDiana_2 = {en = {s = 2, t = 223.937, d = 3.537}, es = {s = 2, t = 274.476, d = 3.902}},
	N_MsDiana_3 = {en = {s = 2, t = 227.824, d = 3.986}, es = {s = 2, t = 278.728, d = 3.865}},
	N_MsDiana_T = {en = {s = 2, t = 236.227, d = 2.863}, es = {s = 3, t = 0.0, d = 3.175}},
	N_MsDiana_H = {en = {s = 2, t = 232.159, d = 3.717}, es = {s = 2, t = 282.944, d = 3.816}},
	N_MrHank_1 = {en = {s = 2, t = 68.169, d = 4.091}, es = {s = 2, t = 102.981, d = 4.395}},
	N_MrHank_2 = {en = {s = 2, t = 72.611, d = 3.628}, es = {s = 2, t = 107.726, d = 3.953}},
	N_MrHank_3 = {en = {s = 2, t = 76.589, d = 3.323}, es = {s = 2, t = 112.029, d = 3.812}},
	N_MrHank_T = {en = {s = 2, t = 84.556, d = 3.786}, es = {s = 2, t = 120.974, d = 4.381}},
	N_MrHank_H = {en = {s = 2, t = 80.262, d = 3.944}, es = {s = 2, t = 116.191, d = 4.433}},
	N_Lily_1 = {en = {s = 1, t = 276.241, d = 5.368}, es = {s = 2, t = 19.365, d = 5.324}},
	N_Lily_2 = {en = {s = 1, t = 281.958, d = 4.881}, es = {s = 2, t = 25.039, d = 5.256}},
	N_Lily_3 = {en = {s = 2, t = 0.0, d = 5.151}, es = {s = 2, t = 30.645, d = 4.716}},
	N_Lily_T = {en = {s = 2, t = 9.503, d = 3.489}, es = {s = 2, t = 39.366, d = 3.634}},
	N_Lily_H = {en = {s = 2, t = 5.501, d = 3.652}, es = {s = 2, t = 35.711, d = 3.305}},
	N_Sam_1 = {en = {s = 3, t = 18.235, d = 3.359}, es = {s = 3, t = 69.959, d = 3.423}},
	N_Sam_2 = {en = {s = 3, t = 21.943, d = 4.127}, es = {s = 3, t = 73.732, d = 4.365}},
	N_Sam_3 = {en = {s = 3, t = 26.42, d = 4.368}, es = {s = 3, t = 78.447, d = 4.489}},
	N_Sam_T = {en = {s = 3, t = 34.989, d = 2.27}, es = {s = 3, t = 87.033, d = 2.721}},
	N_Sam_H = {en = {s = 3, t = 31.138, d = 3.501}, es = {s = 3, t = 83.286, d = 3.397}},
	N_MrsChen_1 = {en = {s = 2, t = 144.197, d = 3.135}, es = {s = 2, t = 188.814, d = 3.845}},
	N_MrsChen_2 = {en = {s = 2, t = 147.682, d = 2.523}, es = {s = 2, t = 193.01, d = 3.294}},
	N_MrsChen_3 = {en = {s = 2, t = 150.555, d = 3.932}, es = {s = 2, t = 196.654, d = 3.69}},
	N_MrsChen_T = {en = {s = 2, t = 158.564, d = 3.516}, es = {s = 2, t = 204.754, d = 3.788}},
	N_MrsChen_H = {en = {s = 2, t = 154.836, d = 3.378}, es = {s = 2, t = 200.693, d = 3.711}},
	N_DrPatel_1 = {en = {s = 1, t = 211.632, d = 4.087}, es = {s = 1, t = 234.731, d = 4.437}},
	N_DrPatel_2 = {en = {s = 1, t = 216.069, d = 3.908}, es = {s = 1, t = 239.518, d = 4.337}},
	N_DrPatel_3 = {en = {s = 1, t = 220.326, d = 5.95}, es = {s = 1, t = 244.205, d = 5.732}},
	N_DrPatel_T = {en = {s = 1, t = 230.476, d = 3.169}, es = {s = 1, t = 254.346, d = 3.011}},
	N_DrPatel_H = {en = {s = 1, t = 226.627, d = 3.499}, es = {s = 1, t = 250.287, d = 3.709}},
	N_MrOmar_1 = {en = {s = 2, t = 105.638, d = 3.171}, es = {s = 2, t = 147.748, d = 3.918}},
	N_MrOmar_2 = {en = {s = 2, t = 109.159, d = 4.529}, es = {s = 2, t = 152.016, d = 4.428}},
	N_MrOmar_3 = {en = {s = 2, t = 114.038, d = 4.21}, es = {s = 2, t = 156.793, d = 4.277}},
	N_MrOmar_T = {en = {s = 2, t = 122.392, d = 3.088}, es = {s = 2, t = 165.002, d = 3.172}},
	N_MrOmar_H = {en = {s = 2, t = 118.598, d = 3.445}, es = {s = 2, t = 161.421, d = 3.231}},
	N_GrannyMae_1 = {en = {s = 1, t = 254.554, d = 4.374}, es = {s = 1, t = 280.99, d = 5.145}},
	N_GrannyMae_2 = {en = {s = 1, t = 259.278, d = 4.349}, es = {s = 2, t = 0.0, d = 5.306}},
	N_GrannyMae_3 = {en = {s = 1, t = 263.978, d = 3.356}, es = {s = 2, t = 5.656, d = 4.467}},
	N_GrannyMae_T = {en = {s = 1, t = 272.222, d = 3.669}, es = {s = 2, t = 15.372, d = 3.643}},
	N_GrannyMae_H = {en = {s = 1, t = 267.683, d = 4.188}, es = {s = 2, t = 10.473, d = 4.549}},
	A_Note1 = {en = {s = 1, t = 77.075, d = 46.417}, es = {s = 1, t = 83.913, d = 51.085}},
	A_Note2 = {en = {s = 1, t = 123.842, d = 16.135}, es = {s = 1, t = 135.349, d = 16.824}},
	A_Note3 = {en = {s = 1, t = 140.327, d = 16.372}, es = {s = 1, t = 152.523, d = 17.064}},
	A_Note4 = {en = {s = 1, t = 157.049, d = 11.083}, es = {s = 1, t = 169.937, d = 12.388}},
	A_Note5 = {en = {s = 1, t = 168.482, d = 10.777}, es = {s = 1, t = 182.675, d = 11.02}},
	A_Keys_Line = {en = {s = 1, t = 48.2, d = 5.668}, es = {s = 1, t = 51.608, d = 6.065}},
	A_Keys_Impatient = {en = {s = 1, t = 44.334, d = 3.516}, es = {s = 1, t = 46.589, d = 4.669}},
	A_Keys_Clue = {en = {s = 1, t = 28.298, d = 3.102}, es = {s = 1, t = 29.112, d = 3.835}},
	A_Lost_Line = {en = {s = 1, t = 70.355, d = 6.37}, es = {s = 1, t = 75.836, d = 7.727}},
	A_Lost_Impatient = {en = {s = 1, t = 67.086, d = 2.919}, es = {s = 1, t = 71.725, d = 3.761}},
	A_Lost_Clue = {en = {s = 1, t = 54.218, d = 3.322}, es = {s = 1, t = 58.023, d = 3.684}},
	A_Count_Line = {en = {s = 1, t = 17.808, d = 4.845}, es = {s = 1, t = 18.998, d = 4.97}},
	A_Count_Impatient = {en = {s = 1, t = 15.087, d = 2.371}, es = {s = 1, t = 15.795, d = 2.853}},
	A_Count_Clue = {en = {s = 1, t = 0.0, d = 2.92}, es = {s = 1, t = 0.0, d = 2.824}},
	A_Fake_Thanks = {en = {s = 1, t = 23.004, d = 1.151}, es = {s = 1, t = 24.317, d = 1.209}},
	A_Fake_Wait = {en = {s = 1, t = 24.504, d = 3.443}, es = {s = 1, t = 25.876, d = 2.885}},
	A_Keys_End = {en = {s = 1, t = 31.75, d = 12.234}, es = {s = 1, t = 33.296, d = 12.943}},
	A_Lost_End = {en = {s = 1, t = 57.889, d = 8.847}, es = {s = 1, t = 62.057, d = 9.318}},
	A_Count_End = {en = {s = 1, t = 3.27, d = 11.467}, es = {s = 1, t = 3.174, d = 12.271}},
	S_1 = {en = {s = 3, t = 37.61, d = 1.151}, es = {s = 3, t = 90.104, d = 0.808}},
	S_2 = {en = {s = 3, t = 39.111, d = 1.136}, es = {s = 3, t = 91.262, d = 1.079}},
	S_3 = {en = {s = 3, t = 40.597, d = 0.834}, es = {s = 3, t = 92.691, d = 0.878}},
}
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

-- Voces de la ronda 13 (tools/voice/nuevas.py): la carta por reglas, los cuatro vecinos nuevos, los Copycats, el telefono y las
-- cinematicas. Lo escribe tools/sound/ids.py. Se piden por id.
-- BEGIN NUEVAS
-- END NUEVAS

return VoiceLines
