extends SceneTree

# ====================================================
# Bildvergleich der nativen Laufzeit mit abgelegten Bildern (REF_DIR), mit Fenster:
#   godot --path <Projekt> --resolution 640x400 [--rendering-method gl_compatibility] \
#         -s res://game/tests/native_compare.gd -- [--shots=<Ordner>] [--bench] [--only=<Nr.>] [--ab=<Nr.>] [--bis=<Nr.>]
#         [--ablegen | --ablegen=neu]
# Vergleichsbilder (K4, 2026-12-23): je Renderer REF_DIR/<vulkan|opengl>.json (Kamera, Zeiten, Prüfsumme des Textes, Herkunft) und
# je GFX ein Bogen mit den Bildern zu FRACTIONS der Laufzeit. Herkunft "knoten": das Bild der alten Knoten-GFX, die Vorlage für das
# Aussehen (Grenzen MAX_MEAN / MAX_SHARE); "nativ": die Knoten zeigten dort etwas anderes als das Original (why), abgelegt ist das
# native Bild vom Stand des Ablegens (Grenzen OWN_*). Die Knoten-Bilder schrieb nodes/node_images.gd (fällt mit K5 weg, die
# Bilder bleiben). --ablegen: heutige native Bilder für GFX ohne Vergleichsbild; --ablegen=neu: auch über vorhandene (nur mit --only / --ab / --bis,
# nach einer gewollten Änderung). Andere Grafikkarten runden anders: die Bilder stammen von der im JSON genannten.
# Eine GFX, deren Text sich geändert hat (Spieldaten, GFX_Edit), wird nicht mit dem alten Bild verglichen (Hinweis).
# GFX_LIST (Decals 100 / 101 / 102, alle Controller-Arten 100 - 111 der Decals, Bildfolgen, Kacheln, Spiegeln, Bahnen, 2D): der Text
# über den Übersetzer (FwGfxRuntime.compile_gfx) als FwGfxPlayer (Runtime/fw_gfx.gd spawn). Rauschen (CtrlType 107 / 109) ist Zufall:
# diese GFX mit Amplitude 0. Vergleich in den Effekt-Pixeln (FwGfxRuntime.image_diff): Mittel der Abweichung und Anteil der Pixel
# mit großer Abweichung müssen unter den Grenzen bleiben. --shots: alle Bilder je Zeitpunkt als PNG.
# C1a: dieselbe GFX zusätzlich über den Effekt-Manager (FwGfxManager, fw_gfx.gd prepare) - muss dem Abspieler gleichen
# (MANAGER_MAX_MEAN), beide schreiben ihre Flächen mit draw.rs. G3: Partikel rechnet der Manager im Shader (gpu.rs,
# fw_gfx.gd PARTICLE_SHADER), der Abspieler auf dem Prozessor (peval.rs) - Grenze GPU_MAX_MEAN; ebenso Gitter (G5, grid.rs).
# --bench: BENCH_COUNT Kopien einer GFX - Anlegen (Kompilat laden) und Bildzeit ohne V-Sync (Wanduhr, Zeichnen CPU / GPU), nativ
# (FwGfxPlayer je Kopie) und über den Effekt-Manager (Instanzen ohne Knoten).
# Warp (G8a, an Bändern S3j, wie das Original 2026-12-22): WARP_GFX vor einem Schachbrett, verglichen wird je Bild
# |Bild - Hintergrund allein|.
# Container 200 und DummyEle (CONTAINER_LIST): der Manager mit allen Unter-GFX im Paket; dazu Grafikkarte = Prozessor (zweiter Manager
# ohne gpu_particles). Beim Ablegen umfasst die Kamera die Kind-Instanzen mit der gelernten Reichweite ihrer Vorlagen.
# --ab / --bis: nur dieser Teil der Liste, um mehrere Läufe nebeneinander zu starten.
# Ende: "NATIV-BILDVERGLEICH OK" (Exit 0) oder "NATIV-BILDVERGLEICH FEHLER".
# ====================================================

const FwGfx = preload("res://addons/PWE-Manager/Runtime/fw_gfx.gd")
const Parser = preload("res://addons/PWE-Manager/GFX/gfx_parser.gd")
const Sources = preload("res://addons/PWE-Manager/GFX/gfx_sources.gd")
const GfxPacks = preload("res://addons/PWE-Manager/Export/client_gfx.gd")
const REF_DIR = "res://game/tests/reference" # mit .gdignore (keine Texturen des Projekts)
const REF_COLS = 3 # Bilder je Zeile eines Bogens
const Renderer = preload("../client/renderer.gd")

const GFX_LIST = [
	"场景/神魔场景特效/雷云闪电子效果.gfx", # 100 + 101, RotFromView, UVExchg, Bildfolge, 105 / 108 / 111
	"人物/通用/断罪矮人双人舞_爱心蝴蝶子效果.gfx", # 102 (Kreuz), Kacheln, U / V spiegeln
	"界面/罗马表盘.gfx", # Bahnen 102
	"人物/武器效果/怪物_火枪怪物_05圆转.gfx", # SrcBlend ONE, Bildfolge, Drehung 101
	"人物/时装/手持_玩具熊光片.gfx", # Flackern 107, Scale-Rauschen 109
	"界面/+3以上时的装备图标.gfx", # 2DRender (ohne Tiefentest)
	"人物/击中/血魔_血海出地面子效果3.gfx", # Fertigkeit: 6 Decals, 106 / 108
	"人物/技能/战士/冲击_曝光.gfx", # Fertigkeit: 6 Decals, UVExchg + Spiegeln
	"人物/技能/法师/雷鸣术_身上.gfx", # Fertigkeit: Kacheln, 105 / 108
	"人物/技能/狼人/牧师光芒闪光.gfx", # Fertigkeit: 3 x 101
	"人物/技能/狼人/优雅光.gfx", # Fertigkeit: 109
	"人物/技能/血袭者/旋影斩_跳起闪光.gfx", # Fertigkeit: 105 / 106
	"人物/技能/刺客/刺客_幽雅_刀光粒子子效果.gfx", # Fertigkeit: Bahn 102
	"程序联入/目标被选中4.gfx", # Zielring (C1c): 5 Decals mit MatchSurface (auf dem Boden), 4 drehen sich (101)
	# Partikel (C2a): Punkt 120, Quader 121, Ellipsoid 123, Zylinder 124
	"人物/技能/牧师/圣疗术_手上光芒.gfx", # 120
	"人物/技能/血袭者/血激竖条_正常.gfx", # 121
	"人物/技能/狼人/优雅尘土.gfx", # 123
	"策划联入/睡眠.gfx", # 2 x 123 (Statuseffekt)
	"人物/技能/火枪手/灵魂专注.gfx", # 4 x 123
	"人物/技能/血袭者/定风斩聚气烟子.gfx", # 2 x 124
	"人物/技能/巨人/巨人_愤怒之力_吟唱.gfx", # 6 x 124
	# Warp (G8a, Hitzeflimmern): vor einem Schachbrett, verglichen wird, was sich gegenüber dem bloßen Hintergrund ändert
	"场景/神魔场景特效/苏科莱斯海港路灯.gfx", # Decal 101 mit Warp + Partikel 123
	"场景/火/篝火.gfx", # Lagerfeuer: Partikel 121 mit Warp
	# Ringe 140 (G8a)
	"场景/光束/塔光.gfx", # Turmlicht der Städte
	"场景/烟雾/烟.gfx", # Rauch: Ring + Partikel mit Warp
	# Bänder 110
	"人物/武器效果/怪物_人类女战士巨剑怪物_03_光.gfx", # Pfad 110 (wie das Original: RIBBON_WHY), Farbe 105, Kacheln, Bind 1
	"人物/技能/诗人/诗人_水纹回旋曲_五线谱轨迹子效果.gfx", # Bahnen 102 / 103, Drehung 101, Farbstufen 108, Tausch
	"人物/技能/诗人/神族水之乐章地面风子效果.gfx", # Bildfolge, Kacheln, Tausch, Drehung 101, 108
	"人物/技能/诗人/诗人_光痕幻想曲地面子效果2.gfx", # Bahn 102, Tausch (111-Bänder mit Bewegung haben Breite 0)
	"人物/飞行/诗人_风之狂想曲轨迹子效果.gfx", # Breite 106, Drehung 101
	"人物/技能/火枪手/火枪-虚弱打击蓄力地面zi.gfx", # Bewegung 100 / 104, Bahn 102, Bind 1
	"人物/通用/射击子效果.gfx", # sehr schnelle Bahn 102 (125 rad/s)
	# Gitter 210
	"人物/武器效果/普通_人类女战士巨剑06_03b.gfx", # Punktfarben, Bildfolge
	"怪物/怪物身上效果/黑灵翅膀流光.gfx", # Warp-Gitter (Flügel-Schimmer)
	"怪物/技能/白色流动.gfx", # Kacheln, Tausch, 108
	"人物/时装/烟雾.gfx", # Bahn 102, Bildfolge
	"人物/击中/神版断罪者_贪婪折磨_击中花子效果.gfx", # AffByScl, Warp, Bahn 102
	"场景/法师塔特效文件/法师塔二层地面法阵效果.gfx", # RotFromView, dazu Decals und Ring
	"人物/技能/狼人/暗伤地面_神版.gfx", # 10 Gitter mit Grid-Animation
	# Kurven-Partikel 125 (Performance-Fahrplan 4, S3b)
	"人物/技能/刺客/刺客奇袭_第3次攻击击打出的效果.gfx", # 7 x 125, gleichmäßige Schritte (IsAvgGenSeq)
	"人物/技能/战士/战士_拦截_刀锋.gfx", # Schlauch mit Radius
	"怪物/技能/毁灭战神_技能攻击4_刀光02.gfx", # Radius, zufällige Stufen (IsAvgGen ohne Seq)
	"怪物/技能/npc露西技能攻击1_刀光.gfx", # Radius auf der Oberfläche (IsSurface)
	"人物/技能/刺客/刺客_终结技_二段刀光火.gfx", # ungebunden (IsBind 0)
	# Blitze 150 / 152 (S3c), ohne Ausschlag (Rauschen ist Zufall)
	"人物/技能/战士/斩击_攻击子效果01_魔版.gfx", # 152 gebogen, Band nach oben (renderside 1), Normal
	"人物/技能/战士/战士_拦截_地面.gfx", # 4 x 152 nachwachsend, Schweif blendet aus, Normal, Tausch
	"人物/技能/法师/落雷术呤唱手上雷电子效果.gfx", # 150 gebogen, Bildfolge, V spiegeln, Tausch
	"怪物/怪物身上效果/宠物_漂浮鬼身体连接闪电.gfx", # 150 gerade, Pos1Enable, 5 Blitze im Zickzack, Bildfolge (LTN_END_POS)
	"怪物/技能/npc兽人卫兵2刀光.gfx", # 4 x 152 nachwachsend, Band nach unten (renderside 2), Kacheln, Bildfolge
	"人物/技能/战士/雷霆一击_电弧.gfx", # 3 x 150 gerade in der Keypoint-Lage, Kacheln
	"人物/技能/战士/战士_乱舞武器gfx.gfx", # 8 x 150 gerade in der Keypoint-Lage, Bildfolge / Kacheln
	"人物/武器效果/重甲战士_拦截刀光.gfx", # 152 nachwachsend, Kacheln, U spiegeln, Bildfolge, Schweif
	"人物/技能/血袭者/聚影斩_闪电.gfx", # 4 x 152 nachwachsend mit ResetLoopEnd
	# Warp an Bändern (S3j) vor dem Schachbrett (WARP_GFX); Blitze mit "Warp: 1" zeichnen wie das Original normal
	"人物/技能/法师/冥想_手效果.gfx", # Warp-Band 110 neben einem Band, Warp-Partikel
	"人物/技能/狼人/暗伤轨迹.gfx", # Warp-Band über einem Band (NODES_INFO)
	"怪物/技能/技能攻击3_抓痕.gfx", # Blitz 152 gebogen mit Warp 1 (normal)
	"人物/飞行/狼人_败坏之攫_锁链.gfx", # 2 Blitze 150 mit Warp 1 (normal)
	"怪物/怪物身上效果/思想家亚希_身上效果.gfx", # Blitz 150 mit Warp 1 zwischen 6 Blitzen (normal)
	# Warp wie das Original (gfx_parser.gd warp_fragment) vor dem Schachbrett (WARP_GFX)
	"策划联入/加速.gfx", # Treibwind / alle Tempo-Buffs: 2D-Partikel mit Bildschirm-Warp
	"人物/击中/法师_冥想击中.gfx", # Magische Meditation (Treffer): 2D-Partikel mit Bildschirm-Warp
	"人物/技能/法师/飞火流星回魂身上效果.gfx", # Decal 101 mit Bildschirm-Warp
	"场景/神魔场景特效/狼族顶光.gfx", # Decal 100 mit 3D-Warp (Alpha * 0,5)
	"场景/水/下落的水2.gfx", # fallendes Wasser am Wolfsbrunnen: Warp-Textur mit kurzer Mipmap-Kette, 3D-Partikel 124
	"人物/击中/血魔_暗影之痕_一段击中2.gfx", # 3D-Partikel mit Warp (Alpha)
]
# (Beispiele ohne Container 200: der Abspieler zeigt keine - 冥想_圣经 / 刺客_闷棍击中子效果1 wichen deshalb zu den Knoten ab)
# Prozessor-Weg (Abspieler) nicht vergleichbar: 3D-Streifen entlang der Flugrichtung (Facing) mit Tempo 0 - die Richtung kommt aus
# einem winzigen Ortsunterschied in 20 ms und kippt mit Rundungsunterschieden zwischen Prozessor und Grafikkarte. Hier vergleicht
# der Test die Knoten direkt mit dem Effekt-Manager (beide rechnen die Partikel auf der Grafikkarte gleich).
const CPU_UNSTABLE = ["怪物/技能/毁灭战神_技能攻击4_刀光02.gfx"]
# Gerade Blitze mit Pos1Enable / Pos2Enable: Anfang und Ende setzt das Spiel (in der Datei beide 0 - nichts zu sehen); für
# den Vergleich ein Ende 2 m darüber in den Text
const LTN_END_POS = ["怪物/怪物身上效果/宠物_漂浮鬼身体连接闪电.gfx", "怪物/怪物身上效果/黑龙王BOOS闪电连接.gfx"]
# Ringe mit negativer Höhe (147 in 2.759, die Scheinwerfer der Tänze): die Knoten begrenzen den Kegel falsch und zeichnen eine Kugel
# statt der Lichtkegel des Originals (A3DGFXRing.cpp) - Knoten nur zur Auskunft
const RING_INFO = ["人物/通用/精灵双人舞光束组_血魔.gfx"]
# Container-Vergleich Grafikkarte <-> Prozessor (zweiter Manager ohne gpu_particles) nur zur Auskunft: Partikel auf einem Pfad - die
# Grafikkarte gleicht dort den Knoten, der Prozessor-Weg nicht. Ebenso alles mit Modellen (eigene Uhr der Halter).
const REF_INFO = ["人物/技能/牧师/圣光祝福书效果.gfx"]
# Waffen-Spuren ohne eigene Bewegung (z.B. 狼人刺客_轨迹) zeigen erst mit bewegter Waffe etwas (Lage-Geschichte) - hier nicht
const WARP_GFX = ["场景/神魔场景特效/苏科莱斯海港路灯.gfx", "场景/火/篝火.gfx", "场景/烟雾/烟.gfx",
	"怪物/怪物身上效果/黑灵翅膀流光.gfx", "人物/击中/神版断罪者_贪婪折磨_击中花子效果.gfx",
	"人物/技能/法师/冥想_手效果.gfx", "人物/技能/狼人/暗伤轨迹.gfx", "怪物/技能/技能攻击3_抓痕.gfx", "人物/飞行/狼人_败坏之攫_锁链.gfx",
	"怪物/怪物身上效果/思想家亚希_身上效果.gfx", "策划联入/加速.gfx", "人物/击中/法师_冥想击中.gfx", "人物/技能/法师/飞火流星回魂身上效果.gfx",
	"场景/神魔场景特效/狼族顶光.gfx", "场景/水/下落的水2.gfx", "人物/击中/血魔_暗影之痕_一段击中2.gfx",
	"人物/飞行/飞火球.gfx", "人物/技能/战士/闪电剑刀效果.gfx"]
# (Überlappen sich zwei Warp-Flächen mit demselben Material, zeichnet der Manager sie gebündelt in anderer Reihenfolge als Abspieler
# und Knoten (Tiefe) - oben liegt dann ein anderes verschobenes Bild, z.B. 普通_巨人男守护巨锤00_00_标志 / 极限狙击瞄准; daher
# hier Warp-GFX ohne solche Überlappung.)
# Container 200: Unter-GFX als Kind-Instanzen - nur über den Manager (der Abspieler zeigt keine Container), Nummern nach GFX_LIST
const CONTAINER_LIST = [
	"人物/通用/精灵双人舞光束组_血魔.gfx", # Tanz-Lichtstrahlen: Container mit Keypoint-Bewegung, Ringe, Partikel
	"人物/技能/牧师/神族_冷若冰霜大冰块整体运动3.gfx", # Eisblock: 125 Unter-GFX über 4 Ebenen
	"场景/神魔场景特效/新主城水喷水组.gfx", # Springbrunnen: 20 Container, PlaySpeed 1,5 / 1,6
	"怪物/通用/火龙间隙喷火组.gfx", # Feuerstoß mit LoopFlag
	# DummyEle: Kopien der Unter-GFX an den Partikeln
	"怪物/技能/绿毒总.gfx", # Giftwolke (Facing); nicht die Schmetterlinge npc牧琳风舞蝴蝶: deren Unter-GFX hat ungebundene
	# Partikel - nativ bleiben sie hinter jeder Kopie in der Welt zurück (Lage-Geschichte wie im Original), die Knoten-Kopien
	# führen keine (gfx_dummy_particles.gd), und mit springender Zeit wäre die Geschichte ohnehin lückenhaft
	"怪物/怪物身上效果/npc精灵新手村祭祀师.gfx", # NPC in Port Kalaires
	"怪物/通用/睡觉z.gfx", # Schlaf-Zs
]
# BindEle (S3b): nativ wie das Original (Ort und Richtung vom Ziel), die Knoten kennen es nicht - verglichen wird nur der
# Abspieler (Prozessor) mit dem Effekt-Manager (Partikel auf der Grafikkarte, ungebundene aus der Tabelle bind.rs emit_table);
# gegen die Knoten nur zur Auskunft. Nummern nach GFX_LIST und CONTAINER_LIST.
const BIND_LIST = [
	"人物/技能/法师/落雷术吟唱手上火球效果.gfx", # Bänder an Bändern, ungebundene Partikel und Licht an einem Band
	"人物/技能/法师/法师_神罚手上.gfx", # Bänder an einem Zylinder-Emitter (124)
	"人物/技能/战士/闪电剑剑身效果.gfx", # Decals an einem Decal
	"人物/技能/狼人/狼人神迹_子效果_神.gfx", # ungebundene Punkt-Partikel (120) an einem Band
	"人物/飞行/极限狙击飞弹.gfx", # Decal und gebundene / ungebundene Partikel an einem Ellipsoid-Emitter
	"策划联入/眩晕.gfx", # Betäubung: Bänder an Decals und an einem Emitter, ungebundene Partikel an einem Decal
	"人物/击中/德古拉之触_击中_魔版.gfx", # ungebundene Zylinder-Partikel an Zylinder-Emittern
]
# Modelle 160 (S3d): Modell-Treiber der Knoten unter einem Halter je Instanz, Lage / Farbe / Aktion vom Manager - nur über den
# Manager (der Abspieler zeigt keine Modelle) gegen die Knoten-GFX wie die Container. Nummern nach BIND_LIST.
const MODEL_LIST = [
	"怪物/技能/女战神跳跃起武器.gfx", # Waffe: Aktion in Schleife, AlphaCmp
	"人物/飞行/投掷飞行效果.gfx", # Wurf: additive Modelle und andere Elemente
	"人物/技能/火枪手/手榴弹.gfx", # Granate: Modell mit WriteZ und andere Elemente
	"人物/通用/铲子.gfx", # Schaufel (Welt-Test)
	"人物/时装/人类女七夕时装翅膀.gfx", # Flügel: Aktion, AlphaCmp, WriteZ, additiv
	"人物/击中/血魔_焰魔杀攻击模型.gfx", # 4 Modelle mit einmaliger Aktion
	"怪物/技能/章鱼怪技普通攻击2.gfx", # Aktion einmal, AlphaCmp, WriteZ
]
# Pixel-Shader der .sdr (S3f): Auflösen (Modus 1), mit Rand-Alpha (2) / Randfarbe (3), Fließen (5) an Decals, Partikeln und
# Ringen - über den Manager wie die Container (Elementzeit je Ecke bzw. im Partikel-Shader). Nummern nach MODEL_LIST.
const DISSOLVE_LIST = [
	"人物/技能/狼人/破碎2_魔版.gfx", # Decal 100, Auflösen
	"人物/技能/狼人/刺客_封.gfx", # Decals 100, Auflösen mit Rand-Alpha
	"人物/击中/神版_缠影斩_击中效果.gfx", # Decals 100, Fließen (Modus 5) und Auflösen
	"怪物/通用/死亡灰飞.gfx", # Partikel 123, Auflösen
	"怪物/技能/火焰战神_技能攻击_溶解子效果.gfx", # Partikel 123, Randfarbe
	"怪物/技能/boss_烈焰风暴（旋风版）子效果.gfx", # Partikel 124, Auflösen
	"人物/技能/刺客/暗影漩涡_旋转氛围.gfx", # Ringe 140, Auflösen
]
# S3f Teil 2: Modelle 160 mit .sdr (Modell-Treiber der Knoten unter dem Halter, Elementzeit vom Manager) - wie MODEL_LIST mit
# Licht; Nummern nach DISSOLVE_LIST
const MODEL_SHADER_LIST = [
	"怪物/技能/闪电之魂吉尔斯死亡.gfx", # Modell, Auflösen
	"人物/技能/断罪者/断罪_恶魔低语_模型.gfx", # Modell, Fließen
	"人物/技能/血袭者/镰鼬突袭_镰刀旋转_子效果.gfx", # Modell, 高光 (Modus 7, feste Stufen)
	"人物/通用翅膀/通用翅膀03_4级_男_通用_翅膀变大效果.gfx", # Modelle, 高光 und fur (Modus 8)
]
# Pfad 110 an Keypoints (S3g, wie das Original A3DGFXCtrlCurveMove: absolut auf die Bezier-Kurve): gebundene Decals an einem Ziel
# mit Pfad über den Manager wie die Container; Modelle mit Pfad mit Licht. Nummern nach MODEL_SHADER_LIST. (Container auf Pfaden
# vergleicht native_test.gd über die Lage der Unter-GFX - ihre ungebundenen Partikel / Bänder hinterlassen Spuren, die ein
# Bild nach einem Zeitsprung nicht zeigt; Gitter 210 rechnen den Pfad in den Knoten als geraden Versatz und weichen ab.)
const PATH_LIST = [
	"人物/技能/牧师/圣光祝福书效果.gfx", # Decals 101, gebunden an ein Ziel mit Pfad
]
const PATH_MODEL_LIST = [
	"怪物/怪物身上效果/僵尸_苍蝇子效果.gfx", # Modelle (Fliegen) auf Pfaden
]
# S3g Teil 2 / 3 (und Bänder): Decals, Partikel-Emitter und Bänder auf Pfaden wie das Original (kpeval.rs; die Knoten verschieben dort nur gerade
# zwischen den Punkten): Abspieler (Prozessor) gegen Manager (Emitter auf der GPU, path_pose in PARTICLE_SHADER) wie bei
# BindEle, die Knoten nur zur Auskunft; die Lage der Decals prüft native_test.gd gegen die Keypoint-Rechnung der Knoten.
# "#bahn": dieselbe GFX mit einer Kreisbahn 102 hinter dem Pfad (Drehzentrum mit dem Sprung auf den Pfad verschoben).
const PATH_EL_LIST = [
	"人物/技能/战士/割裂_剑光1.gfx", # 3 x Partikel 123 auf Pfaden mit CalcDir
	"人物/技能/战士/割裂_剑光1.gfx#bahn",
	"界面/主界面_幸运天像球.gfx", # 24 x Partikel 123 auf Pfaden, Kurven-Partikel 125
	"程序联入/指向标子效果.gfx", # Decals 102 mit Bahn 102 vor dem Pfad, Partikel
	"怪物/击中/噩梦击中子.gfx", # Decals 100 und Bänder auf Pfaden, Partikel
]
# S3h - S3k: die letzten Element-Arten. ART_LIST gegen die Knoten wie GFX_LIST, ART_MODEL_LIST wie MODEL_LIST; ART_INFO_LIST
# Abspieler gegen Manager wie BIND_LIST (die Knoten zeigen dort weniger bzw. anderen Zufall), ART_COPY_LIST nur der Manager
# (Kopien an Partikeln zeigt der Abspieler nicht, die Knoten lassen sie weg): etwas muss zu sehen sein. Nummern nach PATH_EL_LIST.
const ART_LIST = [
	"人物/武器效果/普通_人类女牧师权杖07_00亮.gfx", # Paraboloid 190
	"人物/通用/精灵眨眼.gfx", # Paraboloid 190
	"怪物/技能/boos冰女_治疗波_流动上升效果子.gfx", # Gitter 211 (flach zum Bildschirm)
	"怪物/怪物身上效果/腐化之源身上闪光.gfx", # 3 x Gitter 211, Partikel
	"人物/通用/亮相_巨剑地面闪电子.gfx", # Blitz-Schweif 180
	"人物/技能/法师/绝对领域法阵子效果1back.gfx", # 4 x Blitz-Schweif 180, Bänder
	"怪物/宠物/宠物_飞走.gfx", # Partikel 123, deren Textur in den Spieldaten fehlt (weiß mal Farbe wie im Original)
]
const ART_MODEL_LIST = [
	"人物/技能/断罪者/地狱烈焰_火轨迹子效果.gfx", # Modell mit FacingDir (Bewegungsrichtung)
]
const ART_INFO_LIST = [
	["人物/武器效果/火枪07-03_轨迹旋转子效果.gfx", "Bänder an Partikeln wie das Original, die Knoten zeigen dort nichts"],
	["人物/技能/狼人/狼人_残影子效果.gfx", "Bänder an Kurven-Partikeln, die Knoten zeigen dort nichts"],
	["怪物/通用/海洋之神水旋.gfx", "Partikelsystem als Dummy: diese Partikel zeichnen nichts"],
	["怪物/技能/人造人技能2.gfx", "Blitz-Pfad in einem späteren Keypoint"],
	["程序联入/坐骑效果子二.gfx", "Partikel auf den Flächen eines .mox-Modells (122), die Knoten starten am Emitter"],
	["怪物/技能/独眼巨怪技能1_脚下爆炸效果.gfx", "Physik-Partikel 220 mit eigenem Zufall"],
]
const ART_COPY_LIST = [
	"怪物/怪物身上效果/噩梦精华.gfx", # Albtraum-Essenz: ~50 Kopien einer Unter-GFX mit 5 Gittern (G5)
	"怪物/通用/小飞船加速火.gfx", # Ringe an Partikeln
	"怪物/击中/冰封击中.gfx", # Modelle (Eis) an Partikeln
	"人物/技能/人类男火把动作.gfx", # ECModel 230: Fackel; ihre Flammen (CoGfx, OWN_CLOCK) sind Platzhalter im Modell, die Knoten zeigen sie
	# seit K1 nicht (Aktion und Ereignisse: native_test.gd)
]
const OWN_CLOCK = ["人物/技能/人类男火把动作.gfx"]
# Bänder 110 im Shader des Effekt-Managers (G5) gegen dieselbe Rechnung auf dem Prozessor (zweiter Manager ohne gpu_particles), ohne
# die Knoten: [GFX, bewegt (die GFX fährt dabei und dreht sich: Bind 0 bleibt in der Welt zurück), Bildausschnitt 0 .. 1 der Hülle,
# erlaubte mittlere Abweichung]
const RIBBON_LIST = [
	["人物/技能/诗人/神族水之乐章地面风.gfx", false], # Bänder an Partikeln (auf dem Prozessor 3,1 ms je Bild)
	["人物/技能/诗人/水之乐章地面风.gfx", true],
	["人物/武器效果/火枪07-03_轨迹旋转子效果.gfx", false],
	["人物/技能/狼人/狼人_残影子效果.gfx", true], # an Kurven-Partikeln
	["人物/技能/牧师/天堂之光_轨迹a.gfx", false, 0.06], # 13 Bänder, 19 Container
	["怪物/怪物身上效果/法师技能导师骷髅.gfx", true], # 12 Bänder
	["怪物/怪物身上效果/npc威尼斯卫兵刀光1.gfx", true], # Klingen-Spur (Bind 0)
	["人物/武器效果/怪物_人类女战士巨剑怪物_03_光.gfx", true], # Pfad 110, Farbe 105, Kacheln
	["人物/技能/诗人/诗人_光痕幻想曲地面子效果2.gfx", false], # Bahn 102, Tausch
	["策划联入/眩晕.gfx", false], # Bänder an Decals (BindEle)
	["人物/技能/法师/冥想_手效果.gfx", true, 0.35, 1.5], # Warp-Band (auf dem Prozessor steckt die Stärke in 8-Bit-Farben)
	["怪物/击中/噩梦击中子.gfx", false], # Bänder auf Pfaden
]
# Blitze 150 / 152 im Shader des Effekt-Managers (G5) gegen denselben Blitz auf dem Prozessor, mit Rauschen (beide lesen dieselben
# Punkte): Einträge wie in RIBBON_LIST
const LTN_LIST = [
	["人物/技能/战士/斩击_攻击子效果01_魔版.gfx", false], # 152, Band nach oben, Normal
	["怪物/技能/勒漠尔技能二刀光.gfx", false], # 152, Band nach unten
	["人物/技能/战士/战士_拦截_地面.gfx", true], # 4 x 152 nachwachsend, Schweif blendet aus, Normal, Tausch
	["人物/技能/血袭者/聚影斩_闪电.gfx", true], # 4 x 152 nachwachsend mit ResetLoopEnd
	["人物/武器效果/重甲战士_拦截刀光.gfx", false], # Kacheln, U spiegeln
	["人物/技能/法师/落雷术呤唱手上雷电子效果.gfx", true], # 150 gebogen, V spiegeln, Tausch
	["人物/技能/战士/雷霆一击_电弧.gfx", true], # 150 gerade in der Keypoint-Lage
	["策划联入/神魔策划特效/宝石副本_水晶攻击效果.gfx", false], # 150 gerade, mehrere Blitze im Zickzack
	["怪物/怪物身上效果/宠物_漂浮鬼身体连接闪电.gfx", true], # dasselbe, Endpunkte vom Spiel (LTN_END_POS)
	["怪物/技能/毁灭战神_技能攻击3外圈轨子效果.gfx", false], # Auflösen (溶解.sdr)
	["怪物/技能/巨蛇切娅技能3刀光总.gfx", true], # Auflösen (溶解.sdr)
	["怪物/怪物身上效果/思想家亚希_身上效果.gfx", false], # 6 Blitze, "Warp: 1" zeichnet normal
	["界面/信仰升级按钮箭头.gfx", false], # die teuersten auf dem Prozessor (0,8 - 1,1 ms je Bild)
	["怪物/怪物身上效果/火之幽灵火圈.gfx", false],
	["策划联入/乐章激昂.gfx", true],
	["人物/技能/刺客/buff秘术痛电弧合.gfx", true],
]
# Kopien an Partikeln im Shader des Effekt-Managers (G5, copies.rs) gegen die Kind-Instanzen des Prozessor-Wegs: wie RIBBON_LIST
const COPY_LIST = [
	["怪物/怪物身上效果/噩梦精华.gfx", true], # Albtraum-Essenz: 5 Gitter je Kopie, Facing
	["策划联入/魔法盾.gfx", false], # Magieschild: 325 Kopien, 3 Decals (und Partikel in Kind-Instanzen)
	["场景/自然/沙坑.gfx", false], # 654 Decals auf dem Sand
	["场景/浮空基地/建筑光球.gfx", true], # Ringe 140 und Gitter mit Bildfolge, Warp-Gitter
	["怪物/技能/光明3群体.gfx", false], # Decal 101 mit Bildfolge 6 x 6
	["怪物/怪物身上效果/塞拉西身体.gfx", true], # Decals mit RotFromView
	["人物/技能/血袭者/浸影行径_循环.gfx", false], # Decals ohne Ende (TimeSpan -1), Farbstufen, Ringe mit Bahn
]
# K4: GFX, deren Aussehen vorher der Welt-Test an den Knoten prüfte, und die ganzzahligen Teilungen im Partikel-Shader (i_div / i_mod:
# floor(9.0 / 3.0) kann auf der Grafikkarte 2 sein - falsches Bild am Anfang jeder Zeile einer Bildfolge mit 3 oder 6 Spalten).
# [GFX, "" = wie GFX_LIST, sonst über den Manager wie CONTAINER_LIST, own_why, Zeiten in ms statt FRACTIONS]. Nummern nach COPY_LIST
const DIV_WHY = "die Knoten teilen auf der Grafikkarte ungenau (falsches Bild der Folge bzw. falscher Punkt am Emitter)"
const LATE_LIST = [
	["人物/飞行/飞火球.gfx", "", ""], # Feuerball: Warp zuerst, Kern 101 zuletzt
	["人物/技能/战士/闪电剑刀效果.gfx", "", ""], # Blitzschläger-Klinge: UV-Tausch nach dem Bild der Folge
	["怪物/怪物身上效果/黑龙王BOOS闪电连接.gfx", "", ""], # Drachen-Blitz (LTN_END_POS)
	["人物/技能/刺客/刺客技能缴喉.gfx", "", DIV_WHY], # Kehlenschnitt: Bildfolgen ab StartTime, 8 x 3 Bilder
	["人物/技能/刺客/刺客_闷棍刀光1.gfx", "Modell", ""], # Stich der Qual: Bogen aus Modellen und Kurven-Partikeln
	["人物/技能/狼人/狼人_技能缴喉1.gfx", "Pixel-Shader", ""], # Nachhall von Kehlenschnitt: 10 Gitter mit 溶解*.sdr
	["人物/技能/刺客/刺击修改_闪光子效果缩放.gfx", "Container", ""], # Ermorden: Container, die mit ihrem Alpha verschwinden
	["人物/技能/牧师/牧师_幸运赐福身体效果_神.gfx", "", DIV_WHY, [310.0, 435.0, 610.0, 725.0, 910.0, 1210.0]], # Partikel mit 6 x 6
	# Bildern je 50 ms: Bild 6, 12, 18 und 24 (Anfang einer Zeile)
	["人物/飞行/夺魂射击飞行子效果.gfx", "", DIV_WHY], # Emitter 123 mit Punkten der Reihe nach (IsAvgGen)
]
# Einträge der GFX_LIST, die mit Absicht anders laufen als die Knoten (wie das Original): Abspieler gegen Manager, die Knoten
# nur zur Auskunft - Warp-Band (S3j) nur im gezeigten Stück, die Knoten zeichnen das ganze Netz
# deckend und überdecken dort das andere Band; 41 hat ein Bildblatt mit 3 Spalten (mit 2 Spalten zeigen die Knoten dasselbe)
const NODES_INFO = {
	41: DIV_WHY,
	54: "Warp nur im gezeigten Stück wie das Original, die Knoten decken das ganze Netz"}
# GFX mit Bändern 110 dürfen von den Knoten abweichen: seit G5 (2026-12-22) laufen sie wie das Original (alle Keypoints und Farb-
# Stufen, Deckkraft = Rest der Lebensdauer), der Knoten-Shader kennt nur Keypoint 0 mit zwei Stufen und zeigt endlose Bänder nie.
# Ob sie stimmen, prüft native_test.gd (_check_ribbon_pieces) gegen gfx_keypoint_eval.gd
const RIBBON_WHY = "Bänder wie das Original, die Knoten mit Keypoint 0 und zwei Farb-Stufen"
const RING_WHY = "Ringe mit negativer Höhe wie das Original, die Knoten zeichnen eine Kugel"
const RIBBON_INFO = ["人物/飞行/投掷飞行效果.gfx"] # in Containern / neben Modellen
# Warp-Band 54: überdeckt sich selbst (14 Umdrehungen je s); vermutlich verschiebt jede 8-Bit-Stufe der Stärke (Prozessor-Weg) das
# Schachbrett um Bruchteile seiner Felder
const MANAGER_LIMIT = {54: 20.0}
const ORBIT_102 = "CtrlType: 102\nStartTime: 0.000000\nEndTime: -1.000000\nPos: 0.000000, 0.000000, 0.000000\nAxis: 0.000000, 1.000000, 0.000000\nVel: 4.000000\nAcc: 0.000000\n"
# (Der Lykan-Schatten 暗伤模型4.gfx - 高光, Auflösen, streamlight - hat 7 halbdurchsichtige Kopien desselben Modells an einem Ort:
# ihre Mischreihenfolge ist bei gleicher Tiefe in beiden Wegen beliebig; native_test.gd vergleicht dort die Werte je Modell.)
const FRACTIONS = [0.02, 0.15, 0.3, 0.5, 0.7, 0.9]
const FLOOR = 3 # 0-255: dunkler gilt als Hintergrund
const BIG = 24 # 0-255: "große" Abweichung
# Grenzen je Bild (Effekt-Pixel): Mittel und Anteil großer Abweichungen
const MAX_MEAN = 4.0
const MAX_SHARE = 0.03
# Grenzen gegen ein abgelegtes natives Bild (dieselbe Rechnung wie damals)
const OWN_MAX_MEAN = 1.0
const OWN_MAX_SHARE = 0.01
const NOISE_PX = 0.1 # Eigenrauschen feiner Modell-Texturen: beim Ablegen dieselbe Knoten-GFX, Kamera um so viele Bildpunkte gedreht
const MANAGER_MAX_MEAN = 0.01
const GPU_MAX_MEAN = 1.0 # G3: Partikel im Shader des Managers gegen dieselbe Rechnung auf dem Prozessor (Abspieler; Warp-Partikel ~0,7: der Prozessor-Weg verschiebt mit 8-Bit-Farbe)
const BENCH_GFX = 7 # 冲击_曝光 (6 Decals)
const BENCH_COUNT = 300
const BENCH_FRAMES = 120

var shots = ""
var bench = false
var keep = "" # --ablegen: "neue" (nur fehlende), "alle"
var _index = {} # Vergleichsbilder dieses Renderers (JSON)
var only = -1
var from = 0 # --ab / --bis: nur dieser Bereich (mehrere Läufe nebeneinander)
var to = 1 << 30
var failures = 0
var checks = 0
var cam: Camera3D
var tag = ""


func _initialize() -> void:
	tag = Renderer.current()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.substr(8)
		elif a == "--bench":
			bench = true
		elif a.begins_with("--ablegen"):
			keep = "alle" if a.ends_with("=neu") else "neue"
		elif a.begins_with("--only="):
			only = int(a.substr(7))
		elif a.begins_with("--ab="):
			from = int(a.substr(5))
		elif a.begins_with("--bis="):
			to = int(a.substr(6))
	_run.call_deferred()

func _skip(n: int) -> bool:
	return n != only if only >= 0 else n < from or n > to

func _check(text: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("  OK     " if ok else "  FEHLER ") + text)

func _run() -> void:
	_index = _read_index()
	print("Bildvergleich nativ <-> abgelegte Bilder (%s): %d GFX, von %s, %s" % [tag, _index.get("gfx", {}).size(), _index.get("gpu", "-"), _index.get("date", "-")])
	if keep == "alle" and only < 0 and from == 0 and to == 1 << 30:
		_check("--ablegen=neu nur mit --only oder --ab / --bis (überschreibt Vergleichsbilder)", false)
		await _finish()
		return
	if not FwGfx.available():
		_check("native Laufzeit geladen", false)
		await _finish()
		return
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	cam = Camera3D.new()
	cam.current = true
	cam.near = 0.05
	cam.far = 500.0
	root.add_child(cam)
	var env = WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color.BLACK
	root.add_child(env)
	for i in GFX_LIST.size():
		if _skip(i):
			continue
		if NODES_INFO.has(i):
			await _compare(i, GFX_LIST[i], NODES_INFO[i])
		else:
			await _compare(i, GFX_LIST[i])
	for j in CONTAINER_LIST.size():
		if _skip(GFX_LIST.size() + j):
			continue
		await _compare_container(GFX_LIST.size() + j, CONTAINER_LIST[j], "Container", RING_WHY if CONTAINER_LIST[j] in RING_INFO else "")
	for j in BIND_LIST.size():
		var n = GFX_LIST.size() + CONTAINER_LIST.size() + j
		if _skip(n):
			continue
		await _compare(n, BIND_LIST[j], "BindEle wie das Original, die Knoten ohne BindEle")
	for j in MODEL_LIST.size():
		var n = GFX_LIST.size() + CONTAINER_LIST.size() + BIND_LIST.size() + j
		if _skip(n):
			continue
		await _compare_container(n, MODEL_LIST[j], "Modell", RIBBON_WHY if MODEL_LIST[j] in RIBBON_INFO else "")
	for j in DISSOLVE_LIST.size():
		var n = GFX_LIST.size() + CONTAINER_LIST.size() + BIND_LIST.size() + MODEL_LIST.size() + j
		if _skip(n):
			continue
		await _compare_container(n, DISSOLVE_LIST[j], "Pixel-Shader")
	for j in MODEL_SHADER_LIST.size():
		var n = GFX_LIST.size() + CONTAINER_LIST.size() + BIND_LIST.size() + MODEL_LIST.size() + DISSOLVE_LIST.size() + j
		if _skip(n):
			continue
		await _compare_container(n, MODEL_SHADER_LIST[j], "Modell")
	var base = GFX_LIST.size() + CONTAINER_LIST.size() + BIND_LIST.size() + MODEL_LIST.size() + DISSOLVE_LIST.size() \
		+ MODEL_SHADER_LIST.size()
	for j in PATH_LIST.size():
		if _skip(base + j):
			continue
		await _compare_container(base + j, PATH_LIST[j], "Pfad")
	for j in PATH_MODEL_LIST.size():
		var n = base + PATH_LIST.size() + j
		if _skip(n):
			continue
		await _compare_container(n, PATH_MODEL_LIST[j], "Modell")
	for j in PATH_EL_LIST.size():
		var n = base + PATH_LIST.size() + PATH_MODEL_LIST.size() + j
		if _skip(n):
			continue
		await _compare(n, PATH_EL_LIST[j], "Pfad wie das Original, die Knoten mit geradem Versatz")
	base += PATH_LIST.size() + PATH_MODEL_LIST.size() + PATH_EL_LIST.size()
	for j in ART_LIST.size() + ART_MODEL_LIST.size() + ART_INFO_LIST.size() + ART_COPY_LIST.size():
		if _skip(base + j):
			continue
		var k = j - ART_LIST.size()
		if k < 0:
			await _compare(base + j, ART_LIST[j])
		elif k < ART_MODEL_LIST.size():
			await _compare_container(base + j, ART_MODEL_LIST[k], "Modell")
		elif k < ART_MODEL_LIST.size() + ART_INFO_LIST.size():
			var it = ART_INFO_LIST[k - ART_MODEL_LIST.size()]
			await _compare(base + j, it[0], it[1])
		else:
			await _compare_container(base + j, ART_COPY_LIST[k - ART_MODEL_LIST.size() - ART_INFO_LIST.size()], "Modell", "Kopien an Partikeln und ECModels, die Knoten zeigen sie nicht")
	base += ART_LIST.size() + ART_MODEL_LIST.size() + ART_INFO_LIST.size() + ART_COPY_LIST.size()
	for j in RIBBON_LIST.size():
		if not _skip(base + j):
			await _compare_ribbons.callv([base + j] + RIBBON_LIST[j])
	base += RIBBON_LIST.size()
	for j in LTN_LIST.size():
		if not _skip(base + j):
			await _compare_ribbons(base + j, LTN_LIST[j][0], LTN_LIST[j][1], 0.35, GPU_MAX_MEAN, "Blitze")
	base += LTN_LIST.size()
	for j in COPY_LIST.size():
		if not _skip(base + j):
			await _compare_ribbons(base + j, COPY_LIST[j][0], COPY_LIST[j][1], 0.35, GPU_MAX_MEAN, "Kopien")
	base += COPY_LIST.size()
	for j in LATE_LIST.size():
		if _skip(base + j):
			continue
		if LATE_LIST[j][1] == "":
			await _compare(base + j, LATE_LIST[j][0], LATE_LIST[j][2], LATE_LIST[j][3] if LATE_LIST[j].size() > 3 else [])
		else:
			await _compare_container.callv([base + j] + LATE_LIST[j])
	if bench:
		await _bench(GFX_LIST[BENCH_GFX])
	await _finish()

func _finish() -> void:
	# Zwischenspeicher freigeben (Texturen der Spieldaten, Shader-Vorrat), sonst meldet Godot beim Beenden Lecks
	for n in root.get_children():
		n.queue_free()
	await _frames(2)
	FwGfx.release()
	Sources.release()
	Parser.release_shader_pool()
	Parser.release_decoder()
	await _frames(2)
	print("NATIV-BILDVERGLEICH %s (%d Prüfungen) - %s" % ["OK" if failures == 0 else "FEHLER", checks, tag])
	quit(0 if failures == 0 else 1)

func _frames(n: int) -> void:
	for k in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _shot() -> Image:
	await _frames(2)
	return root.get_texture().get_image()


# ====================================================
# VERGLEICHSBILDER
# ====================================================
static func _place(m: Node3D, key: String) -> Transform3D: # Größe der GFX-Datei (DedaultScale), Ursprung
	return Transform3D(Basis.from_scale(Vector3.ONE * float(m.default_scale(key))), Vector3.ZERO)

func _read_index() -> Dictionary:
	var file = REF_DIR.path_join(tag + ".json")
	var d = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	return d if d is Dictionary else {}

# Abgelegte Bilder -> {from, why, camera, times, text, noise, images} oder {} (keine; --ablegen=neu: werden ersetzt)
func _reference(ctx: Dictionary) -> Dictionary:
	var d = _index.get("gfx", {}).get(ctx["key"])
	if not d is Dictionary or keep == "alle":
		return {}
	var sheet = Image.new()
	var err = sheet.load_webp_from_buffer(FileAccess.get_file_as_bytes(REF_DIR.path_join(tag).path_join(str(d["file"]))))
	if err != OK:
		print("    Bogen %s nicht lesbar (%s)" % [d["file"], error_string(err)])
		return {}
	var c: Array = d["camera"]
	var out = {"from": d["from"], "why": d["why"], "text": d["text"], "noise": d["noise"], "times": d["times"], "images": [],
		"camera": Transform3D(Basis(Vector3(c[0], c[1], c[2]), Vector3(c[3], c[4], c[5]), Vector3(c[6], c[7], c[8])), Vector3(c[9], c[10], c[11]))}
	var w = int(d["size"][0])
	var h = int(d["size"][1])
	for k in out["times"].size():
		out["images"].append(sheet.get_region(Rect2i(k % REF_COLS * w, k / REF_COLS * h, w, h)))
	return out

# Vergleichsbilder herstellen, wenn es keine gibt (nodes/node_images.gd: aus den Knoten)
func _make_reference(_ctx: Dictionary, _bg: Image) -> Dictionary:
	return {}

# Nach dem Vergleich: ref = womit verglichen wurde ({} = nichts), shown = die nativen Bilder -> abgelegt?
func _keep_reference(ctx: Dictionary, ref: Dictionary, shown: Array, why: String) -> bool:
	if keep == "" or not ref.is_empty():
		return false
	_store(ctx, shown, "nativ", why, [])
	return true

func _store(ctx: Dictionary, images: Array, origin: String, why: String, noise: Array) -> void:
	var w: int = images[0].get_width()
	var h: int = images[0].get_height()
	var sheet = Image.create(w * REF_COLS, h * ceili(images.size() / float(REF_COLS)), false, Image.FORMAT_RGB8)
	for k in images.size():
		var i: Image = images[k].duplicate()
		i.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(i, Rect2i(0, 0, w, h), Vector2i(k % REF_COLS * w, k / REF_COLS * h))
	DirAccess.make_dir_recursive_absolute(REF_DIR.path_join(tag))
	var file = str(ctx["key"]).md5_text().left(12) + ".webp"
	var err = sheet.save_webp(REF_DIR.path_join(tag).path_join(file), false)
	var x = cam.transform
	_index = _read_index() # ein anderer Teil-Lauf kann inzwischen geschrieben haben
	_index["gpu"] = RenderingServer.get_video_adapter_name()
	_index["date"] = Time.get_date_string_from_system()
	if not _index.has("gfx"):
		_index["gfx"] = {}
	_index["gfx"][ctx["key"]] = {"nr": ctx["idx"], "file": file, "from": origin, "why": why, "text": str(ctx["text"]).md5_text(), "size": [w, h],
		"times": ctx["times"], "noise": noise, "camera": [x.basis.x.x, x.basis.x.y, x.basis.x.z, x.basis.y.x, x.basis.y.y, x.basis.y.z,
		x.basis.z.x, x.basis.z.y, x.basis.z.z, x.origin.x, x.origin.y, x.origin.z]}
	var f = FileAccess.open(REF_DIR.path_join(tag + ".json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(_index, "\t", true, true))
	f.close()
	if err != OK:
		_check("Bogen %s geschrieben (%s)" % [file, error_string(err)], false)

# Passt das abgelegte Bild noch zur GFX? Sonst Hinweis und nicht vergleichen
func _outdated(ctx: Dictionary, ref: Dictionary) -> bool:
	if ref.is_empty() or str(ref["text"]) == str(ctx["text"]).md5_text():
		return false
	var edited = Sources.edited_gfx(str(ctx["path"]).get_slice("#", 0)) != ""
	print("  Hinweis %d %s: %s, nicht mit dem abgelegten Bild verglichen" % [ctx["idx"], ctx["path"], "in GFX_Edit geändert" if edited else "Spieldaten geändert"])
	return true

static func _diff(a: Image, b: Image) -> PackedFloat64Array: # [Mittel, Anteil groß, größte, Effekt-Pixel]
	if a.get_size() != b.get_size():
		return PackedFloat64Array([INF, 1.0, 255.0, 0.0])
	if a.get_format() != b.get_format():
		a = a.duplicate()
		a.convert(b.get_format())
	return ClassDB.class_call_static("FwGfxRuntime", "image_diff", a.get_data(), b.get_data(), FLOOR, BIG)

# Text der GFX; mit Rauschen (107 / 109) Amplitude 0 -> [Text, Rauschen entfernt]
func _source(path: String) -> Array:
	var file = Sources.gfx_file(path.get_slice("#", 0))
	if file == "":
		return ["", false]
	var text: String = GfxPacks.new().with_data("\n".join(Parser._decoder().read_lines(file)), file, Sources.importer())
	if path.ends_with("#bahn"):
		# Kreisbahn 102 hinter jedem Pfad, der allein in seinem Keypoint steht (S3g)
		var re = RegEx.create_from_string("CtrlMethodCount: 1\nCtrlType: 110\n((?:(?!InterpolateMode:)[^\n]*\n)*)")
		text = re.sub(text, "CtrlMethodCount: 2\nCtrlType: 110\n$1" + ORBIT_102, true)
		return [text, true]
	var noise = text.contains("CtrlType: 107") or text.contains("CtrlType: 109") or text.contains("GFXELEMENTID: 150") \
		or text.contains("GFXELEMENTID: 152")
	if noise:
		text = RegEx.create_from_string("(?m)^(\\s*Amplitude:).*$").sub(text, "$1 0.000000", true)
	if path in LTN_END_POS:
		text = text.replace("EndPos: 0.000000, 0.000000, 0.000000", "EndPos: 0.000000, 2.000000, 0.000000")
		noise = true # geänderter Text: über eine Datei in user:// bauen
	return [text, noise]

# Kamera so, dass alle Ecken der GFX über ihre Laufzeit ins Bild passen
func _frame_camera(native: Node3D, length: float) -> void:
	cam.position = Vector3(0.0, 2.0, 30.0)
	cam.look_at(Vector3.ZERO)
	native.camera = cam
	var box = AABB()
	var first = true
	for s in 24:
		native.time_ms = length * s / 23.0
		for e in native.element_count():
			for p in native.element_corners(e):
				var w = native.transform * p
				if first:
					box = AABB(w, Vector3.ZERO)
					first = false
				else:
					box = box.expand(w)
	var c = box.get_center() if not first else Vector3.ZERO
	var r = maxf(0.5, box.size.length() * 0.5)
	var dist = r / tan(deg_to_rad(cam.fov * 0.5)) * 1.1
	cam.position = c + Vector3(0.0, 0.35, 1.0).normalized() * dist
	cam.look_at(c)

# own_why: warum die Knoten dort nichts taugen (Vergleichsbild = natives Bild), "" = Knoten sind die Vorlage
func _compare(idx: int, path: String, own_why := "", at_ms := []) -> void:
	var src = _source(path)
	var c = FwGfx.compile_text(src[0])
	if not c["ok"]:
		_check("%d %s: übersetzbar %s" % [idx, path, str(c["problems"])], false)
		return
	var native = FwGfx.spawn(c["data"])
	if native == null:
		_check("%d %s: angelegt" % [idx, path], false)
		return
	native.playing = false
	root.add_child(native)
	var length = native.length_ms()
	_frame_camera(native, length)
	# 152: nicht genau auf einem Vielfachen der Zeit je Punkt (ganze ms) - dort rechnete die Grafikkarte der Knoten x / y knapp
	# darunter und zeigte einen Punkt weniger als das Original (und die native Laufzeit); 180: ebenso auf einem Vielfachen von 40 ms
	var t_shift = 0.37 if src[0].contains("GFXELEMENTID: 152") or src[0].contains("GFXELEMENTID: 180") else 0.0
	var ctx = {"key": "einzeln|" + path, "idx": idx, "path": path, "text": src[0], "own_text": src[1], "what": "", "own_why": own_why,
		"times": at_ms if not at_ms.is_empty() else FRACTIONS.map(func(f): return length * f + t_shift)}
	var ref = _reference(ctx)
	var outdated = _outdated(ctx, ref)
	if not ref.is_empty() and not outdated:
		cam.transform = ref["camera"]
		ctx["times"] = ref["times"]
	var bg: Image = null
	var board = _board(native) if path in WARP_GFX else null
	native.visible = false
	if board != null:
		bg = await _shot()
	if ref.is_empty():
		ref = await _make_reference(ctx, bg)
	# Effekt-Manager: dieselbe Übersetzung als Paket mit einem Eintrag
	var mgr: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	mgr.add_pack(FwGfx.open_pack(c["data"]))
	root.add_child(mgr)
	mgr.set_process(false)
	var key = str(FwGfx.open_pack(c["data"]).paths()[0])
	for sub in mgr.sub_paths(key): # der Abspieler kennt keine Unter-GFX (Container 200): auch hier nicht nachübersetzen (provide)
		FwGfx._own_packs[sub.replace("\\", "/").to_lower()] = null
	var h = mgr.play(key, native.transform) if FwGfx.prepare(mgr, key) else -1
	mgr.set_alpha(h, 0.0)
	mgr.advance(0.0)
	var worst_mean = 0.0
	var worst_share = 0.0
	var pixels = 0
	var native_pixels = 0
	var mgr_mean = 0.0 if h >= 0 else INF
	var direct = path in CPU_UNSTABLE and h >= 0 and bool(mgr.gpu_particles) # Vergleichsbild gegen Manager statt gegen den Abspieler
	var limit = [MAX_MEAN, MAX_SHARE] if ref.get("from", "") != "nativ" else [OWN_MAX_MEAN, OWN_MAX_SHARE]
	var shown = []
	for k in ctx["times"].size():
		var t = float(ctx["times"][k])
		var a: Image = ref["images"][k] if not ref.is_empty() and not outdated else null
		native.time_ms = t
		native.update_now()
		native.visible = true
		var b = await _shot()
		native.visible = false
		if bg != null:
			b = _changed(b, bg)
		if h >= 0:
			mgr.set_time(h, t)
			mgr.set_alpha(h, 1.0)
			mgr.advance(0.0)
			var m_img = await _shot()
			if bg != null:
				m_img = _changed(m_img, bg)
			mgr.set_alpha(h, 0.0)
			mgr.advance(0.0)
			if shots != "":
				m_img.save_png(shots.path_join("%s_%02d_%d_manager.png" % [tag, idx, k]))
			if direct:
				b = m_img
			if not direct or (a != null and not (own_why != "" and ref["from"] == "gerade")): # Knoten nicht die Vorlage: nichts zu messen
				mgr_mean = maxf(mgr_mean, _diff(a if direct else b, m_img)[0])
		shown.append(b)
		native_pixels += int(_diff(b, b)[3])
		if shots != "":
			b.save_png(shots.path_join("%s_%02d_%d_nativ.png" % [tag, idx, k]))
		if a == null:
			continue
		if shots != "":
			a.save_png(shots.path_join("%s_%02d_%d_abgelegt.png" % [tag, idx, k]))
		var d = _diff(a, b)
		worst_mean = maxf(worst_mean, d[0])
		worst_share = maxf(worst_share, d[1])
		pixels += int(d[3])
		if (d[0] > limit[0] or d[1] > limit[1]) and own_why == "":
			print("    t = %.0f ms: Mittel %.2f, große Abweichung %.1f %%, größte %d, Effekt-Pixel %d" % [t, d[0], d[1] * 100.0, int(d[2]), int(d[3])])
	var ribbons = range(native.element_count()).any(func(e): return int(native.element_info(e).get("kind", 0)) == 110)
	if own_why == "" and ref.get("from", "") == "gerade" and ribbons and (worst_mean > MAX_MEAN or worst_share > MAX_SHARE):
		own_why = RIBBON_WHY
	var head = "%d %s (%d Elemente, %.0f ms%s%s)" % [idx, path, native.element_count(), length, ", ohne Rauschen" if src[1] else "",
		", gegen den Manager" if direct else ""]
	_result(ctx, ref, outdated, shown, own_why, head, worst_mean, worst_share, pixels, native_pixels)
	var gpu_parts = false
	for e in native.element_count():
		var info = native.element_info(e)
		gpu_parts = gpu_parts or int(info.get("kind", 0)) in [120, 121, 122, 123, 124, 125] or bool(info.get("gpu", false)) # G3, G5
	gpu_parts = gpu_parts and bool(mgr.gpu_particles)
	_check("%d Effekt-Manager = %s%s: Abweichung Mittel bis %.3f" % [idx, "abgelegtes Bild" if direct else "Abspieler",
		" (Partikel / Bänder / Gitter / Ringe / Blitze auf der GPU)" if gpu_parts else "", mgr_mean],
		mgr_mean <= float(MANAGER_LIMIT.get(idx, GPU_MAX_MEAN if gpu_parts else MANAGER_MAX_MEAN)))
	native.queue_free()
	mgr.queue_free()
	if board != null:
		board.queue_free()
	await _frames(1)

# Ergebnis gegen das Vergleichsbild melden und (--ablegen, nodes/node_images.gd) ablegen
func _result(ctx: Dictionary, ref: Dictionary, outdated: bool, shown: Array, own_why: String, head: String, mean: float, share: float,
		pixels: int, native_pixels: int) -> void:
	var kept = _keep_reference(ctx, ref, shown, own_why)
	if ref.is_empty():
		_check("%s: %s, %d Effekt-Pixel" % [head, "Bild abgelegt" if kept else "kein Vergleichsbild (--ablegen)", native_pixels], kept and native_pixels > 0)
	elif outdated:
		_check("%s: sichtbar, %d Effekt-Pixel" % [head, native_pixels], native_pixels > 0)
	elif ref["from"] == "gerade" and own_why != "": # Knoten nur zur Auskunft (beim Ablegen)
		_check("%s, %s: nativ sichtbar (%d Effekt-Pixel), zu den Knoten Mittel %.2f" % [head, own_why, native_pixels, mean], native_pixels > 0)
	else:
		var own = ref["from"] == "nativ"
		_check("%s: Abweichung vom %s Mittel bis %.2f, groß bis %.2f %%, Effekt-Pixel %d" % [head, "abgelegten nativen Bild" if own else "Knoten-Bild",
			mean, share * 100.0, pixels], mean <= (OWN_MAX_MEAN if own else MAX_MEAN) and share <= (OWN_MAX_SHARE if own else MAX_SHARE) and pixels > 0)

# Container, Modelle, Pixel-Shader: nur der Manager zeigt sie; own_why wie bei _compare
func _compare_container(idx: int, path: String, what := "Container", own_why := "") -> void:
	var built = _pack_of(path)
	var mgr: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	mgr.add_pack(FwGfx.open_pack(built["data"]))
	root.add_child(mgr)
	mgr.set_process(false)
	var key = path.to_lower()
	var ok = FwGfx.prepare(mgr, key)
	if not ok:
		_check("%d %s: im Manager vorbereitet (%d GFX im Paket)" % [idx, path, built["count"]], false)
		mgr.queue_free()
		return
	var place = _place(mgr, key)
	# derselbe Manager ohne die Grafikkarten-Rechnung (G3 / G5): Partikel und Gitter samt aller Kopien müssen gleich aussehen
	var ref: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	ref.gpu_particles = false
	ref.add_pack(FwGfx.open_pack(built["data"]))
	root.add_child(ref)
	ref.set_process(false)
	FwGfx.prepare(ref, key)
	var hr = ref.play(key, place)
	var ref_mean = 0.0
	var light: DirectionalLight3D = null
	if what == "Modell": # Licht für die beleuchteten Modell-Materialien
		light = DirectionalLight3D.new()
		light.rotation = Vector3(-0.8, 0.6, 0.0)
		root.add_child(light)
	var h = mgr.play(key, place)
	var length = maxf(1000.0, float(mgr.loop_length_ms(key)) * float(mgr.file_speed(key)))
	# Kamera: erst weit weg, die Reichweiten lernen (jede Zeit einmal gerechnet), dann alle Kind-Instanzen umfassen
	cam.position = Vector3(0.0, 2.0, 30.0)
	cam.look_at(Vector3.ZERO)
	var spheres = []
	for s in 48:
		mgr.set_time(h, length * s / 47.0)
		mgr.advance(0.0)
		ref.set_time(hr, length * s / 47.0)
		ref.advance(0.0)
	for s in 48:
		mgr.set_time(h, length * s / 47.0)
		mgr.advance(0.0)
		ref.set_time(hr, length * s / 47.0)
		ref.advance(0.0)
		_collect_spheres(ref, hr, spheres) # der Prozessor-Weg hat für jede Kopie an einem Partikel eine Kind-Instanz
		_model_spheres(mgr, h, spheres)
	var box = AABB()
	for k in spheres.size():
		var sp: Array = spheres[k]
		var b = AABB(sp[0] - Vector3.ONE * sp[1], Vector3.ONE * sp[1] * 2.0)
		box = b if k == 0 else box.merge(b)
	var c = box.get_center()
	var r = maxf(0.5, box.size.length() * 0.5)
	var dist = r / tan(deg_to_rad(cam.fov * 0.5)) * 1.1
	cam.position = c + Vector3(0.0, 0.35, 1.0).normalized() * dist
	cam.look_at(c)
	var ctx = {"key": "ganz|" + path, "idx": idx, "path": path, "text": built["texts"], "own_text": false, "what": what, "own_why": own_why, "place": place,
		"times": FRACTIONS.map(func(f): return length * f)}
	var pic = _reference(ctx)
	var outdated = _outdated(ctx, pic)
	if not pic.is_empty() and not outdated:
		cam.transform = pic["camera"]
		ctx["times"] = pic["times"]
	mgr.set_alpha(h, 0.0)
	mgr.advance(0.0)
	ref.set_alpha(hr, 0.0)
	ref.advance(0.0)
	if pic.is_empty():
		pic = await _make_reference(ctx, null)
	var limit = [MAX_MEAN, MAX_SHARE] if pic.get("from", "") != "nativ" else [OWN_MAX_MEAN, OWN_MAX_SHARE]
	var worst_mean = 0.0
	var worst_share = 0.0
	var pixels = 0
	var shown_pixels = 0
	var shown = []
	var noisy = 0 # Zeiten im Eigenrauschen der Textur
	for k in ctx["times"].size():
		var t = float(ctx["times"][k])
		var a: Image = pic["images"][k] if not pic.is_empty() and not outdated else null
		mgr.set_time(h, t)
		mgr.set_alpha(h, 1.0)
		mgr.advance(0.0)
		ref.set_time(hr, t)
		ref.set_alpha(hr, 0.0)
		ref.advance(0.0)
		if path in OWN_CLOCK: # der Halter reicht Zeit und Alpha erst im nächsten Bild an die GFX am Modell weiter
			for i in 20:
				await process_frame
				mgr.advance(0.05)
		var b = await _shot()
		mgr.set_alpha(h, 0.0)
		mgr.advance(0.0)
		ref.set_alpha(hr, 1.0)
		ref.advance(0.0)
		if path in OWN_CLOCK:
			await process_frame
			mgr.advance(0.0)
			for i in 20:
				await process_frame
				ref.advance(0.05)
		var on_cpu = await _shot()
		ref.set_alpha(hr, 0.0)
		ref.advance(0.0)
		shown.append(b)
		shown_pixels += int(_diff(b, b)[3])
		ref_mean = maxf(ref_mean, _diff(on_cpu, b)[0])
		if shots != "":
			var stem = shots.path_join("%s_%02d_%d" % [tag, idx, k])
			b.save_png(stem + "_manager.png")
			on_cpu.save_png(stem + "_prozessor.png")
			if a != null:
				a.save_png(stem + "_abgelegt.png")
		if a == null:
			continue
		var d = _diff(a, b)
		if k < pic["noise"].size() and (d[0] > MAX_MEAN or d[1] > MAX_SHARE):
			# Modelle auf der Grafikkarte (G5): ihre Ecken liegen um Bruchteile eines Bildpunkts anders. Feine Texturen ohne
			# Mipmaps flimmern dabei - Maß ist das Eigenrauschen: dieselbe Knoten-GFX, die Kamera um NOISE_PX gedreht (mit abgelegt)
			var own: Array = pic["noise"][k]
			print("    t = %.0f ms: Mittel %.2f / %.1f %%, Eigenrauschen bei %.1f Bildpunkten %.2f / %.1f %%" % [t, d[0], d[1] * 100.0, NOISE_PX, own[0], own[1] * 100.0])
			if d[0] <= own[0] and d[1] <= own[1]:
				noisy += 1
				d[0] = 0.0
				d[1] = 0.0
		worst_mean = maxf(worst_mean, d[0])
		worst_share = maxf(worst_share, d[1])
		pixels += int(d[3])
		if (d[0] > limit[0] or d[1] > limit[1]) and own_why == "":
			print("    t = %.0f ms: Mittel %.2f, große Abweichung %.1f %%, größte %d, Effekt-Pixel %d" % [t, d[0], d[1] * 100.0, int(d[2]), int(d[3])])
	_result(ctx, pic, outdated, shown, own_why, "%d %s (%s, %d GFX im Paket, %.0f ms%s)" % [idx, path, what, built["count"], length,
		", %d Zeiten im Eigenrauschen" % noisy if noisy > 0 else ""], worst_mean, worst_share, pixels, shown_pixels)
	_check("%d Grafikkarte = Prozessor%s: Abweichung Mittel bis %.3f" % [idx, " (Auskunft)" if what == "Modell" or path in REF_INFO else "",
		ref_mean], ref_mean <= GPU_MAX_MEAN or what == "Modell" or path in REF_INFO)
	mgr.queue_free()
	ref.queue_free()
	if light != null:
		light.queue_free()
	await _frames(1)

# Paket aus einer GFX und allen ihren Unter-GFX
func _pack_of(path: String) -> Dictionary:
	var texts = {}
	var todo = [path]
	while not todo.is_empty():
		var p = str(todo.pop_back())
		var key = p.replace("\\", "/").to_lower()
		if texts.has(key) or Sources.gfx_file(p) == "":
			continue
		texts[key] = GfxPacks.new().with_data("\n".join(Parser._decoder().read_lines(Sources.gfx_file(p))), Sources.gfx_file(p), Sources.importer())
		todo.append_array(Array(ClassDB.class_call_static("FwGfxRuntime", "compile_gfx", texts[key])["subs"]))
	var out: Dictionary = ClassDB.class_call_static("FwGfxRuntime", "build_pack", texts)
	var keys = texts.keys()
	keys.sort()
	out["texts"] = "\n".join(keys.map(func(k): return k + "\n" + texts[k])) # für die Prüfsumme des Vergleichsbilds
	return out

# G5: Bänder (what: Blitze) im Shader = auf dem Prozessor, Bild für Bild; moving: die GFX fährt und dreht sich (Lage-Geschichte)
func _compare_ribbons(idx: int, path: String, moving: bool, zoom := 0.35, limit := GPU_MAX_MEAN, what := "Bänder") -> void:
	var built = _pack_of(path)
	var key = path.to_lower()
	var mgrs = []
	var hs = []
	for gpu in [true, false]:
		var m: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
		m.gpu_particles = gpu
		m.add_pack(FwGfx.open_pack(built["data"]))
		root.add_child(m)
		m.set_process(false)
		if not FwGfx.prepare(m, key):
			_check("%d %s: vorbereitet" % [idx, path], false)
			m.queue_free()
			for x in mgrs:
				x.queue_free()
			return
		mgrs.append(m)
		hs.append(m.play(key, Transform3D.IDENTITY))
	if path in LTN_END_POS:
		for line in Parser._decoder().read_lines(Sources.gfx_file(path)):
			if str(line).begins_with("Name: "):
				for k in 2:
					mgrs[k].set_lightning_end(hs[k], str(line).substr(6).strip_edges().hash(), 1, Vector3(0.5, 2.0, 0.3))
	var length = maxf(1000.0, float(mgrs[0].loop_length_ms(key)) * float(mgrs[0].file_speed(key)))
	var place = func(t: float) -> Transform3D:
		if not moving:
			return Transform3D.IDENTITY
		return Transform3D(Basis(Vector3.UP, t * 0.0015), Vector3(sin(t * 0.002) * 1.5, 0.0, t * 0.0005))
	cam.position = Vector3(0.0, 2.0, 30.0)
	cam.look_at(Vector3.ZERO)
	var steps = int(ceil(length / 33.3))
	var spheres = []
	for s in steps + 1:
		for k in 2:
			mgrs[k].place(hs[k], place.call(s * 33.3))
			mgrs[k].set_time(hs[k], s * 33.3)
			mgrs[k].advance(0.0)
		if s % 4 == 0:
			_collect_spheres(mgrs[1], hs[1], spheres)
	var box = AABB()
	for k in spheres.size():
		var b = AABB(spheres[k][0] - Vector3.ONE * spheres[k][1], Vector3.ONE * spheres[k][1] * 2.0)
		box = b if k == 0 else box.merge(b)
	# näher als die volle Hülle: die Kugeln sind großzügig
	cam.position = box.get_center() + Vector3(0.0, 0.35, 1.0).normalized() * maxf(0.5, box.size.length() * zoom) / tan(deg_to_rad(cam.fov * 0.5))
	cam.look_at(box.get_center())
	var shots_at = {}
	for f in FRACTIONS:
		shots_at[int(steps * f)] = true
	var worst = 0.0
	var pixels = 0
	var usec = [0, 0]
	for s in steps + 1:
		for k in 2:
			mgrs[k].place(hs[k], place.call(s * 33.3))
			mgrs[k].set_time(hs[k], s * 33.3)
			mgrs[k].set_alpha(hs[k], 1.0)
			mgrs[k].advance(0.0)
			usec[k] += int(mgrs[k].last_update_usec())
		if not shots_at.has(s):
			continue
		var imgs = []
		for k in 2:
			mgrs[k].set_alpha(hs[k], 1.0)
			mgrs[1 - k].set_alpha(hs[1 - k], 0.0)
			mgrs[0].advance(0.0)
			mgrs[1].advance(0.0)
			imgs.append(await _shot())
			if shots != "":
				imgs[k].save_png(shots.path_join("%s_%02d_%03d_%s.png" % [tag, idx, s, ["karte", "prozessor"][k]]))
		var d: PackedFloat64Array = ClassDB.class_call_static("FwGfxRuntime", "image_diff", imgs[1].get_data(), imgs[0].get_data(), FLOOR, BIG)
		worst = maxf(worst, d[0])
		pixels += int(d[3])
	_check("%d %s%s: %s Grafikkarte = Prozessor, Abweichung Mittel bis %.3f, Effekt-Pixel %d, Prozessor-Zeit je Bild %.0f statt %.0f µs" % [
		idx, path, ", bewegt" if moving else "", what, worst, pixels, float(usec[0]) / (steps + 1), float(usec[1]) / (steps + 1)],
		worst <= limit and pixels > 0)
	for m in mgrs:
		m.queue_free()
	await _frames(1)

# Modelle 160 der Instanz h: Kugeln um sie bzw. um die sichtbaren Netze ihrer Halter (die Reichweite lernt der Manager nur aus
# Vierecken)
func _model_spheres(mgr: Node3D, h: int, out: Array) -> void:
	if not mgr.has_method("model_nodes"):
		return
	for n in mgr.model_nodes(h):
		if n != null and n.visible:
			_mesh_spheres(n, out)
	for j in 32 if mgr.has_method("model_state") else 0: # auf der Grafikkarte (G5): Kugel um das Modell in seiner Aktion
		var st: Dictionary = mgr.model_state(h, j)
		if not st.is_empty():
			out.append([st["mitte"], maxf(0.05, st["radius"])])

func _mesh_spheres(n: Node, out: Array) -> void:
	if n is VisualInstance3D and n.is_visible_in_tree():
		var b: AABB = n.global_transform * n.get_aabb()
		out.append([b.get_center(), maxf(0.05, b.size.length() * 0.5)])
	elif n.get_script() == FwGfx.Slot: # GFX am Modell (Platzhalter, K1): der Manager zeichnet sie, hier zählt der Ort
		out.append([n.global_position, 0.6])
	for c in n.get_children(true):
		_mesh_spheres(c, out)

# Kugeln (Mitte, Radius in der Welt) der gezeigten Instanz h und ihrer Kinder (Container, Kopien an Partikeln) mit der
# gelernten Reichweite ihrer Vorlagen
func _collect_spheres(mgr: Node3D, h: int, out: Array) -> void:
	var xf: Transform3D = mgr.placement(h)
	var r = float(mgr.instance_reach(h))
	var s = maxf(xf.basis.x.length(), maxf(xf.basis.y.length(), xf.basis.z.length()))
	if mgr.is_shown(h) and r > 0.0:
		out.append([xf.origin, r * s])
	for k in mgr.kids(h):
		if k >= 0:
			_collect_spheres(mgr, k, out)
	var n = 0
	while true:
		var dk: PackedInt64Array = mgr.dummy_kids(h, n)
		if dk.is_empty():
			break
		for k in dk:
			_collect_spheres(mgr, k, out)
		n += 1

# Schachbrett hinter der GFX (Warp verschiebt das Bild dahinter; vor Schwarz wäre er unsichtbar)
func _board(native: Node3D) -> Node3D:
	var img = Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var on = ((x / 8) + (y / 8)) % 2 == 0
			img.set_pixel(x, y, Color(0.8, 0.5, 0.2) if on else Color(0.1, 0.3, 0.7))
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.uv1_scale = Vector3(8.0, 8.0, 1.0)
	var mi = MeshInstance3D.new()
	var q = QuadMesh.new()
	var d = cam.global_position.distance_to(native.global_position)
	q.size = Vector2.ONE * d * 4.0
	mi.mesh = q
	mi.material_override = mat
	root.add_child(mi)
	mi.global_transform = Transform3D(cam.global_basis, cam.global_position - cam.global_basis.z * d * 2.0)
	return mi

# Was die GFX gegenüber dem Hintergrund ändert: |Bild - Hintergrund| je Kanal (Warp zeigt nur den verschobenen Hintergrund)
func _changed(img: Image, bg: Image) -> Image:
	var a = img.get_data()
	var b = bg.get_data()
	var out = PackedByteArray()
	out.resize(a.size())
	var step = 4 if img.get_format() == Image.FORMAT_RGBA8 else 3
	for i in a.size():
		out[i] = 255 if step == 4 and i % 4 == 3 else absi(a[i] - b[i])
	return Image.create_from_data(img.get_width(), img.get_height(), false, img.get_format(), out)

# Über BENCH_FRAMES Bilder ohne V-Sync: [Bildzeit ms (Wanduhr), Zeichnen CPU ms, Zeichnen GPU ms (letztes Bild)].
# Die Zeichenzeiten nur einmal am Ende abfragen - die Abfrage wartet auf den Render-Thread.
func _measure() -> Array:
	var vp = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	await _frames(10)
	var t0 = Time.get_ticks_usec()
	for k in BENCH_FRAMES:
		await process_frame
	var wall = (Time.get_ticks_usec() - t0) / 1000.0 / BENCH_FRAMES
	return [wall, RenderingServer.viewport_get_measured_render_time_cpu(vp),
		RenderingServer.viewport_get_measured_render_time_gpu(vp)]

func _grid(n: Node3D, i: int) -> void:
	n.position = Vector3((i % 20 - 9.5) * 3.0, 0.0, -float(i / 20) * 3.0)

func _bench(path: String) -> void:
	print("Zeitvergleich: %d x %s (ohne V-Sync)" % [BENCH_COUNT, path])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	cam.position = Vector3(0.0, 25.0, 30.0)
	cam.look_at(Vector3(0.0, 0.0, -20.0))
	var base = await _measure()
	# nativ: einmal übersetzen, Kompilat je Kopie laden
	var c = FwGfx.compile_path(path)
	FwGfx.spawn(c["data"]).free() # Texturen, Shader und Materialien einmal vorab (wie der Effekt-Vorrat)
	var holder = Node3D.new()
	root.add_child(holder)
	var t0 = Time.get_ticks_usec()
	var players = []
	for i in BENCH_COUNT:
		var p = FwGfx.spawn(c["data"])
		p.looping = true
		p.time_ms = i * 37.0
		_grid(p, i)
		holder.add_child(p)
		players.append(p)
	var t_native_make = (Time.get_ticks_usec() - t0) / 1000.0
	var m_native = await _measure()
	var upd = 0
	for p in players:
		upd += p.last_update_usec()
	var eval_us = ClassDB.class_call_static("FwGfxRuntime", "bench_eval", c["data"], 1000) / 1000.0
	# Bild aller Kopien zu festen Zeiten (Vergleich mit dem Manager unten: zeichnet er wirklich alle?)
	for i in players.size():
		players[i].playing = false
		players[i].time_ms = i * 37.0
		players[i].update_now()
	var shot_players = await _shot()
	holder.queue_free()
	await _frames(2)
	# Effekt-Manager: Vorrat vorab (wie im Ladebildschirm), dann BENCH_COUNT Instanzen ohne Knoten
	var mgr: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	var key = str(FwGfx.open_pack(c["data"]).paths()[0])
	mgr.add_pack(FwGfx.open_pack(c["data"]))
	root.add_child(mgr)
	FwGfx.prepare(mgr, key, BENCH_COUNT)
	var probe = Node3D.new()
	var scale = Basis.from_scale(Vector3.ONE * float(mgr.default_scale(key)))
	var made0 = mgr.meshes_created()
	t0 = Time.get_ticks_usec()
	var handles = []
	for i in BENCH_COUNT:
		_grid(probe, i)
		var h = mgr.play(key, Transform3D(scale, probe.position))
		mgr.set_time(h, i * 37.0)
		handles.append(h)
	var t_mgr_make = (Time.get_ticks_usec() - t0) / 1000.0
	probe.free()
	var m_mgr = await _measure()
	var mgr_upd = mgr.last_update_usec()
	var made_late = mgr.meshes_created() - made0
	var draws = mgr.last_draw_count()
	for i in handles.size():
		mgr.set_speed(handles[i], 0.0)
		mgr.set_time(handles[i], i * 37.0)
	var shot_mgr = await _shot()
	var dm: PackedFloat64Array = ClassDB.class_call_static("FwGfxRuntime", "image_diff", shot_players.get_data(), shot_mgr.get_data(),
		FLOOR, BIG)
	if shots != "":
		shot_players.save_png(shots.path_join("%s_bench_abspieler.png" % tag))
		shot_mgr.save_png(shots.path_join("%s_bench_manager.png" % tag))
	mgr.queue_free()
	await _frames(2)
	print("  leer:   Bild %.2f ms, Zeichnen CPU %.2f ms, GPU %.2f ms" % base)
	print("  nativ:  anlegen %.1f ms, Bild %.2f ms (davon Rechnen + Puffer %.2f ms), Zeichnen CPU %.2f ms, GPU %.2f ms" % [
		t_native_make, m_native[0], upd / 1000.0, m_native[1], m_native[2]])
	print("  Manager: abspielen %.1f ms (%d Netze nachgelegt), Bild %.2f ms (davon Rechnen + Puffer %.2f ms), Zeichnen CPU %.2f ms, GPU %.2f ms" % [
		t_mgr_make, made_late, m_mgr[0], mgr_upd / 1000.0, m_mgr[1], m_mgr[2]])
	print("  reine Auswertung je GFX und Bild: %.2f µs" % eval_us)
	_check("Zeitvergleich gemessen (Manager ohne nachgelegte Netze: %s)" % [made_late == 0], made_late == 0)
	_check("Manager zeichnet alle %d Kopien in %d Aufrufen (C3): Abweichung zu den Abspielern Mittel %.3f, groß %.2f %%, Effekt-Pixel %d" % [
		BENCH_COUNT, draws, dm[0], dm[1] * 100.0, int(dm[3])], draws > 0 and draws <= 8 and dm[0] <= MAX_MEAN and dm[1] <= MAX_SHARE
		and dm[3] > 0)
