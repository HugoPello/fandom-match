-- =============================================================================
-- Fandom Match — seed.sql
--
-- Catálogo curado inicial: 8 fandoms × 2 atributos.
-- Idempotente: re-ejecutable con ON CONFLICT ... DO UPDATE (los cambios de
-- textos/opciones aquí se propagan al volver a ejecutar el seed).
--
-- Formato JSON:
--   options     → [{ "value", "label", "emoji", "color": "#RRGGBB" }, ...]
--   match_rules → [{ "type": "affinity" | "clash",
--                    "values": [valorA, valorB],   -- valores de `options`;
--                                                  -- [x, x] = ambos eligen x
--                    "badge_label": "...",         -- etiqueta en la tarjeta
--                    "icebreaker": "..." }, ...]   -- sugerencia de 1er mensaje
--   Las reglas son simétricas: [a, b] también aplica a [b, a].
--
-- Fase 5 añadirá aquí los perfiles demo (auth.users + public.profiles).
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 1. Fandoms
-- -----------------------------------------------------------------------------
insert into public.fandoms (slug, name, icon, accent_color, description, sort_order)
values
  ('harry-potter', 'Harry Potter',               '⚡', '#7F0909', 'Magos, casas de Hogwarts y criaturas fantásticas.',            1),
  ('star-wars',    'Star Wars',                  '🌌', '#FFE81F', 'Una galaxia muy, muy lejana: Jedi, Sith, rebeldes e imperio.', 2),
  ('lotr',         'El Señor de los Anillos',    '💍', '#C9A227', 'La Tierra Media, la Comunidad y un Anillo para gobernarlos.',  3),
  ('pokemon',      'Pokémon',                    '⚪', '#EE1515', 'Hazte con todos: tipos, generaciones y combates.',             4),
  ('dnd',          'Dungeons & Dragons',         '🎲', '#B71C1C', 'Rol de mesa, partidas épicas y tiradas de d20.',               5),
  ('anime',        'Anime',                      '🌸', '#FF4FA3', 'Animación japonesa: shonen, seinen, isekai y más.',            6),
  ('videogames',   'Videojuegos',                '🎮', '#00E5FF', 'Gamers de todas las plataformas y géneros.',                   7),
  ('marvel-dc',    'Marvel / DC',                '🦸', '#E23636', 'Superhéroes, antihéroes y villanos de cómic.',                 8)
on conflict (slug) do update
  set name         = excluded.name,
      icon         = excluded.icon,
      accent_color = excluded.accent_color,
      description  = excluded.description,
      sort_order   = excluded.sort_order;

-- -----------------------------------------------------------------------------
-- 2. Atributos por fandom
-- -----------------------------------------------------------------------------
insert into public.fandom_attributes (fandom_id, key, label, sort_order, options, match_rules)
select f.id, v.key, v.label, v.sort_order, v.options::jsonb, v.match_rules::jsonb
from (
  values

  -- ===========================================================================
  -- Harry Potter
  -- ===========================================================================
  ('harry-potter', 'house', 'Casa', 1,
   $json$[
     {"value": "gryffindor", "label": "Gryffindor", "emoji": "🦁", "color": "#AE0001"},
     {"value": "slytherin",  "label": "Slytherin",  "emoji": "🐍", "color": "#2A623D"},
     {"value": "ravenclaw",  "label": "Ravenclaw",  "emoji": "🦅", "color": "#222F5B"},
     {"value": "hufflepuff", "label": "Hufflepuff", "emoji": "🦡", "color": "#ECB939"}
   ]$json$,
   $json$[
     {"type": "clash", "values": ["gryffindor", "slytherin"], "badge_label": "Duelo: Gryffindor vs. Slytherin", "icebreaker": "¿Valentía o astucia? Defiende tu casa en tres frases… ¡el duelo empieza ya! 🦁🐍"},
     {"type": "clash", "values": ["ravenclaw", "slytherin"], "badge_label": "Duelo de ingenio: Ravenclaw vs. Slytherin", "icebreaker": "Ingenio contra ambición: ¿quién ganaría una partida de ajedrez mágico entre nosotros?"},
     {"type": "affinity", "values": ["gryffindor", "gryffindor"], "badge_label": "Misma casa: Gryffindor", "icebreaker": "¡Otro Gryffindor! ¿Cuál ha sido tu momento más temerario?"},
     {"type": "affinity", "values": ["slytherin", "slytherin"], "badge_label": "Misma casa: Slytherin", "icebreaker": "Entre serpientes nos entendemos. ¿Cuál es tu plan maestro secreto? 🐍"},
     {"type": "affinity", "values": ["ravenclaw", "ravenclaw"], "badge_label": "Misma casa: Ravenclaw", "icebreaker": "Dos Ravenclaw: ¿qué libro nos recomendarías para la sala común?"},
     {"type": "affinity", "values": ["hufflepuff", "hufflepuff"], "badge_label": "Misma casa: Hufflepuff", "icebreaker": "¡Hufflepuff unidos! ¿Quedamos a por algo rico al lado de las cocinas?"},
     {"type": "affinity", "values": ["gryffindor", "hufflepuff"], "badge_label": "Corazones leales", "icebreaker": "Valentía y lealtad, combo imbatible. ¿Cuál sería nuestra primera aventura?"},
     {"type": "affinity", "values": ["ravenclaw", "hufflepuff"], "badge_label": "Mentes amables", "icebreaker": "¿Tarde de biblioteca y té en Hogsmeade? Tú eliges el libro, yo las galletas."}
   ]$json$),

  ('harry-potter', 'role', 'Rol mágico', 2,
   $json$[
     {"value": "auror",         "label": "Auror",         "emoji": "🪄", "color": "#B71C1C"},
     {"value": "magizoologist", "label": "Magizoólogo",   "emoji": "🐉", "color": "#2E7D32"},
     {"value": "seeker",        "label": "Buscador",      "emoji": "🧹", "color": "#F9A825"},
     {"value": "potioneer",     "label": "Pocionero",     "emoji": "🧪", "color": "#6A1B9A"}
   ]$json$,
   $json$[
     {"type": "affinity", "values": ["auror", "potioneer"], "badge_label": "Dúo del Ministerio", "icebreaker": "Tú atrapas magos oscuros, yo preparo la poción. ¿Cuál sería nuestro primer caso?"},
     {"type": "affinity", "values": ["magizoologist", "magizoologist"], "badge_label": "Expedición de criaturas", "icebreaker": "Si pudieras tener una criatura fantástica de mascota, ¿cuál sería?"},
     {"type": "clash", "values": ["seeker", "seeker"], "badge_label": "Rivales en el Quidditch", "icebreaker": "Dos Buscadores, una snitch. ¿Echamos una carrera?"},
     {"type": "affinity", "values": ["magizoologist", "potioneer"], "badge_label": "Laboratorio salvaje", "icebreaker": "¿Qué ingrediente de criatura mágica sería el más raro de tu despensa?"}
   ]$json$),

  -- ===========================================================================
  -- Star Wars
  -- ===========================================================================
  ('star-wars', 'faction', 'Facción', 1,
   $json$[
     {"value": "rebel",        "label": "Rebelde",      "emoji": "✊", "color": "#E65100"},
     {"value": "empire",       "label": "Imperio",      "emoji": "🛡️", "color": "#424242"},
     {"value": "jedi",         "label": "Jedi",         "emoji": "🧘", "color": "#1E88E5"},
     {"value": "sith",         "label": "Sith",         "emoji": "😈", "color": "#C62828"},
     {"value": "mandalorian",  "label": "Mandaloriano", "emoji": "🪖", "color": "#78909C"}
   ]$json$,
   $json$[
     {"type": "clash", "values": ["jedi", "sith"], "badge_label": "Choque: Jedi vs. Sith", "icebreaker": "Luz contra oscuridad: convénceme de pasarme a tu lado de la Fuerza. ⚔️"},
     {"type": "clash", "values": ["rebel", "empire"], "badge_label": "Choque: Rebelión vs. Imperio", "icebreaker": "¿Te rindes ya o necesitas que la Rebelión vuele otra Estrella de la Muerte?"},
     {"type": "affinity", "values": ["rebel", "rebel"], "badge_label": "Ambos Rebeldes", "icebreaker": "¡Por la Rebelión! ¿Cuál es tu nave favorita para una misión juntos?"},
     {"type": "affinity", "values": ["jedi", "jedi"], "badge_label": "Consejo Jedi", "icebreaker": "Que la Fuerza nos acompañe. ¿Quién fue tu maestro Jedi favorito?"},
     {"type": "affinity", "values": ["sith", "sith"], "badge_label": "Regla de dos", "icebreaker": "Siempre hay dos Sith: un maestro y un aprendiz. ¿Cuál de los dos eres tú?"},
     {"type": "affinity", "values": ["jedi", "rebel"], "badge_label": "Esperanza galáctica", "icebreaker": "Jedi y Rebelión, la alianza clásica. ¿Original, precuelas o secuelas?"},
     {"type": "affinity", "values": ["mandalorian", "mandalorian"], "badge_label": "Este es el camino", "icebreaker": "Este es el camino. ¿Cuál es tu momento favorito de Mando y Grogu?"},
     {"type": "clash", "values": ["mandalorian", "empire"], "badge_label": "Cuentas pendientes", "icebreaker": "Un mandaloriano no olvida la Gran Purga… ¿qué tienes que decir en tu defensa?"}
   ]$json$),

  ('star-wars', 'lightsaber_color', 'Color de sable', 2,
   $json$[
     {"value": "blue",       "label": "Azul",       "emoji": "🔵", "color": "#2196F3"},
     {"value": "green",      "label": "Verde",      "emoji": "🟢", "color": "#43A047"},
     {"value": "red",        "label": "Rojo",       "emoji": "🔴", "color": "#E53935"},
     {"value": "purple",     "label": "Morado",     "emoji": "🟣", "color": "#8E24AA"},
     {"value": "darksaber",  "label": "Darksaber",  "emoji": "⚫", "color": "#212121"}
   ]$json$,
   $json$[
     {"type": "clash", "values": ["blue", "red"], "badge_label": "Duelo de sables: Azul vs. Rojo", "icebreaker": "Sables encendidos: ¿cuál es el mejor duelo de la saga?"},
     {"type": "clash", "values": ["green", "red"], "badge_label": "Duelo de sables: Verde vs. Rojo", "icebreaker": "Verde contra rojo… ¿Yoda o Palpatine en el Senado?"},
     {"type": "affinity", "values": ["purple", "purple"], "badge_label": "Club Mace Windu", "icebreaker": "¡Sable morado! Este grupo es muy exclusivo. ¿Por qué elegiste este color?"},
     {"type": "affinity", "values": ["blue", "green"], "badge_label": "Sables Jedi", "icebreaker": "Azul y verde, la paleta del Templo Jedi. ¿Forma de combate favorita?"},
     {"type": "clash", "values": ["darksaber", "darksaber"], "badge_label": "Duelo por el Darksaber", "icebreaker": "Solo puede haber un portador del Darksaber… ¿lo decidimos en combate?"}
   ]$json$),

  -- ===========================================================================
  -- El Señor de los Anillos
  -- ===========================================================================
  ('lotr', 'race', 'Raza', 1,
   $json$[
     {"value": "elf",     "label": "Elfo",   "emoji": "🧝", "color": "#66BB6A"},
     {"value": "dwarf",   "label": "Enano",  "emoji": "⛏️", "color": "#8D6E63"},
     {"value": "hobbit",  "label": "Hobbit", "emoji": "🍄", "color": "#9CCC65"},
     {"value": "human",   "label": "Humano", "emoji": "🗡️", "color": "#5C6BC0"},
     {"value": "wizard",  "label": "Mago",   "emoji": "🧙", "color": "#B0BEC5"}
   ]$json$,
   $json$[
     {"type": "affinity", "values": ["elf", "dwarf"], "badge_label": "Compañía del Anillo: Elfo + Enano", "icebreaker": "Como Legolas y Gimli: ¿competimos a ver quién cuenta más orcos… o más cafés?"},
     {"type": "affinity", "values": ["hobbit", "hobbit"], "badge_label": "Segundo desayuno", "icebreaker": "¿Desayuno, segundo desayuno o elevenses? Planeemos el menú perfecto."},
     {"type": "affinity", "values": ["hobbit", "wizard"], "badge_label": "Aventura inesperada", "icebreaker": "Un mago llama a tu puerta redonda: ¿aceptas la aventura o cierras la puerta?"},
     {"type": "affinity", "values": ["human", "elf"], "badge_label": "Aragorn y Arwen", "icebreaker": "Amor entre razas de la Tierra Media… ¿escena favorita de Aragorn y Arwen?"},
     {"type": "clash", "values": ["elf", "elf"], "badge_label": "Debate élfico: Noldor vs. Sindar", "icebreaker": "Elfo con elfo: ¿Rivendel o Lothlórien? Debate de mil años, empieza tú."}
   ]$json$),

  ('lotr', 'realm', 'Tierra / Reino', 2,
   $json$[
     {"value": "shire",      "label": "La Comarca", "emoji": "🏡", "color": "#7CB342"},
     {"value": "rivendell",  "label": "Rivendel",   "emoji": "🏞️", "color": "#4DB6AC"},
     {"value": "gondor",     "label": "Gondor",     "emoji": "🏰", "color": "#ECEFF1"},
     {"value": "rohan",      "label": "Rohan",      "emoji": "🐎", "color": "#A1887F"},
     {"value": "mordor",     "label": "Mordor",     "emoji": "🌋", "color": "#BF360C"}
   ]$json$,
   $json$[
     {"type": "clash", "values": ["shire", "mordor"], "badge_label": "Choque: La Comarca vs. Mordor", "icebreaker": "De la paz de la Comarca a las llamas de Mordor… ¿qué te llevó al lado oscuro? 🌋"},
     {"type": "clash", "values": ["gondor", "mordor"], "badge_label": "Frontera en llamas: Gondor vs. Mordor", "icebreaker": "¡Las almenaras están encendidas! ¿Pides ayuda a Rohan o asedias Minas Tirith?"},
     {"type": "affinity", "values": ["gondor", "rohan"], "badge_label": "Alianza de los Hombres", "icebreaker": "Gondor llama y Rohan responde. ¿Cabalgamos juntos hacia el amanecer?"},
     {"type": "affinity", "values": ["shire", "shire"], "badge_label": "Vecinos de la Comarca", "icebreaker": "¿Fiesta de cumpleaños al estilo Bilbo? Pon tú los fuegos artificiales."},
     {"type": "affinity", "values": ["rivendell", "rivendell"], "badge_label": "Concilio de Elrond", "icebreaker": "Reunidos en Rivendel: ¿qué decidiríamos en nuestro propio concilio?"}
   ]$json$),

  -- ===========================================================================
  -- Pokémon
  -- ===========================================================================
  ('pokemon', 'favorite_type', 'Tipo favorito', 1,
   $json$[
     {"value": "fire",      "label": "Fuego",     "emoji": "🔥", "color": "#EE8130"},
     {"value": "water",     "label": "Agua",      "emoji": "💧", "color": "#6390F0"},
     {"value": "grass",     "label": "Planta",    "emoji": "🌿", "color": "#7AC74C"},
     {"value": "electric",  "label": "Eléctrico", "emoji": "⚡", "color": "#F7D02C"},
     {"value": "ghost",     "label": "Fantasma",  "emoji": "👻", "color": "#735797"},
     {"value": "dragon",    "label": "Dragón",    "emoji": "🐲", "color": "#6F35FC"}
   ]$json$,
   $json$[
     {"type": "clash", "values": ["fire", "water"], "badge_label": "Duelo elemental: Fuego vs. Agua", "icebreaker": "Fuego contra Agua: ¿quién gana, tu inicial o el mío? 🔥💧"},
     {"type": "clash", "values": ["water", "grass"], "badge_label": "Duelo elemental: Agua vs. Planta", "icebreaker": "Planta le gana a Agua… ¿o tienes un movimiento Hielo escondido?"},
     {"type": "clash", "values": ["grass", "fire"], "badge_label": "Duelo elemental: Planta vs. Fuego", "icebreaker": "Planta vs. Fuego: ¿Bulbasaur o Charmander como primer compañero?"},
     {"type": "clash", "values": ["dragon", "dragon"], "badge_label": "Duelo de dragones", "icebreaker": "Dragón es débil a Dragón… ¿combate amistoso para ver quién manda?"},
     {"type": "affinity", "values": ["fire", "fire"], "badge_label": "Equipo Fuego", "icebreaker": "¡Dos fans del tipo Fuego! ¿Charizard, Arcanine o Blaziken?"},
     {"type": "affinity", "values": ["water", "water"], "badge_label": "Equipo Agua", "icebreaker": "Equipo Agua presente 💧 ¿Cuál es tu Pokémon de agua más infravalorado?"},
     {"type": "affinity", "values": ["electric", "water"], "badge_label": "Combo tormenta", "icebreaker": "Lluvia + Trueno nunca falla. ¿Montamos un equipo de doble combate?"},
     {"type": "affinity", "values": ["ghost", "ghost"], "badge_label": "Torre Pokémon", "icebreaker": "¿Gengar o Mimikyu? Los fans del tipo Fantasma nos entendemos en la oscuridad 👻"}
   ]$json$),

  ('pokemon', 'favorite_gen', 'Generación favorita', 2,
   $json$[
     {"value": "gen1", "label": "Gen I (Kanto)",   "emoji": "1️⃣", "color": "#E53935"},
     {"value": "gen2", "label": "Gen II (Johto)",  "emoji": "2️⃣", "color": "#FDD835"},
     {"value": "gen3", "label": "Gen III (Hoenn)", "emoji": "3️⃣", "color": "#43A047"},
     {"value": "gen4", "label": "Gen IV (Sinnoh)", "emoji": "4️⃣", "color": "#5E35B1"},
     {"value": "gen5", "label": "Gen V (Teselia)", "emoji": "5️⃣", "color": "#424242"},
     {"value": "gen6", "label": "Gen VI (Kalos)",  "emoji": "6️⃣", "color": "#1E88E5"},
     {"value": "gen7", "label": "Gen VII (Alola)", "emoji": "7️⃣", "color": "#FB8C00"},
     {"value": "gen8", "label": "Gen VIII (Galar)", "emoji": "8️⃣", "color": "#D81B60"},
     {"value": "gen9", "label": "Gen IX (Paldea)", "emoji": "9️⃣", "color": "#8E24AA"}
   ]$json$,
   $json$[
     {"type": "affinity", "values": ["gen1", "gen1"], "badge_label": "Nostalgia de Kanto", "icebreaker": "Kanto forever. ¿Rojo, Azul o Amarillo? Y lo más importante: ¿cuál fue tu inicial?"},
     {"type": "affinity", "values": ["gen1", "gen2"], "badge_label": "Era clásica", "icebreaker": "Generaciones clásicas: ¿recuerdas la primera vez que viajaste de Johto a Kanto?"},
     {"type": "clash", "values": ["gen1", "gen9"], "badge_label": "Choque generacional: Kanto vs. Paldea", "icebreaker": "Veterano de Kanto contra explorador de Paldea: ¿los 151 originales o el mundo abierto?"},
     {"type": "affinity", "values": ["gen4", "gen4"], "badge_label": "Fans de Sinnoh", "icebreaker": "Sinnoh merece más amor. ¿Cuál es tu recuerdo favorito del Monte Corona?"}
   ]$json$),

  -- ===========================================================================
  -- Dungeons & Dragons
  -- ===========================================================================
  ('dnd', 'class', 'Clase', 1,
   $json$[
     {"value": "bard",       "label": "Bardo",    "emoji": "🎻", "color": "#EC407A"},
     {"value": "wizard",     "label": "Mago",     "emoji": "📜", "color": "#3949AB"},
     {"value": "paladin",    "label": "Paladín",  "emoji": "🛡️", "color": "#FBC02D"},
     {"value": "rogue",      "label": "Pícaro",   "emoji": "🗝️", "color": "#37474F"},
     {"value": "barbarian",  "label": "Bárbaro",  "emoji": "🪓", "color": "#D84315"},
     {"value": "cleric",     "label": "Clérigo",  "emoji": "✨", "color": "#FFD54F"}
   ]$json$,
   $json$[
     {"type": "affinity", "values": ["paladin", "rogue"], "badge_label": "Party equilibrada: Paladín + Pícaro", "icebreaker": "Tú abres cerraduras, yo abro cráneos con justicia. ¿Primera mazmorra juntos?"},
     {"type": "affinity", "values": ["barbarian", "cleric"], "badge_label": "Tanque y sanador", "icebreaker": "Tú recibes los golpes y yo te curo. ¿Cuál fue tu crítico más épico?"},
     {"type": "affinity", "values": ["wizard", "barbarian"], "badge_label": "Cerebro y músculo", "icebreaker": "Mago y bárbaro: uno lanza Bola de Fuego, el otro… también, pero con un hacha. ¿Partida?"},
     {"type": "affinity", "values": ["bard", "bard"], "badge_label": "Dúo de bardos", "icebreaker": "Dos bardos en la taberna: ¿qué canción tocamos para seducir al dragón?"},
     {"type": "clash", "values": ["paladin", "paladin"], "badge_label": "Duelo de juramentos", "icebreaker": "Dos paladines, dos juramentos. ¿Cuál es el tuyo y por qué es mejor que el mío?"},
     {"type": "affinity", "values": ["bard", "rogue"], "badge_label": "Golpe en la taberna", "icebreaker": "Yo distraigo con una canción, tú robas la bolsa. ¿Cuál es nuestro próximo golpe?"}
   ]$json$),

  ('dnd', 'alignment', 'Alineamiento', 2,
   $json$[
     {"value": "lawful_good",      "label": "Legal Bueno",      "emoji": "😇", "color": "#FFF59D"},
     {"value": "neutral_good",     "label": "Neutral Bueno",    "emoji": "🙂", "color": "#C5E1A5"},
     {"value": "chaotic_good",     "label": "Caótico Bueno",    "emoji": "😜", "color": "#80DEEA"},
     {"value": "lawful_neutral",   "label": "Legal Neutral",    "emoji": "⚖️", "color": "#B0BEC5"},
     {"value": "true_neutral",     "label": "Neutral Auténtico","emoji": "😐", "color": "#9E9E9E"},
     {"value": "chaotic_neutral",  "label": "Caótico Neutral",  "emoji": "🤪", "color": "#CE93D8"},
     {"value": "lawful_evil",      "label": "Legal Malvado",    "emoji": "😼", "color": "#8D6E63"},
     {"value": "neutral_evil",     "label": "Neutral Malvado",  "emoji": "😈", "color": "#6D4C41"},
     {"value": "chaotic_evil",     "label": "Caótico Malvado",  "emoji": "👹", "color": "#B71C1C"}
   ]$json$,
   $json$[
     {"type": "clash", "values": ["lawful_good", "chaotic_evil"], "badge_label": "Choque cósmico: Legal Bueno vs. Caótico Malvado", "icebreaker": "Orden contra caos absoluto: ¿qué harías tú con un artefacto maldito?"},
     {"type": "clash", "values": ["lawful_good", "chaotic_neutral"], "badge_label": "El paladín y el caótico", "icebreaker": "Uno sigue las reglas, el otro prende fuego a la taberna. ¿Quién arruina la partida?"},
     {"type": "affinity", "values": ["chaotic_good", "chaotic_good"], "badge_label": "Caos con buen corazón", "icebreaker": "Caóticos buenos: ¿cuál es la locura más heroica que has hecho en una partida?"},
     {"type": "affinity", "values": ["chaotic_neutral", "chaotic_neutral"], "badge_label": "Agentes del caos", "icebreaker": "Dos caóticos neutrales en la misma mesa… el máster ya está sudando. ¿Plan?"},
     {"type": "affinity", "values": ["lawful_good", "neutral_good"], "badge_label": "Corazones nobles", "icebreaker": "Dos almas bondadosas: ¿a qué aldea salvamos primero?"}
   ]$json$),

  -- ===========================================================================
  -- Anime
  -- ===========================================================================
  ('anime', 'main_genre', 'Género principal', 1,
   $json$[
     {"value": "shonen",  "label": "Shonen",  "emoji": "🔥", "color": "#FF7043"},
     {"value": "seinen",  "label": "Seinen",  "emoji": "🖤", "color": "#455A64"},
     {"value": "shojo",   "label": "Shojo",   "emoji": "💖", "color": "#F48FB1"},
     {"value": "isekai",  "label": "Isekai",  "emoji": "🚚", "color": "#7E57C2"},
     {"value": "mecha",   "label": "Mecha",   "emoji": "🤖", "color": "#90A4AE"}
   ]$json$,
   $json$[
     {"type": "affinity", "values": ["shonen", "shonen"], "badge_label": "Poder de la amistad", "icebreaker": "¿Cuál es el arco shonen que más te ha hecho gritar delante de la pantalla?"},
     {"type": "affinity", "values": ["seinen", "seinen"], "badge_label": "Club seinen", "icebreaker": "Seinen lovers: ¿qué obra recomendarías a alguien para destrozarle el corazón?"},
     {"type": "affinity", "values": ["isekai", "isekai"], "badge_label": "Reencarnados juntos", "icebreaker": "Si te reencarnaras en otro mundo, ¿con qué habilidad trampa empezarías?"},
     {"type": "clash", "values": ["shonen", "seinen"], "badge_label": "Debate: Shonen vs. Seinen", "icebreaker": "Peleas épicas o dramas existenciales: ¿qué ganaría en un maratón de fin de semana?"},
     {"type": "affinity", "values": ["shojo", "shonen"], "badge_label": "Romance y acción", "icebreaker": "Equilibrio perfecto: ¿cuál sería el anime que veríamos juntos para contentar a ambos?"},
     {"type": "affinity", "values": ["mecha", "mecha"], "badge_label": "Pilotos de mecha", "icebreaker": "¡Sube al robot! ¿Evangelion, Gundam o Gurren Lagann?"}
   ]$json$),

  ('anime', 'audio_pref', 'Sub o Dub', 2,
   $json$[
     {"value": "sub",   "label": "Subtitulado", "emoji": "🇯🇵", "color": "#E53935"},
     {"value": "dub",   "label": "Doblado",     "emoji": "🎙️", "color": "#1E88E5"},
     {"value": "both",  "label": "Ambos",       "emoji": "🤝", "color": "#8E24AA"}
   ]$json$,
   $json$[
     {"type": "clash", "values": ["sub", "dub"], "badge_label": "Debate eterno: Sub vs. Dub", "icebreaker": "El debate eterno: ¿qué doblaje te ha convencido… o qué voz original no cambiarías nunca?"},
     {"type": "affinity", "values": ["sub", "sub"], "badge_label": "Puristas del sub", "icebreaker": "Puristas del japonés: ¿qué seiyuu escucharías hasta leyendo la lista de la compra?"},
     {"type": "affinity", "values": ["dub", "dub"], "badge_label": "Fans del doblaje", "icebreaker": "Team doblaje: ¿cuál es tu frase doblada más mítica?"},
     {"type": "affinity", "values": ["both", "both"], "badge_label": "Diplomacia otaku", "icebreaker": "Ni sub ni dub: lo que importa es el anime. ¿Qué estás viendo ahora mismo?"}
   ]$json$),

  -- ===========================================================================
  -- Videojuegos
  -- ===========================================================================
  ('videogames', 'platform', 'Plataforma', 1,
   $json$[
     {"value": "pc",           "label": "PC",          "emoji": "🖥️", "color": "#00E676"},
     {"value": "playstation",  "label": "PlayStation", "emoji": "🎮", "color": "#003791"},
     {"value": "xbox",         "label": "Xbox",        "emoji": "❎", "color": "#107C10"},
     {"value": "nintendo",     "label": "Nintendo",    "emoji": "🍄", "color": "#E60012"},
     {"value": "retro",        "label": "Retro",       "emoji": "👾", "color": "#FFAB00"}
   ]$json$,
   $json$[
     {"type": "clash", "values": ["playstation", "xbox"], "badge_label": "Guerra de consolas: PlayStation vs. Xbox", "icebreaker": "La guerra de consolas sigue viva: defiende tu bando con tu exclusivo favorito."},
     {"type": "clash", "values": ["pc", "playstation"], "badge_label": "PC Master Race vs. Consola", "icebreaker": "¿FPS desbloqueados o sofá y mando? Convénceme."},
     {"type": "affinity", "values": ["pc", "pc"], "badge_label": "PC Master Race", "icebreaker": "Dos de PC: enséñame tu setup y te enseño el mío. ¿RGB sí o no?"},
     {"type": "affinity", "values": ["nintendo", "nintendo"], "badge_label": "Corazón Nintendo", "icebreaker": "¿Mario Kart a muerte o una isla tranquila en Animal Crossing?"},
     {"type": "affinity", "values": ["retro", "retro"], "badge_label": "Old school gamers", "icebreaker": "Soplar el cartucho era un ritual. ¿Cuál fue tu primera consola?"},
     {"type": "affinity", "values": ["retro", "nintendo"], "badge_label": "Nostalgia de 8 bits", "icebreaker": "¿NES, SNES o N64? Elige tu era dorada y la jugamos juntos."}
   ]$json$),

  ('videogames', 'genre', 'Género favorito', 2,
   $json$[
     {"value": "rpg",        "label": "RPG",         "emoji": "🗡️", "color": "#7E57C2"},
     {"value": "soulslike",  "label": "Souls-like",  "emoji": "💀", "color": "#5D4037"},
     {"value": "indie",      "label": "Indie",       "emoji": "🌱", "color": "#26A69A"},
     {"value": "coop",       "label": "Co-op",       "emoji": "🤜", "color": "#FFA726"},
     {"value": "strategy",   "label": "Estrategia",  "emoji": "♟️", "color": "#546E7A"}
   ]$json$,
   $json$[
     {"type": "affinity", "values": ["coop", "coop"], "badge_label": "Dúo Co-op", "icebreaker": "Necesito un player 2 de confianza. ¿Qué cooperativo jugamos primero?"},
     {"type": "affinity", "values": ["soulslike", "soulslike"], "badge_label": "Git gud juntos", "icebreaker": "¿Qué jefe te hizo replantearte la vida? Yo invoco, tú me ayudas 💀"},
     {"type": "affinity", "values": ["rpg", "rpg"], "badge_label": "Grupo de aventureros", "icebreaker": "100 horas de RPG no son nada. ¿Cuál es la historia que más te ha marcado?"},
     {"type": "affinity", "values": ["indie", "indie"], "badge_label": "Joyas indie", "icebreaker": "Intercambio de joyas indie: tú me recomiendas una y yo otra. ¿Trato?"},
     {"type": "clash", "values": ["soulslike", "coop"], "badge_label": "Sufrimiento vs. Compañía", "icebreaker": "Tú sufres en solitario, yo prefiero sufrir acompañado. ¿Probamos un Souls en co-op?"},
     {"type": "affinity", "values": ["strategy", "rpg"], "badge_label": "Mentes tácticas", "icebreaker": "Planificar cada turno es un arte. ¿XCOM, Civilization o Baldur's Gate?"}
   ]$json$),

  -- ===========================================================================
  -- Marvel / DC
  -- ===========================================================================
  ('marvel-dc', 'universe', 'Universo', 1,
   $json$[
     {"value": "marvel",  "label": "Marvel", "emoji": "🟥", "color": "#ED1D24"},
     {"value": "dc",      "label": "DC",     "emoji": "🟦", "color": "#0476F2"},
     {"value": "both",    "label": "Ambos",  "emoji": "🤝", "color": "#8E24AA"}
   ]$json$,
   $json$[
     {"type": "clash", "values": ["marvel", "dc"], "badge_label": "Choque: Marvel vs. DC", "icebreaker": "Marvel vs. DC: ¿quién gana, Thor o Superman? Argumenta bien tu respuesta 😏"},
     {"type": "affinity", "values": ["marvel", "marvel"], "badge_label": "Vengadores unidos", "icebreaker": "¡Vengadores, reuníos! ¿Cuál es tu película favorita del UCM?"},
     {"type": "affinity", "values": ["dc", "dc"], "badge_label": "Liga de la Justicia", "icebreaker": "Equipo DC: ¿Batman de qué actor y por qué es el mejor?"},
     {"type": "affinity", "values": ["both", "both"], "badge_label": "Multiverso total", "icebreaker": "Fans del multiverso completo: ¿qué crossover Marvel x DC te encantaría ver?"}
   ]$json$),

  ('marvel-dc', 'moral_side', 'Alineación', 2,
   $json$[
     {"value": "hero",      "label": "Héroe",     "emoji": "🦸", "color": "#1E88E5"},
     {"value": "antihero",  "label": "Antihéroe", "emoji": "🦹", "color": "#616161"},
     {"value": "villain",   "label": "Villano",   "emoji": "😈", "color": "#C62828"}
   ]$json$,
   $json$[
     {"type": "clash", "values": ["hero", "villain"], "badge_label": "Némesis: Héroe vs. Villano", "icebreaker": "Héroe y villano… toda gran historia empieza así. ¿Cuál sería tu plan malvado (o tu rescate)?"},
     {"type": "affinity", "values": ["antihero", "antihero"], "badge_label": "Moral gris", "icebreaker": "Antihéroes: ¿Deadpool, Wolverine o Red Hood? Elige sabiamente."},
     {"type": "affinity", "values": ["hero", "hero"], "badge_label": "Dúo dinámico", "icebreaker": "Dos héroes: ¿qué superpoder elegirías para salvar el día juntos?"},
     {"type": "affinity", "values": ["villain", "villain"], "badge_label": "Legión del mal", "icebreaker": "¿Dominamos el mundo juntos? Tú pones el plan, yo la guarida secreta."},
     {"type": "affinity", "values": ["hero", "antihero"], "badge_label": "Alianza incómoda", "icebreaker": "Héroe y antihéroe: equipo improbable pero letal. ¿Quién pone las normas?"}
   ]$json$)

) as v(slug, key, label, sort_order, options, match_rules)
join public.fandoms f on f.slug = v.slug
on conflict (fandom_id, key) do update
  set label       = excluded.label,
      sort_order  = excluded.sort_order,
      options     = excluded.options,
      match_rules = excluded.match_rules;

commit;
