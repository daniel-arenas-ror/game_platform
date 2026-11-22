# Solo play (one screen, /solo-games) and the weekly challenge built on it. The phone runs the game;
# this module holds the rules the server checks a challenge score against:
#
# - The sequence comes from a seed (mulberry32), so everyone in a challenge gets the same one.
#   The JS copy (phase 2) must give the same numbers: test/fixtures/files/solo_sequences.json.
# - You play until the first mistake or until a round's time runs out. Every round you finish
#   scores round × POINTS_PER_ROUND, plus a speed bonus of up to the same again, lower the slower.
module SoloGames
  # Per game: how many symbols a step can be (cells or colours) and the sequence length in round 1.
  GAMES = {
    "sequence_memory" => { symbols: 16, start_length: 1 }, # the 4×4 grid
    "color_chain"     => { symbols: GameServices::ColorChain::COLORS.size, start_length: 3 }
  }.freeze

  MAX_ROUNDS       = 100
  POINTS_PER_ROUND = 10
  BASE_MS          = 1_000 # time to repeat a sequence: BASE_MS + MS_PER_STEP per step
  MS_PER_STEP      = 1_500
  MIN_MS_PER_STEP  = 150   # faster than this is not a person tapping

  module_function

  def game?(code)
    GAMES.key?(code.to_s)
  end

  # What the solo page's JS needs (controllers/solo/rules.js), so the numbers live only here.
  def rules(code)
    GAMES.fetch(code).merge(max_rounds: MAX_ROUNDS, points_per_round: POINTS_PER_ROUND,
                            base_ms: BASE_MS, ms_per_step: MS_PER_STEP)
  end

  # The sequence length in a round (1-based).
  def length(code, round)
    GAMES.fetch(code)[:start_length] + round - 1
  end

  # The first `count` steps of a seed's sequence: indexes into the game's cells or colours.
  def sequence(code, seed, count)
    symbols = GAMES.fetch(code)[:symbols]
    random  = mulberry32(seed)
    Array.new(count) { (random.call * symbols).floor }
  end

  # Milliseconds a player has to repeat a sequence of this length.
  def allowed_ms(length)
    BASE_MS + MS_PER_STEP * length
  end

  def round_points(round, length, ms)
    top   = round * POINTS_PER_ROUND
    bonus = (top * (1 - ms.to_f / allowed_ms(length))).round.clamp(0, top)
    top + bonus
  end

  # Total score for the rounds a player finished, given the milliseconds each one took.
  def score(code, times_ms)
    times_ms.each_with_index.sum { |ms, i| round_points(i + 1, length(code, i + 1), ms) }
  end

  # Nil when the finished rounds could have been played by a person, else why not.
  def implausible(code, times_ms)
    return "no rounds" unless times_ms.is_a?(Array) && times_ms.any?
    return "too many rounds" if times_ms.size > MAX_ROUNDS
    return "bad time" unless times_ms.all? { _1.is_a?(Integer) }

    times_ms.each_with_index do |ms, i|
      steps = length(code, i + 1)
      return "round #{i + 1} too fast" if ms < steps * MIN_MS_PER_STEP
      return "round #{i + 1} too slow" if ms > allowed_ms(steps)
    end
    nil
  end

  # A seeded generator of floats in [0, 1): mulberry32, the same 32-bit steps as in JavaScript.
  def mulberry32(seed)
    mask = 0xFFFFFFFF
    imul = ->(a, b) { (a * b) & mask }
    a = seed.to_i & mask
    lambda do
      a = (a + 0x6D2B79F5) & mask
      t = imul.(a ^ (a >> 15), a | 1)
      t = ((t + imul.(t ^ (t >> 7), t | 61)) & mask) ^ t
      ((t ^ (t >> 14)) & mask) / 4_294_967_296.0
    end
  end
end
