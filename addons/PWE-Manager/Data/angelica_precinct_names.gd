@tool
extends RefCounted

# ERZEUGT von tools/area_names/area_names.py aus area_names.tsv - nicht von Hand ändern (Tabelle bearbeiten, neu erzeugen).
# Gebietsnamen der precinct.clt (deutsch) je Sprache: Name in der Datei -> {Sprache: Name}; fehlt die Sprache, bleibt der
# Name. Kommentar = Herkunft des englischen Namens (Daten: parallele Spieltexte / Entdeckungskarte, Text: im englischen
# Text gefunden, eigene: eigene Übersetzung). BY_ID: Einträge, die an einem Ort anders heißen
# ("Map/ID/Name"; IDs allein sind je Map nicht eindeutig).
const NAMES = {
	"Unbekanntes Gebiet": {"Eng": "Unknown Area", "Franz": "Région inconnue"}, # Daten
	"Niemandslandwald": {"Eng": "No Man's Land Forest", "Franz": "Forêt de Terre déserte"}, # eigene
	"Siegelschrein": {"Eng": "Shrine of Seals", "Franz": "Sanctuaire de Sceau"}, # eigene
	"Niemandsland": {"Eng": "No Man's Land", "Franz": "Terre déserte"}, # eigene
	"Verlassener Markt": {"Eng": "Abandoned Market", "Franz": "Marché abandonné"}, # eigene
	"Teufelsflüstertempel": {"Eng": "Temple of Demonic Whispers", "Franz": "Temple du Murmure démoniaque"}, # eigene
	"Löwenherz-Lager III": {"Eng": "Senior Lionheart Camp", "Franz": "Camp d'Entraînement Cœur-Vaillant avancé"}, # Daten
	"Kalaires-Ebene": {"Eng": "Kalaires Plain", "Franz": "Plaine Kalaires"}, # Daten
	"Stadt der Abendröte": {"Eng": "Twilight Town", "Franz": "Aube"}, # Daten
	"Farm zum Heulenden Wind": {"Eng": "Windcry Farm", "Franz": "Ferme Hurlevent"}, # Daten
	"Ruinen des Ruhms": {"Eng": "Ruins of Glory", "Franz": "Ruines Glor."}, # Daten
	"Bau der Augenlosen": {"Eng": "Den of the Eyeless", "Franz": "Antre des Aveugles"}, # Text
	"Berg der Abendsonne": {"Eng": "Sundown Heights", "Franz": "Mont Crépuscule"}, # Daten
	"Ruinen des Rosenschlosses": {"Eng": "Rose Castle Ruins", "Franz": "Ruine du Château Rose"}, # Daten
	"Fort Rotulor": {"Eng": "Fort Rotulor", "Franz": "Fort Rotulor"}, # Daten
	"Staubiges Wildland": {"Eng": "Unplowed Grounds", "Franz": "Terres Friche"}, # Daten
	"Port Kalaires": {"Eng": "Freedom Harbor", "Franz": "Port Liberté"}, # Daten
	"Knochenspeerlager": {"Eng": "Bonespear Encampment", "Franz": "Camp. Oslance"}, # Daten
	"Vierwinde-Kloster": {"Eng": "Windward Cloister", "Franz": "Cloître Venteux"}, # Daten
	"Villa Chiffon": {"Eng": "Chiffon Villa", "Franz": "Manoir Tulle"}, # Daten
	"Kloster Ewigleben": {"Eng": "Lifestream Monastery", "Franz": "Monastère"}, # Daten
	"See der Vergebung": {"Eng": "Lake of Clemency", "Franz": "Lac Clément"}, # Daten
	"Friedhof der Dämmerung": {"Eng": "Eventide Cemetery", "Franz": "Cimetière du Couchant"}, # Daten
	"Blutklauenlager": {"Eng": "Bloodclaw Encampment", "Franz": "Camp. Griffesa."}, # Daten
	"Grabknochenpfad": {"Eng": "Path of Buried Bones", "Franz": "Sent. Ossuaire"}, # Daten
	"Eisenklauenwald": {"Eng": "Ironclaw Wood", "Franz": "Bois Griffefer"}, # Daten
	"Flüstertal": {"Eng": "Valley of Whispers", "Franz": "Vallée Murmures"}, # Daten
	"Goldgräberebene": {"Eng": "Fossicker's Plain", "Franz": "Pl. Fossicker"}, # Daten
	"Henrics Taverne": {"Eng": "Charlie's Tavern", "Franz": "Taverne de Charlie"}, # Text
	"Himmelsbasar": {"Eng": "Libra Bazaar", "Franz": "Bazar Libra"}, # eigene
	"Stadtmarkt": {"Eng": "City Square", "Franz": "Place Centrale"}, # Text
	"Passage von Khoawai": {"Eng": "Khoaway Passage", "Franz": "Passage Khoaway"}, # eigene
	"Festung Löwenherz": {"Eng": "Lionheart Fortress", "Franz": "Forteresse Cœur-Vaillant"}, # Text
	"Magischer Springbrunnen": {"Eng": "Magic Fountain", "Franz": "Fontaine Magique"}, # Daten
	"Handwerkerei": {"Eng": "Craftsman Fair", "Franz": "Foire des artisans"}, # Text
	"Blütenallee": {"Eng": "Blossom Boulevard", "Franz": "Boulevard Fleuri"}, # Text
	"Neuntes Viertel ": {"Eng": "Ninth District", "Franz": "9ème District"}, # Text
	"Schwimmender Garten": {"Eng": "Floating Garden", "Franz": "Jardin Flottant"}, # Daten
	"Freiheitsquai": {"Eng": "Freedom Quay", "Franz": "Quai de la Liberté"}, # eigene
	"Alameda Park": {"Eng": "Alameda Park", "Franz": "Parc Alameda"}, # Text
	"Angeal-Kathedrale": {"Eng": "Angeal Temple", "Franz": "Temple Angeal"}, # Daten
	"Ahnenbibliothek": {"Eng": "Dawning Hope Library", "Franz": "Lueur d'espoir"}, # Daten
	"Morgenregeninsel": {"Eng": "Rainbow Island", "Franz": "Île Arc-en-ciel"}, # Daten
	"Götterschlag": {"Eng": "Goddess' Hand", "Franz": "Main Déesse"}, # Daten
	"Ozean der Hoffnung": {"Eng": "Ocean of Hope", "Franz": "Océan d'espoir"}, # Daten
	"Das Sanktuarium": {"Eng": "The Sanctuary", "Franz": "Sanctuaire"}, # Daten
	"Höhlenuniversum": {"Eng": "Cragga Cavern", "Franz": "Grotte Cragga"}, # Daten
	"Steinige Passage": {"Eng": "Stony Passage", "Franz": "Passage Roc."}, # Daten
	"Mondscheinsee": {"Eng": "Moonlight Lake", "Franz": "Lac Sélénite"}, # eigene
	"Dorf Oslok": {"Eng": "Osloh Village", "Franz": "Osloh"}, # Daten
	"Elfenaltar": {"Eng": "Elven Altar", "Franz": "Autel Elfique"}, # Daten
	"Weg des Schlachtfeuers": {"Eng": "War Cry Passage", "Franz": "Passage Embuscade"}, # Daten
	"Verbranntes Schlachtfeld": {"Eng": "Scorched Battlefield", "Franz": "Plaine Ravagée"}, # Daten
	"Wald der Traurigkeit": {"Eng": "Sorrow Jungle", "Franz": "Jungle Lugubre"}, # Daten
	"Großer Urgraben": {"Eng": "Grand Rift", "Franz": "Grande Faille"}, # Daten
	"Westufer": {"Eng": "West Edge Shore", "Franz": "Rivage Occid."}, # Daten
	"Morgental": {"Eng": "Dusk Town", "Franz": "Sorgue"}, # Daten
	"Burg Morgental": {"Eng": "Twilight Castle", "Franz": "Château Sorgue"}, # Daten
	"Friedhof der Unvergessenen": {"Eng": "Cemetery of the Unforgotten", "Franz": "Cim. Crépuscule"}, # eigene
	"Das Ruinendorf": {"Eng": "Hamlet Ruins", "Franz": "Ruines Coteau"}, # Daten
	"Hängende Felder": {"Eng": "Hillside Fields", "Franz": "Champs Coteau"}, # eigene
	"Bastardsee": {"Eng": "Beastmir Lake", "Franz": "Lac bestial"}, # Daten
	"Wolfenbissgebirge": {"Eng": "Wolvenbite Mountain", "Franz": "Mont Lupus"}, # Daten
	"Leuchtspuren": {"Eng": "Luminous Mark", "Franz": "Stigmate Lumineux"}, # Daten
	"Weg der Abendsonne": {"Eng": "Sundown Road", "Franz": "Route Couchant"}, # Daten
	"Terrasse der Weitsicht": {"Eng": "Overlook Terrace", "Franz": "Parvis"}, # eigene
	"Äußere Ahnenkatakomben": {"Eng": "Outer Ancestral Catacomb", "Franz": "Catacombes Antiques - Extérieur"}, # Daten
	"Katakomben-Zugang": {"Eng": "Catacomb Doorway", "Franz": "Catacombes"}, # Daten
	"Giftsporensümpfe": {"Eng": "Toxic Spore Marshes", "Franz": "Marais sporeux"}, # eigene
	"Sitz des Jahrtausendschlafs": {"Eng": "Seat of Slumber", "Franz": "Trône léthargique"}, # Daten
	"Krächzender Wald": {"Eng": "Screeching Woods", "Franz": "Bois Hantés"}, # Daten
	"Knochenhöhle": {"Eng": "Lair of Bones", "Franz": "Repaire d'os"}, # Daten
	"Saphirherz": {"Eng": "Sapphire Heart", "Franz": "QG de guilde"}, # eigene
	"s17": {"Eng": "s17", "Franz": "s17"}, # Daten
	"Morgengrauen": {"Eng": "LCS Daybreaker", "Franz": "LCS Point du jour"}, # Text
	"Gildenbasis": {"Eng": "Guild Base", "Franz": "QG de guilde"}, # Daten
	"Basisfahrer": {"Eng": "Base Driver", "Franz": "Conducteur de base"}, # eigene
	"Schneeschmiede-Arena": {"Eng": "Snowforge Arena", "Franz": "Arène Polaire"}, # Daten
	"Steinflüstergarten": {"Eng": "Stonewhisper Garden", "Franz": "Jardin Bruissant"}, # Daten
	"Blutbad-Käfig": {"Eng": "Bloodrose Cage", "Franz": "Arène Sanglante"}, # Daten
	"Arena": {"Eng": "Arena", "Franz": "Arène"}, # Daten
	"Düsterwald": {"Eng": "Gloomy Forest", "Franz": "Forêt Sinistre"}, # Daten
	"Friedstadt": {"Eng": "Windless Town", "Franz": "Ville Abritée"}, # Daten
	"Garten der Stille": {"Eng": "Tranquil Garden", "Franz": "Jardin Serein"}, # Daten
	"Blühendes Ackerland": {"Eng": "Floren Farmland", "Franz": "Domaine Floren"}, # Daten
	"Land der Plünderer": {"Eng": "Land of Scavengers", "Franz": "Terres des Récupérateurs"}, # Daten
	"Nebelwildnis": {"Eng": "Hazed Wilderness", "Franz": "Étendue Brum."}, # Daten
	"Schicksalsturm": {"Eng": "Tower of Fate", "Franz": "Tour du Destin"}, # Daten
	"Heilige Iruli": {"Eng": "Saint Iruli", "Franz": "Iruli la Sainte"}, # eigene
	"Düsterwald (Cross-Server)": {"Eng": "Gloomy Forest (Cross-server)", "Franz": "Forêt Sinistre (interserveur)"}, # eigene
	"Mondwald (Cross-Server)": {"Eng": "Lunagrant Woods (Cross-server)", "Franz": "Forêt Lunaire (interserveur)"}, # Daten
	"Terrasse der Inspiration (Cross-Server)": {"Eng": "Hazed Wilderness (Cross-server)", "Franz": "Étendue Brumeuse (interserveur)"}, # eigene
	"Mondwald": {"Eng": "Lunagrant Woods", "Franz": "Forêt Lunaire"}, # Daten
	"Kap Archibald": {"Eng": "Archipelago", "Franz": "Archipel"}, # Daten
	"Himmelsfeste": {"Eng": "Welkin Castle", "Franz": "Château Welkin"}, # Daten
	"Sonnenküste": {"Eng": "Sunshine Shore", "Franz": "Ricon"}, # Daten
	"Gipfel der Einäugigen ": {"Eng": "Beholder's Peak", "Franz": "Pic du guetteur"}, # Daten
	"Karvana-Allee": {"Eng": "Karvana Avenue", "Franz": "Tieru"}, # Daten
	"Ring der Feen": {"Eng": "Ring of Fairies", "Franz": "Cercle des Fées"}, # Daten
	"Seeblickklippe": {"Eng": "Oceanview Cliff", "Franz": "Mars Golin"}, # Daten
	"Goldflusshöhle": {"Eng": "Goldsmelt Cave", "Franz": "Grotte Fondeur"}, # Daten
	"Lucsend": {"Eng": "Lucsend", "Franz": "Lucsend"}, # eigene
	"Schildkröten": {"Eng": "Turtles", "Franz": "Tortues"}, # Daten
	"Gipfel der Einäugigen": {"Eng": "Beholder's Peak", "Franz": "Pic du guetteur"}, # Daten
	"Pfad der Erleuchtung": {"Eng": "Path of Enlightenment", "Franz": "Sentier du Grimpeur"}, # eigene
	"Illyfue-Platz": {"Eng": "Illyfue Square", "Franz": "Place Illyfue"}, # eigene
	"Chorkapelle": {"Eng": "Choir Chapel", "Franz": "Chapelle du Chœur"}, # eigene
	"Wolkengarten": {"Eng": "Cloud Garden", "Franz": "Jardin Néphélien"}, # eigene
	"Nebelwildnis ": {"Eng": "Hazed Wilderness", "Franz": "Étendue Brume"}, # Daten
	"Gipfel d. Verd.": {"Eng": "Peak of Damnation", "Franz": "Pic des Damnés"}, # Daten
	"T. der Hoffnung": {"Eng": "Valley of Hope", "Franz": "Cookaprios"}, # Daten
	"Schleierhalle": {"Eng": "Hall of Mist", "Franz": "Vallée Espoir"}, # Daten
	"Zündholzlager": {"Eng": "Kindling Encampment", "Franz": "Camp Pt bois"}, # Daten
	"Prausius": {"Eng": "Prausius", "Franz": "Prausius"}, # eigene
	"Afaesia-Tempel": {"Eng": "Afaesia Temple", "Franz": "Temple Afaésia"}, # Daten
	"Quell der Liebe": {"Eng": "Spring of Love", "Franz": "Source Amour"}, # Daten
	"Henies": {"Eng": "Henies", "Franz": "Hénies"}, # eigene
	"Der Heilige Baum": {"Eng": "The Sacred Tree", "Franz": "Arbre Sacré"}, # Daten
	"Manege der Seelen": {"Eng": "Arena of Souls", "Franz": "Arène des âmes"}, # Daten
	"Geist des Mammutwalds": {"Eng": "Spirit of Great Trees", "Franz": "Arbres Géants"}, # Daten
	"Dornenlager": {"Eng": "Bramble Camp", "Franz": "Camp Bramble"}, # Daten
	"Ruinen von Emyr'liel ": {"Eng": "Emyr'liel Ruins", "Franz": "Naturaliste"}, # Daten
	"Land des Verg.": {"Eng": "Land of Oblivion", "Franz": "Néant"}, # Daten
	"Mammutwald": {"Eng": "Great Trees", "Franz": "Arbres Géants"}, # eigene
	"Prüfungsgebiet": {"Eng": "Test Area", "Franz": "Zone de test"}, # Daten
	"Straffreie PvP-Zone": {"Eng": "Penalty-free PvP Zone", "Franz": "Pénalité PvP-Zone Libre"}, # eigene
	"Werwolfgebiet": {"Eng": "Werewolf Zone", "Franz": "Zone Loup-garou"}, # eigene
	"Oeste": {"Eng": "Oeste", "Franz": "Oeste"}, # Daten
	"Abwasserkanal-Kerker": {"Eng": "Sewer Prison", "Franz": "Prison d'égout"}, # eigene
	"Herausforderung des Sturms": {"Eng": "Gauntlet of Storms", "Franz": "Défi des Tempêtes"}, # Daten
	"Herausforderung des Sturms-Start": {"Eng": "Gauntlet of Storms Start", "Franz": "Début Défi des Tempêtes"}, # eigene
	"Herausforderung Raum I": {"Eng": "Gauntlet Room I", "Franz": "Première pièce Défi"}, # eigene
	"Herausforderung Raum II": {"Eng": "Gauntlet Room II", "Franz": "Deuxième pièce Défi"}, # eigene
	"Herausforderung Raum III": {"Eng": "Gauntlet Room III", "Franz": "Troisième pièce Défi"}, # eigene
	"Herausforderung Raum IV": {"Eng": "Gauntlet Room IV", "Franz": "Quatrième pièce Défi"}, # eigene
	"Herausforderung Raum V": {"Eng": "Gauntlet Room V", "Franz": "Cinquième pièce Défi"}, # eigene
	"Herausforderung Raum VI": {"Eng": "Gauntlet Room VI", "Franz": "Sixième pièce Défi"}, # eigene
	"Herausforderung Raum VII": {"Eng": "Gauntlet Room VII", "Franz": "Septième pièce Défi"}, # eigene
	"Höllentor I": {"Eng": "Hell Rift I", "Franz": "Portes Enfer 1"}, # Text
	"Höllentor II": {"Eng": "Hell Rift II", "Franz": "Portes Enfer 2"}, # Text
	"Abenteuerinsel": {"Eng": "Nightmare Adventure Island", "Franz": "Île Romantique"}, # Daten
	"Abenteuertempel": {"Eng": "Temple of Adventure", "Franz": "Temple de l'Aventure"}, # eigene
	"Schiff 'Regenbogen'": {"Eng": "SS Rainbow", "Franz": "Arc-en-ciel SS"}, # eigene
	"Grashütte (Fliegen unmöglich)": {"Eng": "Grass Hut (No Flying)", "Franz": "Chalet fou (Vol impossible)"}, # eigene
	"Trestle-Brücke (Fliegen unmöglich)": {"Eng": "Trestle Bridge (No Flying)", "Franz": "Pont de test(Vol impossible)"}, # eigene
	"Luftiges Tal": {"Eng": "Breeze Valley", "Franz": "Terrain d'entraînement"}, # Daten
	"Farm": {"Eng": "Farm", "Franz": "Ferme"}, # eigene
	"Mysteriöser Wald": {"Eng": "Mysterious Woods", "Franz": "Bois mystérieux"}, # eigene
	"Löwenherz-Lager": {"Eng": "Lionheart Camp", "Franz": "Camp Cœur-Vaillant"}, # eigene
	"Blutkreis-Landsitz": {"Eng": "Blood Circle Manor", "Franz": "Manoir Sanguin"}, # eigene
	"Die Jagdgründe": {"Eng": "The Hunting Grounds", "Franz": "Terrain de chasse"}, # Text
	"Mittleres Löwenherz-Lager": {"Eng": "Intermediate Lionheart Camp", "Franz": "Camp d'Entraînement Cœur-Vaillant moyen"}, # eigene
	"Prüfungsgebietsspiegel": {"Eng": "Training Grounds Mirror", "Franz": "Miroir du Terrain d'entraînement"}, # Daten
	"Leere des Desasters": {"Eng": "Aeon Spire", "Franz": "Cime d'Aeon"}, # Daten
	"Mord-Tempel": {"Eng": "Temple of Massacre", "Franz": "Temple du Massacre"}, # eigene
	"Kriegs-Tempel": {"Eng": "Temple of War", "Franz": "Temple de la Guerre"}, # eigene
	"Plagen-Tempel": {"Eng": "Temple of Plague", "Franz": "Temple de la Peste"}, # eigene
	"Desolations-Tempel": {"Eng": "Temple of Desolation", "Franz": "Temple de Désolation"}, # eigene
	"Desaster-Tempel": {"Eng": "Temple of Disaster", "Franz": "Temple du Désastre"}, # Daten
	"Desaster-Schwebende Insel": {"Eng": "Disaster Floating Island", "Franz": "Désastre Île flottante"}, # eigene
	"Triumphsteppe": {"Eng": "Triumph Plain", "Franz": "Aepelio"}, # Daten
	"Walnuss-Hügel": {"Eng": "Walnut Hill", "Franz": "Mines abandonnées"}, # eigene
	"Rotstein-Berg": {"Eng": "Empyrean Basin", "Franz": "Bassin empyréen"}, # Daten
	"Dunkle Höhle": {"Eng": "Dark Hollow", "Franz": "Sombrecreux"}, # Daten
	"Goldtausch": {"Eng": "Black Gold Exchange", "Franz": "Échange d'Or"}, # Daten
	"Windflüster-Wald": {"Eng": "Windwhisper Woods", "Franz": "Forêt Murmure éolien"}, # eigene
	"Magisches Ödland": {"Eng": "Crystal Valley", "Franz": "Lande Magique"}, # Text
	"Magische Stadtruinen": {"Eng": "Dilapidated Ruins", "Franz": "Ruines de la Cité Magique"}, # Text
	"Land des Chaos'": {"Eng": "Plains of Desolation", "Franz": "Terre du Chaos"}, # Daten
	"Schwarze Zwergenmine": {"Eng": "Dark Dwarven Mines", "Franz": "Fora. Nain Noir"}, # Daten
	"Kristallbucht-Tal": {"Eng": "Crystal Rift", "Franz": "Faille de cristal"}, # Daten
	"Löwenherz-Ritterlager": {"Eng": "Lionheart Knights' Camp", "Franz": "Fort. Cœur-Vaillant"}, # eigene
	"Trauerberg": {"Eng": "Mount of Mourning", "Franz": "Montagne du Deuil"}, # eigene
	"Asche-Wald": {"Eng": "Ash Forest", "Franz": "Forêt de Cendre"}, # Daten
	"Dämmerungszitadelle": {"Eng": "Nightfall Citadel", "Franz": "Citadelle Crépuscule"}, # Daten
	"Aepelio-Palast": {"Eng": "Aepelio Palace", "Franz": "Palais Aepelio"}, # eigene
	"Ewiger Platz": {"Eng": "Eternal Square", "Franz": "Place Éternité"}, # eigene
	"Dämmerungshalle": {"Eng": "Nightfall Hall", "Franz": "Hall Crépuscule"}, # eigene
	"Zwielichtplatz": {"Eng": "Twilight Square", "Franz": "Place du crépuscule"}, # Text
	"Tempel des Glaubens": {"Eng": "Temple of Faith", "Franz": "Temple de la Foi"}, # Text
	"Halle des Ruhms": {"Eng": "Hall of Glory", "Franz": "Hall de Gloire"}, # Text
	"Merkura-Union": {"Eng": "Mercury Union", "Franz": "Union Mercure"}, # Text
	"Allianz-Gebiet": {"Eng": "Union Zone", "Franz": "Zone Alliance"}, # eigene
	"Galaxienoper": {"Eng": "Galaxy Opera", "Franz": "Opéra Galaxie"}, # eigene
	"Militär-Gebiet": {"Eng": "Military Zone", "Franz": "Zone militaire"}, # eigene
	"Rosemason": {"Eng": "Rosemason Hall", "Franz": "Taillerose"}, # Daten
	"Magie-Akademie": {"Eng": "Magic Academy", "Franz": "Académie de Magie"}, # Text
	"Monument des Dämmerungskrieges": {"Eng": "War Monument", "Franz": "Monument aux Morts"}, # eigene
	"Altstadt": {"Eng": "Old Town", "Franz": "Vieille ville"}, # Text
	"Akademieviertel ": {"Eng": "Academic District", "Franz": "Labo de science"}, # Text
	"Dorf Cadente": {"Eng": "Overlook Village", "Franz": "Village Dominant"}, # Text
	"Allianzplatz": {"Eng": "Union Plaza", "Franz": "Place Alliance"}, # Text
	"Entscheidungst.": {"Eng": "Judgment's Threshold", "Franz": "Porte Jugement"}, # Daten
	"Herbst-Landgut": {"Eng": "Autumn Manor", "Franz": "Manoir automnal"}, # Daten
	"Burg Geistzahn": {"Eng": "Castle of Ghostfang", "Franz": "Château Griffantôme"}, # Daten
	"Holzfällerlager": {"Eng": "Logger's Retreat", "Franz": "Camp d'Abattage de la Forêt"}, # Daten
	"Rote Villa": {"Eng": "Chamber of Embrace", "Franz": "Villa Pourpre"}, # Daten
	"Leere-Schlachtfeld": {"Eng": "Aeon Spire Battlefield", "Franz": "Champ de bataille de la Cime d'Aeon"}, # eigene
	"Nr. 1 Mine (Automatisch)": {"Eng": "Mine No. 1 (Automatic)", "Franz": "Mine n° 1 (Auto)"}, # eigene
	"Nr. 2 Mine (Automatisch)": {"Eng": "Mine No. 2 (Automatic)", "Franz": "Mine n° 2 (Auto)"}, # eigene
	"Nr. 3 Mine (Automatisch)": {"Eng": "Mine No. 3 (Automatic)", "Franz": "Mine n° 3 (Auto)"}, # eigene
	"Nördliche Raffinerie (Manuell)": {"Eng": "North Refinery (Manual)", "Franz": "Raffinerie Nord (Manuel)"}, # eigene
	"Südliche Raffinerie (Manuell)": {"Eng": "South Refinery (Manual)", "Franz": "Raffinerie Sud (Manuel)"}, # eigene
	"Rote Flaggschiff-Basis": {"Eng": "Red Flagship Base", "Franz": "Base du navire Rouge"}, # eigene
	"Blaue Flaggschiff-Basis": {"Eng": "Blue Flagship Base", "Franz": "Base du navire Bleu"}, # eigene
	"Alte Mine": {"Eng": "Old Mine", "Franz": "Ancienne carrière"}, # eigene
	"Pfad zur Hölle": {"Eng": "Hell Road", "Franz": "Route Enfers"}, # Daten
	"Zone des Todesfeuers": {"Eng": "Deathfire Zone", "Franz": "Zone de Feu"}, # eigene
	"Tal der Pestilenz": {"Eng": "Valley of Pestilence", "Franz": "Vallée du Fléau"}, # eigene
	"Albtraum-Käfig": {"Eng": "Nightmare Cage", "Franz": "Prison du Cauchemar"}, # eigene
	"Höllentor": {"Eng": "Hell Rift", "Franz": "Portail infernal"}, # Text
	"Knochenbiss-Höhle": {"Eng": "Bonebite Cave", "Franz": "Caverne aux Lambeaux"}, # eigene
	"Gespenster-Pfad": {"Eng": "Ghost Path", "Franz": "Chemin Sombre-ame"}, # eigene
	"Phantom-Garten": {"Eng": "Phantom Garden", "Franz": "Massif Spectrale"}, # eigene
	"Höhle Todesstill": {"Eng": "Deathstill Cave", "Franz": "Caverne Tranquille"}, # eigene
	"Giftaugen": {"Eng": "Poison Eyes", "Franz": "Œil du Démon"}, # eigene
	"Eingang der Hölle": {"Eng": "Hell's Entrance", "Franz": "Entrée des Enfers"}, # eigene
	"Trauerwind-Überreste": {"Eng": "Sorrowwind Remains", "Franz": "Ruines du Chagrin"}, # eigene
	"Acheron": {"Eng": "Styx Ruins", "Franz": "Ruines du Styx"}, # eigene
	"Manjusaka-Wald": {"Eng": "Manjusaka Forest", "Franz": "Mur de Fleurs Océanique"}, # eigene
	"Dämonengreif": {"Eng": "Demon's Grasp", "Franz": "Main du Démon"}, # eigene
	"Wald Todesgeheul": {"Eng": "Deathhowl Forest", "Franz": "Forêt Acharnée"}, # eigene
	"Karminrote Reliquien": {"Eng": "Crimson Relics", "Franz": "Ruines Diaboliques"}, # eigene
	"Omenwald": {"Eng": "Omen Woods", "Franz": "Bois Décomposé"}, # eigene
	"Kummermauer": {"Eng": "Wall of Sorrow", "Franz": "Mur des Lamentations"}, # eigene
	"Meer der Vergänglichkeit": {"Eng": "Sea of Oblivion", "Franz": "Mer du Néant"}, # Daten
	"Oase der Reinheit": {"Eng": "Immaculate Oasis", "Franz": "Oasis Immaculée"}, # Daten
	"Dorf Pierowat": {"Eng": "Pyrowrath Village", "Franz": "Vill. Pyrowrath"}, # Daten
	"Stadt des Vergessens": {"Eng": "City of Oblivion", "Franz": "Cité du Néant"}, # Daten
	"Eisenbart-Bergspitze": {"Eng": "Ironbeard Peak", "Franz": "Pic Barbu"}, # eigene
	"Nomadenruinen": {"Eng": "Desert Tribe Ruins", "Franz": "Ruines Désert"}, # Daten
	"Halbmondtümpel": {"Eng": "Crescent Pond", "Franz": "Mare du Croissant"}, # Text
	"Echowüste": {"Eng": "Desert of Echoes", "Franz": "Désert d'Écho"}, # Daten
	"Stadt der Vergänglichkeit": {"Eng": "City of Oblivion", "Franz": "Cité du néant"}, # Daten
	"Meer der Vergänglichkeit (Cross-Server)": {"Eng": "Sea of Oblivion (Cross-server)", "Franz": "Mer du Néant (interserveur)"}, # eigene
	"Al Khalib": {"Eng": "Towerpush Town", "Franz": "Barkhane"}, # Daten
	"Alter Wassert.": {"Eng": "Water Observatory", "Franz": "Observatoire"}, # Daten
	"Papyruspresse": {"Eng": "Papyrus Quarry", "Franz": "Carrière Papyrus"}, # Daten
	"Steinbruch": {"Eng": "Boolta's Stone Factory", "Franz": "Carrière Boolta"}, # Daten
	"Ehrengrab": {"Eng": "Tomb of Glory", "Franz": "Tombe d'Honneur"}, # Daten
	"Fluss Issih": {"Eng": "River Issih", "Franz": "Rivière Issih"}, # Daten
	" ": {"Eng": " "}, # eigene
	"Meer der Vergäng. (Cross-Server)": {"Eng": "Sea of Oblivion (Cross-server)", "Franz": "Mer du Néant (interserveur)"}, # eigene
	"Teich der Tränen": {"Eng": "Pond of Tears", "Franz": "Étang du Chagrin"}, # Daten
	"Nomadensiedlung": {"Eng": "Rubble Camp", "Franz": "Camp Éboulis"}, # Daten
	"Lebensbrunnen": {"Eng": "Well of Life", "Franz": "Puits de vie"}, # Daten
	"Land der Ruhe": {"Eng": "Land of Rest", "Franz": "Terres du Repos"}, # Daten
	"Höhle der Ill.": {"Eng": "Darklight Cavern", "Franz": "G. Sombre Lueur"}, # Daten
	"Vidas Träne": {"Eng": "Vyda's Tear", "Franz": "Larme de Vida"}, # Daten
	"Kaisertal": {"Eng": "Emperor's Canyon", "Franz": "Canyon Empereur"}, # Daten
	"Steinlager": {"Eng": "Stone Depot", "Franz": "Entrepôt des carrières"}, # Daten
	"Vergessenes Grab": {"Eng": "Forgotten Tomb", "Franz": "Tombe Perdue"}, # Daten
	"Seidentalufer": {"Eng": "Riverbank Beach", "Franz": "Plage Fluviale"}, # Daten
	"Windplateau": {"Eng": "Deflated Ridge", "Franz": "Corn. Venteuse"}, # Daten
	"Narbe des Glaubens": {"Eng": "Scar of Faith", "Franz": "Stigmate"}, # Daten
	"Taleingänge": {"Eng": "Valley Gateways", "Franz": "Portes de la Vallée"}, # Daten
	"Kloster des Orakels": {"Eng": "Cloister of Oracle", "Franz": "Cloître de l'Oracle"}, # Daten
	"Platz d. Gebete": {"Eng": "Square of Prayers", "Franz": "Place de prière"}, # Daten
	"Desollarius-Schrein": {"Eng": "Desollar Shrine", "Franz": "Autel Desollar"}, # Daten
	"Frostwindtal": {"Eng": "Frostgale Fjord", "Franz": "Vallée des Frimas"}, # Daten
	"Rote Basis": {"Eng": "Red Base", "Franz": "Fort Rouge"}, # eigene
	"Blaue Basis": {"Eng": "Blue Base", "Franz": "Fort Bleu"}, # eigene
	"Sägewerk": {"Eng": "Sawmill", "Franz": "la Scierie"}, # eigene
	"Dock": {"Eng": "Dock", "Franz": "le Quai"}, # eigene
	"Seealtar": {"Eng": "Lake Altar", "Franz": "l'Autel du lac"}, # eigene
	"Jagdhütte": {"Eng": "Hunting Lodge", "Franz": "la Hutte du chasseur"}, # eigene
	"Tal des Mondes": {"Eng": "Eclipse Hollow", "Franz": "Val Éclipse"}, # Daten
	"Ahnenportal": {"Eng": "Ancient Gate", "Franz": "Ancien Portail"}, # Daten
	"Ratskammer": {"Eng": "Council Chamber", "Franz": "Chambre du Conseil"}, # Daten
	"Muya": {"Eng": "Muya", "Franz": "Muya"}, # eigene
	"Grab des Werwolf-Gottes": {"Eng": "Faylune's Tomb", "Franz": "Catacombe primaire"}, # Daten
	"Mana-Adern": {"Eng": "Mana Veins", "Franz": "Veines magiques"}, # Daten
	"Dämmerungsaltar": {"Eng": "Nightfall Altar", "Franz": "Autel du Couchant"}, # Daten
	"Schwarze Tiden": {"Eng": "The Blacktides", "Franz": "Marées Noires"}, # Daten
	"Der Dunkelmond-Wald": {"Eng": "Darkmoon Jungle", "Franz": "Jungle Lune noire"}, # Daten
	"Antike Arena": {"Eng": "Ancient Arena", "Franz": "Arène antique"}, # Daten
	"GP II: Frostinsel": {"Eng": "Gods' Trial II: Frost Isle", "Franz": "Épreuve divine II -Île brumeuse de Glace"}, # eigene
	"GP II: Schiff 'Raisinger'": {"Eng": "Gods' Trial II: SS Raisinger", "Franz": "Épreuve divine II -SS Raisinger"}, # eigene
	"GP II: Feuerinsel": {"Eng": "Gods' Trial II: Fire Isle", "Franz": "Épreuve divine II -Île brumeuse de Feu"}, # eigene
	"Sanktuariumsruinen": {"Eng": "Sanctuary Ruins", "Franz": "Ruines du Sanctuaire"}, # Daten
	"Wachbastion": {"Eng": "Watch Bastion", "Franz": "Intercepter le Château"}, # eigene
	"Freie Inseln": {"Eng": "Free Isles", "Franz": "Archipel Libre"}, # Daten
	"Falterinsel": {"Eng": "Butterfly Isle", "Franz": "Île Papillon"}, # Daten
	"Pruncks Faust": {"Eng": "Prunck's Fist", "Franz": "Poing de Prunck"}, # Daten
	"Rotes Riff": {"Eng": "Red Reef", "Franz": "Récif Rouge"}, # Daten
	"Flügel des Eiskaisers": {"Eng": "Glacial Emperor's Wings", "Franz": "Ailes de l'Empereur Glacial"}, # Text
	"Sichelinsel": {"Eng": "Sickle Island", "Franz": "Île Faucille"}, # Daten
	"Wächterlager": {"Eng": "Protector's Camp", "Franz": "Camp de Garde"}, # Text
	"Fernsichtfeste": {"Eng": "Farsee Fortress", "Franz": "Forteresse Farsee"}, # Text
	"Rotgluthorn": {"Eng": "Redglow Horn", "Franz": "Corne Flammepourpre"}, # eigene
	"Walkieferdock": {"Eng": "Whale's Jaw Dock", "Franz": "Quai Mâchoire de Baleine"}, # Text
	"Verlassene Mühle": {"Eng": "Abandoned Mill", "Franz": "Moulin Abandonné"}, # Text
	"Jones' Haus": {"Eng": "Jones' House", "Franz": "Maison de Jones"}, # eigene
	"Pruncks Zimmer": {"Eng": "Prunck's Room", "Franz": "Chambre de Prunck"}, # eigene
	"Wrack der MS Neptun": {"Eng": "Wreck of SS Neptune", "Franz": "Épave du SS Neptune"}, # Text
	"Ruinierte Klauen": {"Eng": "Ruined Claws", "Franz": "Griffes Brisées"}, # Text
	"Silva-Gruppe": {"Eng": "Silva Merchant Guild", "Franz": "Guilde des Marchands Silva"}, # eigene
	"Söldnerlager": {"Eng": "Mercenary Encampment", "Franz": "Camp de Mercenaires"}, # Text
	"Heimführender Leuchtturm": {"Eng": "Homing Glow Lighthouse", "Franz": "Phare Vivelueur"}, # Text
	"Schwarzgold": {"Eng": "Black Gold Enterprise", "Franz": "<Com. Or noir>"}, # Text
	"Teufelsnetzknoten": {"Eng": "Fiendish Vein", "Franz": "Filon Maléfique"}, # eigene
	"Goldene Gärten": {"Eng": "Golden Gardens", "Franz": "Jardins Dorés"}, # Text
	"Der Wanderer": {"Eng": "The Wanderer", "Franz": "Le Voyageur"}, # eigene
	"Versorgungsdepot": {"Eng": "Supply Depot", "Franz": "Entrepôt"}, # eigene
	"Zorn des Winters": {"Eng": "Winter's Wrath", "Franz": "Colère de l'Hiver"}, # Text
	"Alte Invasion: Rotes Riff": {"Eng": "Ancient Invasion: Red Reef", "Franz": "Invasion antique: Récif Rouge"}, # Daten
	"Invasion: Falterinsel": {"Eng": "Ancient Invasion: Butterfly Island", "Franz": "Invasion antique: Île Papillon"}, # Daten
	"Invasion: Winterlande": {"Eng": "Ancient Invasion: Lands of Winter", "Franz": "Invasion Ancienne: Terres de l'Hiver"}, # Daten
	"Eisfeuerherz": {"Eng": "Heart of Ice and Fire", "Franz": "Cœur feu glace"}, # Text
	"Feuerschmelzlager": {"Eng": "Firemelt Camp", "Franz": "Camp Feufondu"}, # eigene
	"Knochengefrierlager": {"Eng": "Bonefreeze Camp", "Franz": "Camp Sombrehiver"}, # eigene
	"Gipfel der Elemente": {"Eng": "Summit of Elements", "Franz": "Sommet des Éléments"}, # Daten
	"Gipfel der Elemente Eingang": {"Eng": "Summit of Elements Entrance", "Franz": "Sommet des Éléments"}, # eigene
	"Flammende Halle": {"Eng": "Blazing Hall", "Franz": "Hall Embrasé"}, # eigene
	"Frostzone": {"Eng": "Frost Zone", "Franz": "Zone de Liberté"}, # eigene
	"Kristallkuppel": {"Eng": "Crystal Dome", "Franz": "Dôme de Cristal"}, # eigene
	"Eingenommener Port Kalaires": {"Eng": "Occupied Freedom Harbor", "Franz": "Port Liberté envahi"}, # eigene
	"Eingenommener Stadtplatz": {"Eng": "Occupied City Square", "Franz": "Place centrale envahie"}, # eigene
	"Dysils Hort": {"Eng": "Dysil's Lair", "Franz": "Antre de Dysil"}, # eigene
	"Schlafender Dschungel": {"Eng": "Sleeping Jungle", "Franz": "Jungle Assoupie"}, # Daten
	"Goutahs Auge": {"Eng": "Goutah's Eye", "Franz": "Œil de Goutah"}, # Daten
	"Jadeglanzsee": {"Eng": "Jadegloss Lake", "Franz": "Lac Émeraude"}, # Daten
	"Schlafender Dschungel (Cross-Server)": {"Eng": "Sleeping Jungle (Cross-server)", "Franz": "Jungle Assoupie (interserveur)"}, # Daten
	"Opferpodest": {"Eng": "Sacrifice Platform", "Franz": "Plateau sacrificiel"}, # Daten
	"Kamburs' Grab": {"Eng": "Kambours' Tomb", "Franz": "Tombe Kambours"}, # Daten
	"Steinbrunnen": {"Eng": "Stone Well", "Franz": "Puits de Pierre"}, # Daten
	"Pfad der Blutriten": {"Eng": "Bloodrite Road", "Franz": "Chemin sacrificiel"}, # Daten
	"Pyr. der Brüder": {"Eng": "Tomb of Brothers", "Franz": "Tombe frat."}, # Daten
	"Verl. Katakomb.": {"Eng": "Abandoned Catacomb", "Franz": "Catac. Aband."}, # Daten
	"P. der Verräter": {"Eng": "Path of Betrayal", "Franz": "Voie du traître"}, # Daten
	"Innerer Tempel": {"Eng": "Inner Temple", "Franz": "Temple Intérieur"}, # eigene
	"Fluss ohne Wiederkehr": {"Eng": "River of No Return", "Franz": "Rivière sans Retour"}, # eigene
	"Drachenknochen": {"Eng": "Dragon Bones", "Franz": "Os dragonique"}, # eigene
	"Vorderer See": {"Eng": "Front Lake", "Franz": "Lac Intérieur"}, # eigene
	"Giftwald": {"Eng": "Toxen Forest", "Franz": "Forêt Toxique"}, # Daten
	"Küstenruinen": {"Eng": "Coastal Ruins", "Franz": "Rui. Littorales"}, # Daten
	"Lager der Überlebenden": {"Eng": "Survivor's Camp", "Franz": "Camp de Réfugiés"}, # Daten
	"Heilig. Brunnen": {"Eng": "Sacred Well", "Franz": "Puits Sacré"}, # Daten
	"Hängendes Dorf": {"Eng": "Halfcliff Village", "Franz": "Village Perché"}, # Daten
	"Klippenteich": {"Eng": "Waterfall Worm Hole", "Franz": "Instance-Pêche-Chute d'Eau"}, # Daten
	"Nachtwindtal": {"Eng": "Nightwind Valley", "Franz": "Vallée venteuse"}, # Daten
	"Blutschädellager": {"Eng": "Bloodskull Camp", "Franz": "Camp du Crâne"}, # Daten
	"Kulkan-Tempel": {"Eng": "Kulkan Temple", "Franz": "Temple de Kulkan"}, # Daten
	"Ritischer Altar": {"Eng": "Ritual Altar", "Franz": "Autel Rituel"}, # eigene
	"Elementargefängnis ": {"Eng": "Elemental Prison", "Franz": "Prison Élémentaire"}, # Daten
	"Halle des Desasters": {"Eng": "Hall of Disaster", "Franz": "Temple du désastre"}, # eigene
	"Tiefen des Pfades zur Hölle": {"Eng": "Hell Road Depths", "Franz": "Profondeurs Route des Enfers"}, # Daten
	"Land der Entstehung": {"Eng": "Land of Origination", "Franz": "Terres d'origine"}, # Daten
	"Genesis-Schrein": {"Eng": "Shrine of Genesis", "Franz": "Temple de la genèse"}, # Daten
	"Eiswaldgräber": {"Eng": "Icewood Tombs", "Franz": "Tombes de Givrebois"}, # Daten
	"Vergessene Grenze": {"Eng": "Forgotten Frontiers", "Franz": "Frontières oubliées"}, # Daten
	"Beschädigte Länder": {"Eng": "Tattered Lands", "Franz": "Terres déchirées"}, # Daten
	"Greifengarten": {"Eng": "Griffin Garden", "Franz": "Jardin du griffon"}, # Daten
	"Westlicher Realm": {"Eng": "Western Realm", "Franz": "Royaume de l'ouest"}, # eigene
	"Kokosnusshain": {"Eng": "Coconut Grove", "Franz": "Forêt des cocotiers"}, # Daten
	"Langbartgarten": {"Eng": "Longwhisker Garden", "Franz": "Jardin de Long-rameau"}, # Daten
	"Blätterfalldorf": {"Eng": "Leaffall Village", "Franz": "Village Pluie-de-feuilles"}, # Daten
	"Ruinen von Emyr'liel": {"Eng": "Emyr'liel Ruins", "Franz": "Néant"}, # Daten
	"Trockenrebefriedhof": {"Eng": "Dried Vine Cemetery", "Franz": "Cimetière de Lierre"}, # Daten
	"Polar-Grenzland": {"Eng": "Polar Borderlands", "Franz": "Régions boréales"}, # Daten
	"Tiefseeeingang": {"Eng": "Deepsea Gateway", "Franz": "Porte des mers"}, # Daten
	"Nordstrand": {"Eng": "North Beach", "Franz": "Plage du nord"}, # Daten
	"Mondwunschklippen": {"Eng": "Moonwish Cliffs", "Franz": "Falaise des vœux"}, # Daten
	"Nagadorf": {"Eng": "The Naga Village", "Franz": "Village Naga"}, # Daten
	"Weißstrand": {"Eng": "White Beach", "Franz": "Plage blanche"}, # Daten
	"Schatzhügel": {"Eng": "Treasure Hills", "Franz": "Collines des trésors"}, # Daten
	"Weinfassdorf": {"Eng": "Wine Barrel Village", "Franz": "Village Tonneau de vin"}, # Daten
	"Goldsonnenschein": {"Eng": "Golden Sunshine", "Franz": "Soleil doré"}, # Daten
	"Tiefseeeingang öffnen": {"Eng": "Open Deep-sea Gateway", "Franz": "Ouvrir la Porte des mers"}, # Daten
	"Immernachtinseln": {"Eng": "Evernight Island", "Franz": "Île de la Nuit éternelle"}, # Daten
	"Kristallhöhlen": {"Eng": "Crystal Caverns", "Franz": "Cavernes de Cristal"}, # eigene
	"Geschmolzenes Inferno": {"Eng": "Molten Inferno", "Franz": "Enfer du Magma"}, # Daten
	"Platz vor dem Schrein": {"Eng": "Shrine Forecourt", "Franz": "Place précédent le Sanctuaire"}, # eigene
	"Innerer Schrein": {"Eng": "Inner Shrine", "Franz": "Sanctuaire intérieur"}, # eigene
	"Oberster Schrein": {"Eng": "Upper Shrine", "Franz": "Sanctuaire supérieur"}, # eigene
	"Ruinen des Unheils": {"Eng": "Calamity Ruins", "Franz": "Ruines de la calamité"}, # Daten
	"Erdgeschoss des Schreins": {"Eng": "Shrine Ground Floor", "Franz": "Rez-de-chaussée du Sanctuaire"}, # eigene
	"Dunkler Abyss": {"Eng": "Dark Abyss", "Franz": "Abîme obscur"}, # Daten
	"St.Rosale Palast": {"Eng": "St.Rosale Palace", "Franz": "Palais de Ste Rosale"}, # Daten
	"Urteilsplatz": {"Eng": "Judgment Square", "Franz": "Place du jugement"}, # Daten
	"Heulender Wald": {"Eng": "Howling Woods", "Franz": "Bois hurlant"}, # Daten
	"Zuhause des Fährmanns": {"Eng": "Ferryman's Dwelling", "Franz": "Hutte du passeur"}, # Daten
	"Friedhöfe der Drachen": {"Eng": "Cemeteries of Dragon", "Franz": "Cimetière du dragon"}, # Daten
	"Wimmernder Sumpf": {"Eng": "Wailing Swamp", "Franz": "Marais hurlant"}, # Daten
	"Stiller Dschungel": {"Eng": "Silent Jungle", "Franz": "Jungle silencieuse"}, # Daten
	"Schlangengrube": {"Eng": "The Serpent Pit", "Franz": "La fosse aux serpents"}, # Daten
	"Klagendes Holz": {"Eng": "Wailing Wood", "Franz": "Bois hurlant"}, # Daten
	"Asyl der Träume": {"Eng": "Asylum of Dream", "Franz": "Asile des rêves"}, # Daten
	"Klippe": {"Eng": "Cliff", "Franz": "Falaise"}, # Daten
	"Verfluchter Kerker": {"Eng": "Cursed Dungeon", "Franz": "Donjon maudit"}, # Daten
	"Schlund der Tapferkeit": {"Eng": "Gorge of Bravery", "Franz": "Ravin du courage"}, # Daten
	"Endloses Inferno": {"Eng": "The Bottomless Inferno", "Franz": "Enfer infini"}, # Daten
	"Grab der Könige-Eingang": {"Eng": "Tomb of Kings Entrance", "Franz": "Entrée du Tombeau des Rois"}, # eigene
	"Ahnenkatakomben": {"Eng": "Ancestral Catacomb", "Franz": "Catacombes Antiques"}, # Daten
	"ost": {"Eng": "ost", "Franz": "ost"}, # eigene
	"Passage zum Verfaulten Grab": {"Eng": "Passage to the Rotten Tomb", "Franz": "Passage du Sépulcre Oublié"}, # eigene
	"Vordere Altäre": {"Eng": "Outer Altars", "Franz": "Autels Extérieurs"}, # eigene
	"Pfad der Bosheit": {"Eng": "Path of Malice", "Franz": "Sentier Empoisonné"}, # eigene
	"Heiliger Garten": {"Eng": "Sacred Garden", "Franz": "Serre Sacrée"}, # eigene
	"Pfad der Toten": {"Eng": "Path of the Dead", "Franz": "Sentier des Suppliciés"}, # eigene
	"Grab der Dämonenseelen": {"Eng": "Tomb of Demon Souls", "Franz": "Tombe Démoniaque"}, # eigene
	"Katakomben der Schläfrigkeit": {"Eng": "Slumbering Catacombs", "Franz": "Catacombes Assoupies"}, # eigene
	"Grab der Könige-Schatten": {"Eng": "Shadow of the Tomb of Kings", "Franz": "Ombre du Tombeau des Rois"}, # eigene
	"Grab der Könige": {"Eng": "Tomb of Kings", "Franz": "Tombeau des Rois"}, # Daten
	"Alternative Dimension": {"Eng": "Alternate Dimension", "Franz": "Cime d'Aeon"}, # eigene
	"100 Fassen": {"Eng": "100 Captures", "Franz": "100 captures"}, # eigene
	"Saal der Prüfungen": {"Eng": "Hall of Trials", "Franz": "Salle de l'Épreuve"}, # eigene
	"Albtraumkarneval": {"Eng": "Nightmare Carnival", "Franz": "Carnaval du Cauchemar"}, # Daten
	"Verlorene Stadt": {"Eng": "Lost City", "Franz": "Cité perdue"}, # Daten
	"Versunkener Zaubererturm": {"Eng": "Sunken Tower", "Franz": "Tour Engloutie"}, # Text
	"Sternenlicht-Brunnen": {"Eng": "Starlight Well", "Franz": "Puits Astral"}, # eigene
	"Schlammkorridor": {"Eng": "Mud Corridor", "Franz": "Couloir Fangeux"}, # eigene
	"Wasserkerker ": {"Eng": "Water Prison", "Franz": "Geôle aquatique"}, # Daten
	"Turm der Lüfte": {"Eng": "Chamber of Wind", "Franz": "Tour éolienne"}, # Daten
	"Gesiterburg - 1. Ebene": {"Eng": "Wraith Castle - Level 1", "Franz": "Château Spectral - RDC"}, # Text
	"Gesiterburg - 2. Ebene": {"Eng": "Wraith Castle - Level 2", "Franz": "Château Spectral - 2ème étage"}, # Text
	"Espenhalle": {"Eng": "Hall of Aspen", "Franz": "Hall d'Aspen"}, # Daten
	"Schrein des Lichts": {"Eng": "Shrine of Light", "Franz": "Sanctuaire lumineux"}, # Daten
	"Schwarzbachtal": {"Eng": "Creekbank Valley", "Franz": "Vallée Verte"}, # Daten
	"Fort Khoawai": {"Eng": "Fort Khoaway", "Franz": "Fort Khoaway"}, # Daten
	"Die Tausend Täler": {"Eng": "The Thousand Valleys", "Franz": "Vallonia"}, # eigene
	"Funkelndes Tiefland": {"Eng": "Glistening Lowland", "Franz": "Terres Étincelantes"}, # Daten
	"Dünen der Wanderer": {"Eng": "Dune of Visitors", "Franz": "Dune venteuse"}, # Text
	"Frostreifebene": {"Eng": "Evenfrost Plain", "Franz": "Plaine Polaire"}, # Daten
	"Lichtertal": {"Eng": "Lightburn Valley", "Franz": "Vallée Ardente"}, # Daten
	"Dunkelwald": {"Eng": "Dark Forest", "Franz": "Forêt sombre"}, # Daten
	"Östlicher Pfad": {"Eng": "Eastern Path", "Franz": "Chemin Oriental"}, # Daten
	"Westlicher Pfad": {"Eng": "Western Path", "Franz": "Chemin Occid."}, # Daten
	"Sinista-Pass": {"Eng": "Sinister Crossing", "Franz": "Crois. sinistre"}, # Daten
	"Hintere Feste": {"Eng": "Inner Fort", "Franz": "Fort Intérieur"}, # Daten
	"Löwenherz-Lager I": {"Eng": "Junior Lionheart Camp", "Franz": "Vallée Verte: étang immortel"}, # Daten
	"Winterhöhen": {"Eng": "Winter Heights", "Franz": "Pic Polaire"}, # Daten
	"晨曦郡": {"Deu": "Morgenrotland", "Eng": "Aurora County", "Franz": "Comté d'Aurora"}, # Daten
	"暮雪山脉": {"Deu": "Schneeglanzberge", "Eng": "Snowglow Mountains", "Franz": "Monts Étincelants"}, # Daten
	"碎冰河": {"Deu": "Eisschollenfluss", "Eng": "Broken Ice River", "Franz": "Rivière des Glaces Brisées"}, # eigene
	"骑士团营地": {"Deu": "Ritterlager", "Eng": "Knight Encampment", "Franz": "Camp des Chevaliers"}, # Daten
	"长牙平原": {"Deu": "Ebene der Hauer", "Eng": "Tusk Plain", "Franz": "Plaine de la Défense"}, # Daten
	"南郊密林": {"Deu": "Südwald", "Eng": "Southern Wood", "Franz": "Bois du Midi"}, # Daten
	"晨曦郡北郊": {"Deu": "Morgenrotland Nord", "Eng": "Aurora County North", "Franz": "Comté d'Aurora Nord"}, # Daten
	"河畔花园": {"Deu": "Garten am Flussufer", "Eng": "Riverside Garden", "Franz": "Jardin Fluvial"}, # Daten
	"晨曦农场": {"Deu": "Morgenrot-Bauernhof", "Eng": "Aurora Farm", "Franz": "Ferme d'Aurora"}, # Daten
	"Glutminen": {"Eng": "Hearth Village", "Franz": "Grand-âtre"}, # Daten
	"Unterschlupf": {"Eng": "Shelter Valley", "Franz": "Vallée du refuge"}, # Daten
	"Verlassene Mine": {"Eng": "Abandoned Mine", "Franz": "Mine Abandonnée"}, # Daten
	"Festplätze": {"Eng": "Carnival Camp", "Franz": "Champ de Foire"}, # Daten
	"Gefroren. Kanal": {"Eng": "Frozen Channel", "Franz": "Passage Gelé"}, # Daten
	"Klauenberge": {"Eng": "Bear Claw Ridge", "Franz": "Crête de l'Ours"}, # Daten
	"Morgenrotland": {"Eng": "Aurora County", "Franz": "Comté d'Aurora"}, # Daten
}

const BY_ID = {
	"s28/2806/Schwarze Zwergenmine": {"Franz": "Carrière des Nains Sombres"}, # Ort
	"s27/507/Nr. 3 Mine (Automatisch)": {"Deu": "Nr. 4 Mine (Automatisch)", "Eng": "Mine No. 4 (Automatic)", "Franz": "Mine n° 4 (Auto)"}, # Ort, eigene
}
