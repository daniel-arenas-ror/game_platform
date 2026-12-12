BattleCity::MapPreset.destroy_all

# One YAML file per game in db/seeds/games/<code>.yml. Upserts by code, so re-running the seeds
# updates the content without changing game IDs that live rooms point to (or their rooms_count).
# The catalog order (`position`) and whether a game is shown (`listed`) belong to the admin Games page:
# the YAML only sets them when it creates the game (e.g. `listed: false` for a game being built).
GAME_CODES = %w[
  fisherman how_want_be_billionare battle_city guess_the_color count_birds
  sequence_memory submarine_combat mind_match soup_of_numbers matching_pairs doodle_dash haunted_house monster_mash
  character_hunt tug_of_war color_chain letter_wheel crowd_says count_up draw_impostor draw_my_words
].freeze

Game.not_in(code: GAME_CODES).destroy_all
GAME_CODES.each do |code|
  attrs = YAML.load_file(Rails.root.join("db/seeds/games/#{code}.yml"))
  game  = Game.find_or_initialize_by(code: code)
  attrs = game.new_record? ? attrs.reverse_merge("listed" => true) : attrs.except("listed", "position")
  attrs = attrs.reverse_merge("video_url" => nil) # taking it out of the YAML removes the video
  game.update!(attrs)
end

# ---------------------------------------------------------------------------
# Battle City — Classic map preset
# 26×26 grid. Steel border, brick clusters, base at (12, 24).
# Tank spawns at the four interior corners.
# ---------------------------------------------------------------------------
classic_cells = []

# Steel border — top & bottom rows
(0..25).each do |x|
  classic_cells << { "x" => x, "y" => 0,  "type" => "steel" }
  classic_cells << { "x" => x, "y" => 25, "type" => "steel" }
end

# Steel border — left & right columns (skip already-added corners)
(1..24).each do |y|
  classic_cells << { "x" => 0,  "y" => y, "type" => "steel" }
  classic_cells << { "x" => 25, "y" => y, "type" => "steel" }
end

# Base protection — steel on sides, brick above (base itself is at x=12, y=24)
[[11, 24, "steel"], [13, 24, "steel"],
 [11, 23, "brick"], [12, 23, "brick"], [13, 23, "brick"]].each do |x, y, type|
  classic_cells << { "x" => x, "y" => y, "type" => type }
end

# Interior brick clusters
[
  # Top row of clusters
  [3,2],[4,2],[3,3],[4,3],
  [7,2],[8,2],[7,3],[8,3],
  [11,2],[12,2],[13,2],[11,3],[12,3],[13,3],
  [17,2],[18,2],[17,3],[18,3],
  [21,2],[22,2],[21,3],[22,3],
  # Upper-middle clusters
  [3,6],[4,6],[3,7],[4,7],
  [7,6],[8,6],[7,7],[8,7],
  [11,6],[12,6],[11,7],[12,7],
  [13,6],[14,6],[13,7],[14,7],
  [17,6],[18,6],[17,7],[18,7],
  [21,6],[22,6],[21,7],[22,7],
  # Lower-middle clusters
  [3,16],[4,16],[3,17],[4,17],
  [7,16],[8,16],[7,17],[8,17],
  [17,16],[18,16],[17,17],[18,17],
  [21,16],[22,16],[21,17],[22,17],
  # Near-base flanks
  [5,21],[6,21],[5,22],[6,22],
  [19,21],[20,21],[19,22],[20,22]
].each do |x, y|
  classic_cells << { "x" => x, "y" => y, "type" => "brick" }
end

# Interior steel blocks (centre of map)
[[10,11],[11,11],[14,11],[15,11],
 [10,12],[11,12],[14,12],[15,12]].each do |x, y|
  classic_cells << { "x" => x, "y" => y, "type" => "steel" }
end

BattleCity::MapPreset.create!(
  name: "classic",
  cols: 26,
  rows: 26,
  base_x: 12,
  base_y: 24,
  tank_spawns: [
    { "x" => 2,  "y" => 2  },
    { "x" => 23, "y" => 2  },
    { "x" => 2,  "y" => 22 },
    { "x" => 23, "y" => 22 }
  ],
  cells: classic_cells
)

# ---------------------------------------------------------------------------
# Battle City — "open" map
# Minimal interior obstacles — pure chaos, high kill count games.
# ---------------------------------------------------------------------------
open_cells = []

(0..25).each do |x|
  open_cells << { "x" => x, "y" => 0,  "type" => "steel" }
  open_cells << { "x" => x, "y" => 25, "type" => "steel" }
end
(1..24).each do |y|
  open_cells << { "x" => 0,  "y" => y, "type" => "steel" }
  open_cells << { "x" => 25, "y" => y, "type" => "steel" }
end

# Small brick cover near each spawn
[
  [2,3],[3,3],[2,4],
  [22,3],[23,3],[23,4],
  [2,21],[3,22],[2,22],
  [22,21],[23,22],[23,21]
].each do |x, y|
  open_cells << { "x" => x, "y" => y, "type" => "brick" }
end

# Four steel pillars bracketing the centre
[[10,11],[11,11],[10,12],[11,12],
 [14,11],[15,11],[14,12],[15,12]].each do |x, y|
  open_cells << { "x" => x, "y" => y, "type" => "steel" }
end

# Base protection — minimal
[[11,24],[13,24]].each { |x, y| open_cells << { "x" => x, "y" => y, "type" => "steel" } }
[[11,23],[12,23],[13,23]].each { |x, y| open_cells << { "x" => x, "y" => y, "type" => "brick" } }

BattleCity::MapPreset.create!(
  name: "open",
  cols: 26, rows: 26, base_x: 12, base_y: 24,
  tank_spawns: [
    { "x" => 2, "y" => 2 }, { "x" => 23, "y" => 2 },
    { "x" => 2, "y" => 22 }, { "x" => 23, "y" => 22 }
  ],
  cells: open_cells
)

# ---------------------------------------------------------------------------
# Battle City — "siege" map
# Two vertical brick fortresses on the flanks with gated openings,
# steel bunkers inside each fortress, open centre highway.
# ---------------------------------------------------------------------------
siege_cells = []

(0..25).each do |x|
  siege_cells << { "x" => x, "y" => 0,  "type" => "steel" }
  siege_cells << { "x" => x, "y" => 25, "type" => "steel" }
end
(1..24).each do |y|
  siege_cells << { "x" => 0,  "y" => y, "type" => "steel" }
  siege_cells << { "x" => 25, "y" => y, "type" => "steel" }
end

# Left fortress wall — x=5, gaps at y=8-9 and y=15-16
(2..23).each do |y|
  next if [8, 9, 15, 16].include?(y)
  siege_cells << { "x" => 5, "y" => y, "type" => "brick" }
end

# Right fortress wall — x=20, same gaps
(2..23).each do |y|
  next if [8, 9, 15, 16].include?(y)
  siege_cells << { "x" => 20, "y" => y, "type" => "brick" }
end

# Steel bunkers inside each fortress
[[2,11],[3,11],[2,12],[3,12],
 [2,13],[3,13],[2,14],[3,14]].each do |x, y|
  siege_cells << { "x" => x, "y" => y, "type" => "steel" }
end
[[22,11],[23,11],[22,12],[23,12],
 [22,13],[23,13],[22,14],[23,14]].each do |x, y|
  siege_cells << { "x" => x, "y" => y, "type" => "steel" }
end

# Centre lane obstacles
[[11,8],[12,8],[13,8],[14,8],
 [11,17],[12,17],[13,17],[14,17]].each do |x, y|
  siege_cells << { "x" => x, "y" => y, "type" => "brick" }
end

# Base — heavier brick fortification
[[10,23],[11,23],[12,23],[13,23],[14,23],
 [10,24],[14,24]].each { |x, y| siege_cells << { "x" => x, "y" => y, "type" => "brick" } }
[[9,24],[15,24]].each  { |x, y| siege_cells << { "x" => x, "y" => y, "type" => "steel" } }

BattleCity::MapPreset.create!(
  name: "siege",
  cols: 26, rows: 26, base_x: 12, base_y: 24,
  tank_spawns: [
    { "x" => 2, "y" => 2 }, { "x" => 23, "y" => 2 },
    { "x" => 2, "y" => 22 }, { "x" => 23, "y" => 22 }
  ],
  cells: siege_cells
)

# ---------------------------------------------------------------------------
# Battle City — "forest" map
# Large tree patches let tanks hide and ambush. Bullets can't pass through
# trees but tanks can drive into them for cover.
# ---------------------------------------------------------------------------
forest_cells = []

(0..25).each do |x|
  forest_cells << { "x" => x, "y" => 0,  "type" => "steel" }
  forest_cells << { "x" => x, "y" => 25, "type" => "steel" }
end
(1..24).each do |y|
  forest_cells << { "x" => 0,  "y" => y, "type" => "steel" }
  forest_cells << { "x" => 25, "y" => y, "type" => "steel" }
end

# Four large corner tree patches
[
  [3,3],[4,3],[5,3],[6,3],[3,4],[4,4],[5,4],[6,4],[3,5],[4,5],[5,5],[6,5],
  [19,3],[20,3],[21,3],[22,3],[19,4],[20,4],[21,4],[22,4],[19,5],[20,5],[21,5],[22,5],
  [3,17],[4,17],[5,17],[6,17],[3,18],[4,18],[5,18],[6,18],[3,19],[4,19],[5,19],[6,19],
  [19,17],[20,17],[21,17],[22,17],[19,18],[20,18],[21,18],[22,18],[19,19],[20,19],[21,19],[22,19]
].each do |x, y|
  forest_cells << { "x" => x, "y" => y, "type" => "trees" }
end

# Four central mini-patches (leave cross-corridors open)
[
  [9,10],[10,10],[9,11],[10,11],
  [15,10],[16,10],[15,11],[16,11],
  [9,14],[10,14],[9,15],[10,15],
  [15,14],[16,14],[15,15],[16,15]
].each do |x, y|
  forest_cells << { "x" => x, "y" => y, "type" => "trees" }
end

# Brick walls in open corridors
[[12,7],[13,7],[12,18],[13,18],
 [7,12],[7,13],[18,12],[18,13]].each do |x, y|
  forest_cells << { "x" => x, "y" => y, "type" => "brick" }
end

# Steel centre block
[[12,12],[13,12],[12,13],[13,13]].each do |x, y|
  forest_cells << { "x" => x, "y" => y, "type" => "steel" }
end

# Base protection
[[11,24],[13,24]].each { |x, y| forest_cells << { "x" => x, "y" => y, "type" => "steel" } }
[[11,23],[12,23],[13,23]].each { |x, y| forest_cells << { "x" => x, "y" => y, "type" => "brick" } }

BattleCity::MapPreset.create!(
  name: "forest",
  cols: 26, rows: 26, base_x: 12, base_y: 24,
  tank_spawns: [
    { "x" => 2, "y" => 2 }, { "x" => 23, "y" => 2 },
    { "x" => 2, "y" => 22 }, { "x" => 23, "y" => 22 }
  ],
  cells: forest_cells
)

# ---------------------------------------------------------------------------
# Battle City — Christmas maps (theme "christmas": snow on the TV)
# "pine" hides tanks like trees, "reindeer" stand like steel, "lights" break like brick.
# Every map keeps the 9 player spots and the 3 bot spots open (GameServices::BattleCity).
# ---------------------------------------------------------------------------
christmas_map = lambda do |name, **types|
  cells = []
  (0..25).each { |i| cells.push({ "x" => i, "y" => 0, "type" => "steel" }, { "x" => i, "y" => 25, "type" => "steel" }) }
  (1..24).each { |i| cells.push({ "x" => 0, "y" => i, "type" => "steel" }, { "x" => 25, "y" => i, "type" => "steel" }) }
  types.each { |type, list| list.uniq.each { |x, y| cells << { "x" => x, "y" => y, "type" => type.to_s } } }
  BattleCity::MapPreset.create!(name: name, theme: "christmas", cols: 26, rows: 26, base_x: 12, base_y: 24,
                                cells: cells)
end
square = ->(x0, x1, y0, y1) { (x0..x1).flat_map { |x| (y0..y1).map { |y| [ x, y ] } } }
row    = ->(x0, x1, y) { (x0..x1).map { |x| [ x, y ] } }
column = ->(x, y0, y1) { (y0..y1).map { |y| [ x, y ] } }

# North Pole: a reindeer herd round the middle, a decorated tree in each quarter, strings of
# lights fencing the centre with gaps to drive through.
christmas_map.call("north_pole",
  pine:     square.(5, 6, 5, 6) + square.(19, 20, 5, 6) + square.(5, 6, 18, 19) + square.(19, 20, 18, 19),
  reindeer: [ [ 9, 9 ], [ 11, 9 ], [ 14, 9 ], [ 16, 9 ], [ 9, 15 ], [ 11, 15 ], [ 14, 15 ], [ 16, 15 ] ],
  lights:   row.(8, 10, 7) + row.(15, 17, 7) + row.(8, 10, 17) + row.(15, 17, 17) +
            column.(7, 10, 11) + column.(7, 13, 14) + column.(18, 10, 11) + column.(18, 13, 14))

# Snowy Woods: thick patches of decorated trees to hide in, reindeer resting in the clearings.
christmas_map.call("snowy_woods",
  pine:     square.(4, 6, 4, 6) + square.(19, 21, 4, 6) + square.(4, 6, 17, 19) + square.(19, 21, 17, 19) +
            row.(10, 14, 9) + row.(10, 14, 15) + square.(8, 9, 11, 13) + square.(15, 16, 11, 13),
  reindeer: [ [ 12, 7 ], [ 3, 9 ], [ 22, 9 ], [ 3, 15 ], [ 22, 15 ], [ 12, 18 ] ],
  lights:   row.(8, 10, 3) + row.(15, 17, 3) + row.(8, 10, 21) + row.(15, 17, 21))

# Light Parade: a maze of light strings to shoot through, reindeer posts, the big tree in the middle.
christmas_map.call("light_parade",
  lights:   row.(3, 9, 5) + row.(16, 22, 5) + row.(6, 10, 9) + row.(15, 19, 9) +
            row.(6, 10, 16) + row.(15, 19, 16) + row.(3, 9, 20) + row.(16, 22, 20) +
            column.(5, 11, 14) + column.(20, 11, 14),
  reindeer: [ [ 8, 12 ], [ 17, 12 ], [ 12, 8 ], [ 13, 18 ] ],
  pine:     square.(12, 13, 13, 14))

# Sample Billionaire questions. Skipped when a question with the same text is already there (in
# English), so running the seeds again never adds copies. The full sets come from
# `bin/rails questions:billionaire:import`.
seed_question = lambda do |attrs|
  next if HowWantBeBillionare::Question.where(text: attrs[:text]).in(locale: [ nil, "en" ]).exists?
  HowWantBeBillionare::Question.create!(attrs)
end

seed_question.(
  text: "Which of the following countries are considered Scandinavian?",
  points: 100,
  answers: [
    { text: "Sweden", correct: true },
    { text: "Denmark", correct: true },
    { text: "Finland", correct: false },
    { text: "Iceland", correct: false }
  ],
  topic: "Geography"
)

seed_question.(
  text: "Who wrote the play 'Hamlet'?",
  points: 100,
  answers: [
    { text: "Charles Dickens", correct: false },
    { text: "William Shakespeare", correct: true },
    { text: "Mark Twain", correct: false },
    { text: "Jane Austen", correct: false }
  ],
  topic: "Literature"
)

seed_question.(
  text: "Which of these are gases at room temperature?",
  points: 100,
  answers: [
    { text: "Oxygen", correct: true },
    { text: "Gold", correct: false },
    { text: "Mercury", correct: false },
    { text: "Nitrogen", correct: true }
  ],
  topic: "Chemistry"
)

seed_question.(
  text: "What is the capital city of Australia?",
  points: 200,
  answers: [
    { text: "Sydney", correct: false },
    { text: "Melbourne", correct: false },
    { text: "Canberra", correct: true },
    { text: "Brisbane", correct: false }
  ],
  topic: "Geography"
)

seed_question.(
  text: "Which of these famous artists are known for painting during the Renaissance period?",
  points: 200,
  answers: [
    { text: "Leonardo da Vinci", correct: true },
    { text: "Pablo Picasso", correct: false },
    { text: "Michelangelo", correct: true },
    { text: "Vincent van Gogh", correct: false }
  ],
  topic: "Art History"
)

seed_question.(
  text: "What is the chemical symbol for gold?",
  points: 300,
  answers: [
    { text: "Au", correct: true },
    { text: "Ag", correct: false },
    { text: "Fe", correct: false },
    { text: "Pb", correct: false }
  ],
  topic: "Chemistry"
)

seed_question.(
  text: "Which of these planets in our solar system have moons?",
  points: 300,
  answers: [
    { text: "Mercury", correct: false },
    { text: "Mars", correct: true },
    { text: "Venus", correct: false },
    { text: "Jupiter", correct: true }
  ],
  topic: "Astronomy"
)

seed_question.(
  text: "Which empire built the Colosseum in Rome?",
  points: 300,
  answers: [
    { text: "The Roman Empire", correct: true },
    { text: "The Greek Empire", correct: false },
    { text: "The Egyptian Empire", correct: false },
    { text: "The Ottoman Empire", correct: false }
  ],
  topic: "History"
)

seed_question.(
  text: "In music, which of these are considered string instruments?",
  points: 400,
  answers: [
    { text: "Violin", correct: true },
    { text: "Trumpet", correct: false },
    { text: "Flute", correct: false },
    { text: "Cello", correct: true }
  ],
  topic: "Music"
)

seed_question.(
  text: "What is the longest river in the world?",
  points: 400,
  answers: [
    { text: "The Amazon River", correct: true },
    { text: "The Nile River", correct: false },
    { text: "The Yangtze River", correct: false },
    { text: "The Mississippi River", correct: false }
  ],
  topic: "Geography"
)

seed_question.(
  text: "Which of these scientists won a Nobel Prize in Physics?",
  points: 500,
  answers: [
    { text: "Albert Einstein", correct: true },
    { text: "Marie Curie", correct: true },
    { text: "Charles Darwin", correct: false },
    { text: "Isaac Newton", correct: false }
  ],
  topic: "Science History"
)

seed_question.(
  text: "Which of these cities is located in Japan?",
  points: 500,
  answers: [
    { text: "Kyoto", correct: true },
    { text: "Seoul", correct: false },
    { text: "Beijing", correct: false },
    { text: "Bangkok", correct: false }
  ],
  topic: "Geography"
)

seed_question.(
  text: "Which of these are classified as mammals?",
  points: 600,
  answers: [
    { text: "Whale", correct: true },
    { text: "Shark", correct: false },
    { text: "Bat", correct: true },
    { text: "Penguin", correct: false }
  ],
  topic: "Biology"
)

seed_question.(
  text: "Who is the author of the novel '1984'?",
  points: 600,
  answers: [
    { text: "George Orwell", correct: true },
    { text: "Aldous Huxley", correct: false },
    { text: "Ray Bradbury", correct: false },
    { text: "J.R.R. Tolkien", correct: false }
  ],
  topic: "Literature"
)

seed_question.(
  text: "Which of these countries share a land border with Brazil?",
  points: 700,
  answers: [
    { text: "Argentina", correct: true },
    { text: "Chile", correct: false },
    { text: "Colombia", correct: true },
    { text: "Ecuador", correct: false }
  ],
  topic: "Geography"
)

seed_question.(
  text: "What is the primary language spoken in Brazil?",
  points: 700,
  answers: [
    { text: "Spanish", correct: false },
    { text: "Portuguese", correct: true },
    { text: "French", correct: false },
    { text: "English", correct: false }
  ],
  topic: "Language"
)

seed_question.(
  text: "Which of these historical figures was a President of the United States?",
  points: 800,
  answers: [
    { text: "Abraham Lincoln", correct: true },
    { text: "Benjamin Franklin", correct: false },
    { text: "Thomas Jefferson", correct: true },
    { text: "Winston Churchill", correct: false }
  ],
  topic: "History"
)

seed_question.(
  text: "What is the largest ocean on Earth?",
  points: 800,
  answers: [
    { text: "Atlantic Ocean", correct: false },
    { text: "Indian Ocean", correct: false },
    { text: "Pacific Ocean", correct: true },
    { text: "Arctic Ocean", correct: false }
  ],
  topic: "Geography"
)

seed_question.(
  text: "In Greek mythology, who was the god of the sea?",
  points: 900,
  answers: [
    { text: "Zeus", correct: false },
    { text: "Poseidon", correct: true },
    { text: "Hades", correct: false },
    { text: "Apollo", correct: false }
  ],
  topic: "Mythology"
)

seed_question.(
  text: "Which of these elements are noble gases?",
  points: 1000,
  answers: [
    { text: "Neon", correct: true },
    { text: "Oxygen", correct: false },
    { text: "Argon", correct: true },
    { text: "Chlorine", correct: false }
  ],
  topic: "Chemistry"
)
