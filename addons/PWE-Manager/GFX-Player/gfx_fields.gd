@tool
extends RefCounted

# ====================================================
# Namen und Erklärungen der .gfx-Werte für den GFX-Player (K2): deutscher Name, Gruppe, Art und Hinweis je Schlüssel, nach dem
# Editor des Originals (GfxCommon2/A3DGFXEditorInterface.cpp) und dem, was die Laufzeit daraus macht. Alle 186 Schlüssel der
# Elemente, dazu Kopf, Keypoints, CtrlTypes und PSConst der 17.424 GFX (gezählt 2026-12-23) stehen hier; ein unbekannter
# Schlüssel erscheint mit seinem Original-Namen unter "Weitere Werte".
#   field(Schlüssel, Element-Art)  -> {"name", "group", "type", "hint"} ("type" siehe show())
#   show(type, Text)               -> {"text": Anzeige, "color": Color oder null}
#   locked(Schlüssel, Element-Art) -> warum sich der Wert nicht ändern lässt, "" = änderbar (K3)
#   to_raw(Zahl, alter Text)       -> Text in der Schreibweise der Datei ("5" bleibt ganz, "5.000000" bekommt sechs Stellen)
# ====================================================

const ELEMENTS = {
	100: "Decal 3D", 101: "Decal Bildschirm", 102: "Decal Kreuz", 110: "Band", 111: "Band (erweitert)", 120: "Partikel Punkt",
	121: "Partikel Quader", 122: "Partikel Modell", 123: "Partikel Ellipsoid", 124: "Partikel Zylinder", 125: "Partikel Kurve",
	126: "Partikel Skelett", 130: "Licht", 140: "Ring", 150: "Blitz", 151: "Blitz verzweigt", 152: "Blitz erweitert", 160: "Modell",
	170: "Klang", 180: "Blitz-Band", 190: "Paraboloid", 200: "Container", 210: "Gitter 3D", 211: "Gitter Bildschirm",
	220: "Physik-Partikel", 221: "Physik-Punkte", 230: "ECModel", 240: "Schleife", 250: "Modell-Platzhalter",
}
const ELEMENT_HINTS = {
	100: "Fläche im Raum, z.B. auf dem Boden (ID_ELE_TYPE_DECAL_3D)", 101: "Fläche, die immer zur Kamera zeigt (DECAL_2D)",
	102: "zwei gekreuzte Flächen (DECAL_BILLBOARD)", 110: "Spur hinter der Bewegung (TRAIL)", 200: "spielt eine andere GFX als Unter-GFX",
	130: "Lichtquelle", 170: "Klang-Datei", 160: "Modell (.smd) mit Aktion", 230: "ganzes Spielmodell (.ecm)",
	210: "verformbares Gitter aus Punkten (GRID_DECAL_3D)", 140: "Zylinder- oder Kegelmantel", 190: "gewölbte Schale",
	122: "Partikel auf der Oberfläche eines Modells", 125: "Partikel entlang einer Kurve",
}
const CTRLS = {
	100: "Bewegung", 101: "Drehen (Fläche)", 102: "Drehen um Achse", 103: "Umlauf um Achse", 104: "Zum Punkt hin / weg",
	105: "Farbe ändern", 106: "Größe ändern", 107: "Farb-Rauschen", 108: "Farbverlauf", 109: "Größen-Rauschen", 110: "Kurve abfahren",
	111: "Größenverlauf", 112: "Rauschen",
}
const CTRL_HINTS = {
	100: "geradlinig in eine Richtung", 101: "um die eigene Blickachse (Rad_2D)", 102: "dreht das Element mit um eine Achse",
	103: "läuft um eine Achse, ohne sich mitzudrehen", 104: "Vel über 0 zum Punkt hin, unter 0 weg", 105: "Farbe je Sekunde",
	106: "Größe je Sekunde, dazu kleinster und größter Wert", 108: "Stufen mit Farbe und Dauer", 111: "Stufen mit Größe und Dauer",
	110: "Bahn durch die Punkte", 112: "Kamerawackeln (Kopf)",
}
# Reihenfolge der Klappen je Element
const GROUPS = ["Allgemein", "Aussehen", "Form", "Ausstoß", "Partikel", "Blitz", "Licht", "Klang", "Modell", "Container", "Gitter", "Zeit", "Boden",
	"Bindung", "Weitere Werte"]
const OPEN_GROUPS = ["Aussehen", "Form", "Ausstoß", "Partikel", "Blitz", "Licht", "Klang", "Modell", "Container"]
const HEADER_FIRST = ["MOXTVersion", "DedaultScale", "PlaySpeed", "DefaultAlpha", "FaceToViewer", "ShakeCam"]
const COUNTERS = ["GFXELEMENTCOUNT", "KEYPOINTCOUNT", "AffectorCount", "PSConstCount", "CtrlMethodCount", "PSTargetCount"] # rechnet der Schreiber

const BLEND = {1: "Null", 2: "Eins", 3: "Farbe", 4: "1 - Farbe", 5: "Alpha", 6: "1 - Alpha"}
const BLEND_PAIR = {"5/6": "Normal", "5/2": "Additiv", "2/2": "Additiv stark", "2/4": "Aufhellen"}
const LAYERS = {0: "normal", 1: "hinten 1", 2: "vorn 1", 3: "hinten 2", 4: "vorn 2", 5: "hinten 3", 6: "vorn 3", 7: "hinten 4", 8: "vorn 4"}
const LIGHTS = {1: "Punkt", 2: "Kegel", 3: "Richtung"}
const INTERP = {0: "linear", 1: "Kurve"}

# Schlüssel: [Name (oder Liste je Vorkommen), Gruppe, Art, Hinweis]
const FIELDS = {
	"GFXELEMENTID": ["Element-Art", "Allgemein", "int", ""],
	"Name": ["Name", "Allgemein", "text", "Andere Elemente verweisen darüber (BindEle, DummyEle)"],
	"Priority": ["Detailstufe", "Allgemein", "int", "Ab welcher Effekt-Stufe das Element gezeigt wird (keine Zeichenreihenfolge)"],
	"CanDoFadeOut": ["Blendet mit aus", "Allgemein", "bool", "Aus: beim Ausblenden der GFX sofort weg"],
	"SrcBlend": ["Misch-Quelle", "Aussehen", "blend", ""],
	"DestBlend": ["Misch-Ziel", "Aussehen", "blend", "Eins = leuchtet auf, 1 - Alpha = deckt ab"],
	"TexFile": ["Textur", "Aussehen", "tex", ""],
	"TexRow": ["Bildreihen", "Aussehen", "int", "Bilder untereinander in der Textur"],
	"TexCol": ["Bildspalten", "Aussehen", "int", "Bilder nebeneinander in der Textur"],
	"TexInterval": ["Bilddauer", "Aussehen", "ms", "Zeit je Einzelbild"],
	"TexAnimMaxTime": ["Bildfolge höchstens", "Aussehen", "ms", "Danach bleibt das Bild stehen, 0 = ohne Grenze"],
	"RenderLayer": ["Zeichenebene", "Aussehen", "layer", "Reihenfolge beim Zeichnen; in einer Ebene zählt die Reihenfolge in der Datei"],
	"ZEnable": ["Verdeckbar", "Aussehen", "bool", "Tiefentest: verschwindet hinter anderen Dingen"],
	"Warp": ["Flimmern", "Aussehen", "bool", "Verzerrt das Bild dahinter, statt zu leuchten"],
	"TileMode": ["Kacheln", "Aussehen", "bool", ""],
	"TexSpeed": [["Texturlauf U", "Texturlauf V"], "Aussehen", "f", "Verschiebt die Textur je Sekunde"],
	"UReverse": ["U gespiegelt", "Aussehen", "bool", ""],
	"VReverse": ["V gespiegelt", "Aussehen", "bool", ""],
	"UVExchg": ["U / V getauscht", "Aussehen", "bool", ""],
	"NoDownSample": ["Volle Texturgröße", "Aussehen", "bool", "Auch bei niedriger Texturqualität"],
	"IsUseParUV": ["Textur auf Fläche verteilt", "Aussehen", "bool", "Teilt die Textur auf die Partikel der Fläche auf"],
	"InitRandomTexture": ["Zufälliges Startbild", "Aussehen", "bool", ""],
	"PSFileVersion": ["PixelShader-Version", "PixelShader", "int", ""],
	"ShaderFile": ["Shader", "PixelShader", "text", ".sdr des Originals"],
	"ShaderTex": ["Zweite Textur", "PixelShader", "tex", "z.B. Muster beim Auflösen"],
	"StartTime": ["Beginnt nach", "Zeit", "ms", ""],
	"RepeatCount": ["Durchläufe", "Zeit", "count", "-1 = endlos"],
	"RepeatDelay": ["Pause dazwischen", "Zeit", "ms", ""],
	"ResetLoopEnd": ["Am Ende zurücksetzen", "Zeit", "bool", "Jeder Durchlauf beginnt neu"],
	"MatchGrnd": ["Nach Bodenneigung", "Boden", "bool", "Richtet sich nach der Neigung des Bodens"],
	"GroundHeight": ["Auf Bodenhöhe", "Boden", "bool", ""],
	"GrndNormOnly": ["Nur Bodenneigung", "Boden", "bool", ""],
	"MatchSurface": ["Schmiegt sich an", "Boden", "bool", "Folgt den Unebenheiten des Bodens"],
	"SurfaceUseParentDir": ["Richtung der GFX", "Boden", "bool", "Beim Anschmiegen"],
	"MaxExtent": ["Größte Ausdehnung", "Boden", "m", "Rechnet der Editor des Originals"],
	"YawEffect": ["Dreht auf dem Boden mit", "Boden", "bool", ""],
	"IsStartOnGrnd": ["Beginnt am Boden", "Boden", "bool", ""],
	"BindEle": ["Folgt Element", "Bindung", "text", "Bewegt sich mit dem Element dieses Namens"],
	"IsDummy": ["Vorlage", "Bindung", "bool", "Wird selbst nicht gezeichnet, nur als Kopie an Partikeln"],
	"DummyEle": ["Zeigt Vorlage", "Bindung", "text", "Statt der eigenen Fläche zeichnet jeder Partikel eine Kopie dieses Elements"],

	"Width": ["Breite", "Form", "m", ""],
	"Height": ["Höhe", "Form", "m", ""],
	"RotFromView": ["Zur Kamera gedreht", "Form", "bool", ""],
	"NoScale": [["Breite fest", "Höhe fest"], "Form", "bool", "Größe ändert sich nicht mit"],
	"OrgPt": [["Ankerpunkt quer", "Ankerpunkt hoch"], "Form", "f", "0,5 = Mitte, 0 und 1 = Kanten"],
	"ZOffset": ["Zur Kamera versetzt", "Form", "m", ""],
	"Radius": ["Radius", "Form", "m", ""],
	"Pitch": ["Neigung", "Form", "rad", ""],
	"Sects": ["Teilstücke", "Form", "int", "0 = selbst gewählt"],
	"NoRadScale": ["Radius fest", "Form", "bool", ""],
	"NoHeiScale": ["Höhe fest", "Form", "bool", ""],
	"OrgAtCenter": ["Ursprung in der Mitte", "Form", "bool", "Aus: am unteren Rand"],
	"Coeff": ["Wölbung", "Form", "f", ""],
	"height": ["Höhe", "Form", "m", ""],
	"OrgPos1": ["Kante 1", "Form", "vec3", "Oberes Ende des Bands"],
	"OrgPos2": ["Kante 2", "Form", "vec3", "Unteres Ende des Bands"],
	"SegLife": ["Länge der Spur", "Form", "ms", "So lange bleibt ein Stück stehen"],
	"Bind": ["An GFX gebunden", "Form", "bool", "Aus: die Spur bleibt in der Welt liegen"],
	"Spline": ["Geglättet", "Form", "bool", ""],
	"EnableMat": ["Lage vom Spiel", "Form", "bool", ""],
	"EnableOrgPos1": ["Kante 1 vom Spiel", "Form", "bool", ""],
	"EnableOrgPos2": ["Kante 2 vom Spiel", "Form", "bool", ""],
	"EnablePos": ["Punkte vom Spiel", "Form", "bool", ""],
	"Pos": [["Kante 1", "Kante 2"], "Form", "vec3", ""],
	"Amp": [["Ausschlag kleinster", "Ausschlag größter"], "Form", "m", ""],

	"EmissionRate": ["Menge", "Ausstoß", "f/s", "Neue Partikel je Sekunde"],
	"Quota": ["Höchstens zugleich", "Ausstoß", "count", "-1 = die Laufzeit rechnet es aus"],
	"Angle": ["Streuwinkel", "Ausstoß", "rad", ""],
	"Speed": ["Geschwindigkeit", "Ausstoß", "m/s", ""],
	"ParAcc": ["Beschleunigung", "Ausstoß", "m/s²", "In Flugrichtung"],
	"AccDir": ["Kraft Richtung", "Ausstoß", "vec3", "Z.B. Schwerkraft oder Wind"],
	"Acc": ["Kraft Stärke", "Ausstoß", "m/s²", ""],
	"IsDrag": ["Bremst ab", "Ausstoß", "bool", ""],
	"DragPow": ["Bremskraft", "Ausstoß", "f", ""],
	"AreaSize": ["Bereich", "Ausstoß", "vec3", "Größe, in der die Partikel entstehen"],
	"IsSurface": ["Nur an der Oberfläche", "Ausstoß", "bool", "Aus: im ganzen Bereich"],
	"IsAvgGen": ["Gleichmäßig verteilt", "Ausstoß", "bool", ""],
	"AlphaSeg": ["Teilung ringsum", "Ausstoß", "int", ""],
	"BetaSeg": ["Teilung hoch", "Ausstoß", "int", ""],
	"AvgGenSeg": ["Teilung der Kurve", "Ausstoß", "int", ""],
	"IsAvgGenSeq": ["Der Reihe nach", "Ausstoß", "bool", ""],
	"StopEmitWhenFade": ["Endet beim Ausblenden", "Ausstoß", "bool", "Kein neuer Partikel, sobald die GFX ausblendet"],
	"UseNormal": ["Entlang der Oberfläche", "Ausstoß", "bool", ""],
	"PerpToNormal": ["Senkrecht dazu", "Ausstoß", "bool", ""],
	"RefModel": ["Modell", "Ausstoß", "model", "Partikel entstehen auf seiner Oberfläche"],
	"PhysDesc": ["Physik-Datei", "Ausstoß", "text", ""],

	"TTL": ["Lebensdauer", "Partikel", "s", ""],
	"ParticleWidth": ["Breite", "Partikel", "m", ""],
	"ParticleHeight": ["Höhe", "Partikel", "m", ""],
	"ParWidth": ["Breite", "Partikel", "m", ""],
	"ParHeight": ["Höhe", "Partikel", "m", ""],
	"ScaleMin": ["Größe von", "Partikel", "f", ""],
	"ScaleMax": ["Größe bis", "Partikel", "f", ""],
	"ColorMin": ["Farbe von", "Partikel", "color", ""],
	"ColorMax": ["Farbe bis", "Partikel", "color", ""],
	"IsUseHSVInterp": ["Farbe über Farbkreis", "Partikel", "bool", "Mischt über den Farbton statt direkt"],
	"RotMin": ["Drehung von", "Partikel", "rad", ""],
	"RotMax": ["Drehung bis", "Partikel", "rad", ""],
	"3DParticle": ["Liegt im Raum", "Partikel", "bool", "Aus: zeigt immer zur Kamera"],
	"Facing": ["Nach Flugrichtung", "Partikel", "bool", ""],
	"IsFaceToView": ["Zur Kamera", "Partikel", "bool", ""],
	"ScaleNoOff": ["Abstand fest", "Partikel", "bool", "Größe der GFX verschiebt die Partikel nicht"],
	"IsBind": ["An GFX gebunden", "Partikel", "bool", "Aus: bleiben in der Welt zurück"],
	"ParIniDir": ["Anfangsrichtung", "Partikel", "vec3", "Drehung in Bogenmaß"],

	"StartPos": ["Anfang", "Blitz", "vec3", ""],
	"EndPos": ["Ende", "Blitz", "vec3", ""],
	"Pos1Enable": ["Anfang vom Spiel", "Blitz", "bool", "z.B. Haken eines Modells"],
	"Pos2Enable": ["Ende vom Spiel", "Blitz", "bool", ""],
	"Segs": ["Teilstücke", "Blitz", "int", ""],
	"LightNum": ["Anzahl", "Blitz", "int", "Blitze nebeneinander"],
	"Interval": ["Neue Form alle", "Blitz", "ms", ""],
	"Alpha": [["Deckkraft Anfang", "Deckkraft Ende", "Deckkraft Mitte"], "Blitz", "f", ""],
	"Amplitude": ["Ausschlag", "Blitz", "f", "Stärke des Rauschens"],
	"WaveLen": ["Wellenlänge", "Blitz", "f", ""],
	"Persistence": ["Feinheit", "Blitz", "f", "Anteil jeder weiteren Stufe des Rauschens"],
	"OctaveNum": ["Stufen", "Blitz", "int", "Stufen des Rauschens"],
	"BufLen": ["Tabellenlänge", "Blitz", "int", "Zufallswerte des Rauschens"],
	"Normal": ["Flächenrichtung", "Blitz", "vec3", ""],
	"Filter": ["Glättung", "Blitz", "int", ""],
	"WaveMove": ["Welle wandert", "Blitz", "bool", ""],
	"WaveMoveSpeed": ["Wandert mit", "Blitz", "f", ""],
	"FixWaveLength": ["Wellenlänge fest", "Blitz", "bool", ""],
	"NumWaves": ["Wellen", "Blitz", "f", ""],
	"isappend": ["Baut sich auf", "Blitz", "bool", ""],
	"renderside": ["Zeigt Seite", "Blitz", "int", "0 = beide"],
	"istaildisappear": ["Ende verschwindet", "Blitz", "bool", ""],
	"vertslife": ["Punkt lebt", "Blitz", "ms", ""],
	"tailfadeout": ["Ende blendet aus", "Blitz", "bool", ""],

	"LightType": ["Lichtart", "Licht", "light", ""],
	"Diffuse": ["Farbe", "Licht", "color", ""],
	"Specular": ["Glanzfarbe", "Licht", "color", ""],
	"Ambient": ["Umgebungsfarbe", "Licht", "color", ""],
	"Position": ["Ort", "Licht", "vec3", ""],
	"Direction": ["Richtung", "Licht", "vec3", ""],
	"Range": ["Reichweite", "Licht", "m", ""],
	"FallOff": ["Abfall im Kegel", "Licht", "f", ""],
	"Attenuation0": ["Abschwächung fest", "Licht", "f", ""],
	"Attenuation1": ["Abschwächung mit Abstand", "Licht", "f", ""],
	"Attenuation2": ["Abschwächung mit Abstand²", "Licht", "f", ""],
	"Theta": ["Kegel innen", "Licht", "rad", ""],
	"Phi": ["Kegel außen", "Licht", "rad", ""],

	"Path": ["Klang", "Klang", "sound", "Bei mehreren wird einer gewählt"],
	"PathNum": ["Anzahl Dateien", "Klang", "int", ""],
	"SoundVer": ["Version", "Klang", "int", ""],
	"Force2D": ["Überall gleich laut", "Klang", "bool", ""],
	"IsLoop": ["Schleife", "Klang", "bool", ""],
	"Volume": ["Lautstärke", "Klang", "%", ""],
	"VolMin": ["Lautstärke von", "Klang", "%", ""],
	"VolMax": ["Lautstärke bis", "Klang", "%", ""],
	"AbsoluteVolume": ["Feste Lautstärke", "Klang", "bool", ""],
	"PitchMin": ["Tonhöhe von", "Klang", "f", "Halbtöne"],
	"PitchMax": ["Tonhöhe bis", "Klang", "f", "Halbtöne"],
	"MinDist": ["Voll hörbar bis", "Klang", "m", ""],
	"MaxDist": ["Hörbar bis", "Klang", "m", ""],
	"FixSpeed": ["Tempo fest", "Klang", "bool", ""],
	"SilentHeader": ["Stille am Anfang", "Klang", "int", ""],
	"UseCustom": ["Eigene Abstände", "Klang", "bool", ""],

	"ModelPath": ["Modell", "Modell", "model", ""],
	"ModelActName": ["Aktion", "Modell", "text", ""],
	"Loops": ["Durchläufe der Aktion", "Modell", "count", "-1 = endlos"],
	"AlphaCmp": ["Harte Kanten", "Modell", "bool", "Alpha-Test"],
	"WriteZ": ["Verdeckt anderes", "Modell", "bool", ""],
	"Use3DCam": ["3D-Kamera", "Modell", "bool", ""],
	"FacingDir": ["Nach Flugrichtung", "Modell", "bool", ""],
	"ECMPath": ["ECModel", "Modell", "ecm", ""],
	"ECMActName": ["Aktion", "Modell", "text", ""],
	"LDType": ["Lade-Art", "Modell", "int", ""],
	"UsrCmd": ["Befehl", "Modell", "text", ""],

	"GfxPath": ["Unter-GFX", "Container", "gfx", ""],
	"OutColor": ["Farbe von außen", "Container", "bool", ""],
	"LoopFlag": ["Beginnt je Durchlauf neu", "Container", "bool", ""],
	"PlaySpeed": ["Tempo", "Container", "x", ""],
	"DummyUseGScale": ["Als Vorlage mit Größe der GFX", "Container", "bool", ""],

	"wNumber": ["Punkte quer", "Gitter", "int", ""],
	"hNumber": ["Punkte hoch", "Gitter", "int", ""],
	"dwColor": ["Punktfarbe", "Gitter", "hex", ""],
	"fGridSize": ["Maschenweite", "Gitter", "m", ""],
	"fZOffset": ["Zur Kamera versetzt", "Gitter", "m", ""],
	"keyNumber": ["Formen", "Gitter", "int", "Zeitpunkte mit eigener Form"],
	"AffByScl": ["Größe wirkt", "Gitter", "bool", ""],
	"fOffsetHeight": ["Höhe über Boden", "Gitter", "m", ""],
	"AlwaysOnGround": ["Immer am Boden", "Gitter", "bool", ""],
	"": ["Punkt", "Gitter", "text", "Ort des Punkts, danach seine Stelle in der Textur"],
}
# Abweichend je Element-Art
const BY_ID = {
	"150/Width": [["Breite Anfang", "Breite Ende", "Breite Mitte"], "Blitz", "m", ""],
	"152/Width": [["Breite Anfang", "Breite Ende", "Breite Mitte"], "Blitz", "m", ""],
	"150/UseNormal": ["Feste Flächenrichtung", "Blitz", "bool", ""],
	"152/UseNormal": ["Feste Flächenrichtung", "Blitz", "bool", ""],
	"190/Height": ["Höhe", "Form", "m", ""],
	"210/RotFromView": ["Zur Kamera gedreht", "Gitter", "bool", ""],
	"211/RotFromView": ["Zur Kamera gedreht", "Gitter", "bool", ""],
	"125/Radius": ["Abstand zur Kurve", "Ausstoß", "m", ""],
}
const HEADER = {
	"MOXTVersion": ["Version", "int", "Dateiversion"],
	"DedaultScale": ["Grundgröße", "x", "Platzhalter in einer Szene behalten die Größe, mit der sie eingefügt wurden"],
	"PlaySpeed": ["Tempo", "x", ""],
	"DefaultAlpha": ["Grund-Alpha", "f", "Deckkraft der ganzen GFX"],
	"FaceToViewer": ["Zur Kamera drehen", "bool", ""],
	"ShakeCam": ["Kamera wackelt", "bool", ""],
	"IsAngelica3": ["Angelica 3", "bool", ""],
	"Raytrace": ["Bodenhöhe genau", "bool", "Sucht den Boden mit einem Strahl"],
	"FadeByDist": ["Blendet mit Abstand", "bool", ""],
	"FadeStart": ["Ausblenden ab", "m", ""],
	"FadeEnd": ["Weg ab", "m", ""],
	"Vec": [["Hülle von", "Hülle bis"], "vec3", ""],
	"UseAABB": ["Hülle benutzen", "bool", ""],
	"AccurateAABB": ["Hülle genau", "bool", ""],
	"NoChangeDir": ["Dreht nicht mit", "bool", "Übernimmt nur Ort und Größe des Trägers"],
	"2DRender": ["Über die Oberfläche", "bool", "Zeichnet ohne Tiefe auf dem Bildschirm"],
	"2DBackLayer": ["Hinter der Oberfläche", "bool", ""],
	"PhysExist": ["Mit Physik", "bool", ""],
	"ShakeDamp": ["Wackeln klingt ab", "int", ""],
	"ShakePeriod": ["Wackeln Takt", "ms", ""],
	"ShakeByDistance": ["Wackeln nach Abstand", "bool", ""],
	"ShakeCamBlur": ["Wackeln Unschärfe", "text", ""],
	"ShakeCamPixOff": ["Wackeln Versatz", "text", ""],
	"CtrlType": ["Rauschen des Wackelns", "ctrl", ""],
	"StartTime": ["Wackeln ab", "s", ""],
	"EndTime": ["Wackeln bis", "s", "-1 = bis zum Ende"],
	"Amplitude": ["Wackeln Ausschlag", "f", ""],
	"WaveLen": ["Wackeln Wellenlänge", "f", ""],
	"Persistence": ["Wackeln Feinheit", "f", ""],
	"OctaveNum": ["Wackeln Stufen", "int", ""],
	"BufLen": ["Wackeln Tabelle", "int", ""],
	"GFXELEMENTCOUNT": ["Elemente", "int", ""],
}
const KEYPOINT = {
	"InterpolateMode": ["Übergang", "interp", "Zum nächsten Keypoint"],
	"TimeSpan": ["Dauer", "kp_ms", "-1 = bleibt"],
	"Position": ["Ort", "vec3", ""],
	"Color": ["Farbe", "color", ""],
	"Scale": ["Größe", "f", ""],
	"Direction": ["Richtung", "quat", "Quaternion x, y, z, w"],
	"Rad_2D": ["Drehung der Fläche", "rad", ""],
	"CtrlMethodCount": ["CtrlTypes", "int", ""],
}
const CTRL = {
	"CtrlType": ["CtrlType", "ctrl", ""],
	"StartTime": ["Ab", "s", ""],
	"EndTime": ["Bis", "s", "-1 = bis zum Ende"],
	"Dir": ["Richtung", "vec3", ""],
	"Vel": ["Tempo", "f", ""],
	"Acc": ["Beschleunigung", "f", ""],
	"Pos": ["Punkt", "vec3", ""],
	"Axis": ["Achse", "vec3", ""],
	"ColorDelta": ["Farbe je Sekunde", "argb", "Alpha, Rot, Grün, Blau (255 = ganz)"],
	"ScaleChage": ["Größe je Sekunde", "scale3", "Änderung je Sekunde, kleinster, größter Wert"],
	"ScaleChange": ["Größe je Sekunde", "scale3", "Änderung je Sekunde, kleinster, größter Wert"],
	"BaseColor": ["Grundfarbe", "color", ""],
	"Amplitude": ["Ausschlag", "f", ""],
	"WaveLen": ["Wellenlänge", "f", ""],
	"Persistence": ["Feinheit", "f", ""],
	"OctaveNum": ["Stufen", "int", ""],
	"BufLen": ["Tabellenlänge", "int", ""],
	"Count": ["Anzahl", "int", ""],
	"Color": ["Farbe", "color", ""],
	"Scale": ["Größe", "f", ""],
	"TimeSpan": ["Dauer", "ms", "Bis zur nächsten Stufe"],
	"AlphaOnly": ["Nur Deckkraft", "bool", ""],
	"CalcDir": ["Richtung folgt Kurve", "bool", ""],
}
const NUMBERED = {"108": ["Color", "TimeSpan"], "111": ["Scale", "TimeSpan"], "110": ["Pos"]} # Werte mit Nummer: "Farbe 2"
const CTRL_UNITS = {"100/Vel": "m/s", "100/Acc": "m/s²", "101/Vel": "rad/s", "101/Acc": "rad/s", "102/Vel": "rad/s", "102/Acc": "rad/s",
	"103/Vel": "rad/s", "103/Acc": "rad/s", "104/Vel": "m/s", "104/Acc": "m/s²"}
const PS = {
	"PSConstIndex": ["Platz", "int", "Konstante c0, c1 ... des Shaders"],
	"PSConstValue": ["Wert", "vec4", ""],
	"PSLoopCount": ["Durchläufe", "count", "-1 = endlos"],
	"PSTargetCount": ["Ziele", "int", ""],
	"PSInterval": ["Erreicht nach", "ms", ""],
}


const LOCK_COUNTER = "Zähler, stimmt von selbst"
const LOCKED = {"GFXELEMENTID": "Art des Elements: dafür ein neues anlegen", "CtrlType": "Art: dafür einen neuen CtrlType anlegen",
	"MOXTVersion": "Version der Datei", "IsAngelica3": "Version der Datei", "Count": "Anzahl der Stufen: Knöpfe + und - an der Zeile", "PathNum": LOCK_COUNTER,
	"wNumber": "Aufbau des Gitters", "hNumber": "Aufbau des Gitters", "keyNumber": "Aufbau des Gitters", "GridAnimationLines": "Aufbau des Gitters",
	"PSFileVersion": "Version des PixelShaders", "SoundVer": "Aufbau der Klang-Zeilen"}
# Werte dieser Arten sind eine Auswahl
const CHOICES = {"blend": BLEND, "layer": LAYERS, "light": LIGHTS, "interp": INTERP}

static func locked(key: String, _id: int = 0) -> String:
	return LOCK_COUNTER if key in COUNTERS else LOCKED.get(key, "")

static func to_raw(f: float, old: String) -> String:
	var o = old.strip_edges()
	return str(roundi(f)) if o != "" and o.is_valid_int() else "%.6f" % f

# Farbe -> vorzeichenbehaftete Zahl 0xAARRGGBB (argb) bzw. Hex-Text (dwColor)
static func color_raw(c: Color, type: String) -> String:
	var n = (c.a8 << 24) | (c.r8 << 16) | (c.g8 << 8) | c.b8
	return "%x" % n if type == "hex" else str(n - 0x100000000 if n >= 0x80000000 else n)

static func element_name(id: int) -> String:
	return ELEMENTS.get(id, "unbekannt")

static func ctrl_name(type: int) -> String:
	return CTRLS.get(type, "unbekannt")

static func field(key: String, id: int, nth: int = 0) -> Dictionary:
	if id == 125 and KEYPOINT.has(key): # Partikel Kurve: ein Keypoint der Kurve steht mitten unter den Werten
		var kp = keypoint_field(key)
		kp["group"] = "Weitere Werte"
		return kp
	var f = BY_ID.get("%d/%s" % [id, key], FIELDS.get(key))
	if f == null:
		return {"name": key, "group": "Weitere Werte", "type": "text", "hint": "", "unknown": true}
	return {"name": _nth(f[0], nth), "group": f[1], "type": f[2], "hint": f[3]}

static func header_field(key: String, nth: int = 0) -> Dictionary:
	return _short(HEADER, key, nth)

static func keypoint_field(key: String) -> Dictionary:
	return _short(KEYPOINT, key, 0)

static func ctrl_field(key: String, type: int, nth: int) -> Dictionary:
	var d = _short(CTRL, key, 0)
	if key in NUMBERED.get(str(type), []):
		d["name"] += " %d" % (nth + 1)
	d["type"] = CTRL_UNITS.get("%d/%s" % [type, key], d["type"])
	return d

static func ps_field(key: String) -> Dictionary:
	return _short(PS, key, 0)

static func _short(table: Dictionary, key: String, nth: int) -> Dictionary:
	var f = table.get(key)
	if f == null:
		return {"name": key, "type": "text", "hint": "", "unknown": true}
	return {"name": _nth(f[0], nth), "type": f[1], "hint": f[2]}

static func _nth(n, i: int) -> String:
	return n if n is String else (n[i] if i < n.size() else "%s %d" % [n[-1], i + 1])


# ====================================================
# ANZEIGE EINES WERTS
# ====================================================
static func show(type: String, raw: String) -> Dictionary:
	var v = raw.strip_edges()
	var out = {"text": v, "color": null}
	match type:
		"bool": out["text"] = "ja" if v.to_int() != 0 or v.to_lower() == "true" else "nein"
		"int", "text": pass
		"f": out["text"] = num(v.to_float())
		"x": out["text"] = num(v.to_float()) + " x"
		"%": out["text"] = num(v.to_float()) + " %"
		"f/s": out["text"] = num(v.to_float()) + " je s"
		"m", "m/s", "m/s²", "s": out["text"] = "Ende" if type == "s" and v.to_float() < 0.0 else num(v.to_float()) + " " + type
		"ms": out["text"] = num(v.to_float()) + " ms"
		"kp_ms": out["text"] = "bleibt" if v.to_float() == -1.0 else num(v.to_float()) + " ms"
		"rad": out["text"] = num(rad_to_deg(v.to_float()), 1) + "°"
		"rad/s": out["text"] = num(rad_to_deg(v.to_float()), 1) + "° je s"
		"count": out["text"] = "endlos" if v.to_float() < 0.0 else num(v.to_float())
		"color": out["color"] = argb(v)
		"hex": out["color"] = Color.hex(((v.hex_to_int() & 0xffffff) << 8) | ((v.hex_to_int() >> 24) & 0xff))
		"blend": out["text"] = "%s (%s)" % [BLEND.get(v.to_int(), "?"), v]
		"layer": out["text"] = LAYERS.get(v.to_int(), v)
		"light": out["text"] = LIGHTS.get(v.to_int(), v)
		"interp": out["text"] = INTERP.get(v.to_int(), v)
		"ctrl": out["text"] = "%s %s" % [v, ctrl_name(v.to_int())]
		"vec3", "vec4", "quat", "scale3", "argb":
			var parts = PackedStringArray()
			for p in v.split(","):
				parts.append(num(p.to_float()))
			out["text"] = " / ".join(parts)
		"tex", "gfx", "model", "sound", "ecm":
			out["text"] = v.replace("\\", "/").get_file() if v != "" else "-"
	if out["color"] != null:
		var c: Color = out["color"]
		out["text"] = "%d %d %d, %d %%" % [c.r8, c.g8, c.b8, roundi(c.a * 100.0)]
	return out

# Farbe als vorzeichenbehaftete Zahl 0xAARRGGBB
static func argb(v: String) -> Color:
	var n = v.to_int() & 0xffffffff
	return Color(((n >> 16) & 255) / 255.0, ((n >> 8) & 255) / 255.0, (n & 255) / 255.0, ((n >> 24) & 255) / 255.0)

# 0.500000 -> "0,5", 2 -> "2"; höchstens digits Stellen
static func num(f: float, digits: int = 4) -> String:
	if absf(f) >= 1.0e15 or is_nan(f):
		return str(f)
	var s = String.num(f, digits)
	if "." in s:
		s = s.rstrip("0").trim_suffix(".")
	return ("0" if s == "-0" else s).replace(".", ",")

# "Additiv" usw. aus SrcBlend / DestBlend
static func blend_name(src: String, dst: String) -> String:
	return BLEND_PAIR.get("%d/%d" % [src.to_int(), dst.to_int()], "%s / %s" % [src, dst])
