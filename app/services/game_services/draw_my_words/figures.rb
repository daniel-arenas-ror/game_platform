module GameServices
  class DrawMyWords < Base
    # The secret pictures, built from random parts so they rarely repeat: a house gets its own number,
    # size and shape of windows, door side, colours and extras (chimney, flag, fence…). Only colours
    # the players can pick on their phones are used, and the picture is 4:3 like their canvas.
    #
    #   easy   — one big object, at most one extra
    #   medium — one object, two extras, a sun, cloud or grass behind
    #   hard   — two or three objects side by side, two or three extras each, more scenery
    class Figures
      DIFFICULTIES = %w[easy medium hard].freeze
      WIDTH  = 400
      HEIGHT = 300
      INK    = "#111827"
      WHITE  = "#ffffff"
      GLASS  = "#bfdbfe"
      COLORS = {
        "red" => "#ef4444", "orange" => "#f97316", "yellow" => "#facc15", "green" => "#22c55e",
        "blue" => "#3b82f6", "purple" => "#a855f7", "brown" => "#92400e"
      }.freeze

      LEVELS = {
        "easy"   => { objects: 1..1, extras: 0..1, scenery: 0 },
        "medium" => { objects: 1..1, extras: 2..2, scenery: 1 },
        "hard"   => { objects: 2..3, extras: 2..3, scenery: 2 }
      }.freeze
      OBJECTS = %w[house tree vehicle boat animal snowman flower].freeze
      # Where each object's 100×100 box goes: [x, y, scale]. Every object stands on y = 100.
      SLOTS = {
        "easy"   => { 1 => [ [ 70, 20, 2.6 ] ] },
        "medium" => { 1 => [ [ 95, 75, 2.1 ] ] },
        "hard"   => { 2 => [ [ 25, 125, 1.6 ], [ 215, 125, 1.6 ] ],
                      3 => [ [ 8, 165, 1.2 ], [ 140, 165, 1.2 ], [ 272, 165, 1.2 ] ] }
      }.freeze
      SPECIES = {
        "cat" => %w[pointy long], "dog" => %w[floppy short], "rabbit" => %w[long puff],
        "bear" => %w[round puff], "mouse" => %w[big thin], "fox" => %w[pointy bushy]
      }.freeze

      def self.generate(difficulty = "medium", random: Random.new)
        new(difficulty, random).generate
      end

      def initialize(difficulty, random)
        @difficulty = DIFFICULTIES.include?(difficulty) ? difficulty : "medium"
        @random     = random
      end

      # { "category" => "house+tree", "svg_code" => "<svg…>", "traits" => { difficulty, objects, scenery } }
      def generate
        level   = LEVELS[@difficulty]
        kinds   = OBJECTS.sample(@random.rand(level[:objects]), random: @random)
        objects = []
        drawn   = kinds.zip(SLOTS[@difficulty][kinds.size]).map do |kind, (x, y, scale)|
          traits, svg = draw(kind, @random.rand(level[:extras]))
          objects << traits
          %(<g transform="translate(#{x} #{y}) scale(#{scale})">#{svg}</g>)
        end
        scenery = (@difficulty == "hard" ? %w[sun clouds grass mountains] : %w[sun clouds grass]).sample(level[:scenery], random: @random)

        svg = %(<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 #{WIDTH} #{HEIGHT}">) +
              rect(0, 0, WIDTH, HEIGHT, WHITE) +
              %(<g stroke="#{INK}" stroke-width="3" stroke-linejoin="round" stroke-linecap="round">#{scenery.map { send(:"scenery_#{_1}") }.join}</g>) +
              %(<g stroke="#{INK}" stroke-width="1.6" stroke-linejoin="round" stroke-linecap="round">#{drawn.join}</g></svg>)
        { "category" => kinds.join("+"), "svg_code" => svg,
          "traits" => { "difficulty" => @difficulty, "objects" => objects, "scenery" => scenery } }
      end

      # One object in a 100×100 box with `extras` optional parts: [traits, svg].
      def draw(kind, extras)
        send(kind, extras)
      end

      private

      # ── Objects ──────────────────────────────────────────────────────────────

      def house(extras)
        extra  = extras_from(%w[chimney flag fence flowers], extras)
        wall, roof, door, more = colors(4)
        pointed = pick([ true, false ])
        door_at = pick(%w[left middle right])
        windows = @random.rand(1..(extras.zero? ? 2 : 4))
        size    = pick([ 10, 16 ])
        round   = pick([ true, false ])
        parts   = []

        if extra.include?("chimney")
          parts << rect(64, pointed ? 18 : 22, 10, 20, hex("brown"))
          parts << [ [ 69, 13, 3 ], [ 73, 7, 4 ], [ 79, 1, 5 ] ].map { |cx, cy, r| circle(cx, cy, r, "#d1d5db", %( stroke="none")) }.join
        end
        parts << (pointed ? poly("8,47 50,12 92,47", hex(roof)) : rect(10, 35, 80, 12, hex(roof)))
        parts << rect(15, 45, 70, 55, hex(wall))
        door_x = { "left" => 22, "middle" => 42, "right" => 62 }[door_at]
        parts << rect(door_x, 72, 16, 28, hex(door)) << circle(door_x + 12, 87, 1.5, hex("yellow"))
        slots = [ [ 22, 50 ], [ 62, 50 ], [ 42, 50 ], [ 22, 74 ], [ 62, 74 ] ].reject { |x, y| y == 74 && x == door_x }
        slots.sample(windows, random: @random).each { |x, y| parts << window(x + (16 - size) / 2.0, y + (16 - size) / 2.0, size, round) }
        if extra.include?("flag")
          top = pointed ? [ 50, 12 ] : [ 80, 35 ]
          parts << line(top[0], top[1], top[0], top[1] - 18) << poly("#{top[0]},#{top[1] - 18} #{top[0] + 14},#{top[1] - 14} #{top[0]},#{top[1] - 10}", hex(more))
        end
        if extra.include?("fence")
          [ [ 0, 12 ], [ 88, 100 ] ].each do |from, to|
            (from..to).step(6).each { |x| parts << rect(x, 86, 4, 14, WHITE) }
            parts << line(from, 91, to + 4, 91)
          end
        end
        parts << [ 20, 30, 70, 80 ].map { |x| circle(x, 97, 3, hex(more)) }.join if extra.include?("flowers")

        [ { "kind" => "house", "wall" => wall, "roof" => roof, "roof_shape" => pointed ? "pointed" : "flat", "door" => door_at,
            "windows" => windows, "window_size" => size == 10 ? "small" : "big", "window_shape" => round ? "round" : "square",
            "extras" => extra }, parts.join ]
      end

      def window(x, y, size, round)
        if round
          r = size / 2.0
          circle(x + r, y + r, r, GLASS) + line(x, y + r, x + size, y + r, INK, 1)
        else
          rect(x, y, size, size, GLASS) + line(x + size / 2.0, y, x + size / 2.0, y + size, INK, 1) + line(x, y + size / 2.0, x + size, y + size / 2.0, INK, 1)
        end
      end

      def tree(extras)
        extra  = extras_from(%w[fruit bird swing hole], extras)
        crown  = pick(%w[round pine cloud])
        leaves = pick(%w[green green orange yellow])
        fruit, bird, seat = colors(3, except: [ leaves ])
        parts  = [ rect(43, 60, 14, 40, hex("brown")) ]

        parts << rect(18, 68, 27, 4, hex("brown")) << line(22, 72, 22, 92) << line(38, 72, 38, 92) << rect(18, 92, 24, 3, hex(seat)) if extra.include?("swing")
        parts << case crown
        when "round" then circle(50, 36, 30, hex(leaves))
        when "pine"  then [ "18,66 50,32 82,66", "23,48 50,16 77,48", "28,30 50,0 72,30" ].map { poly(_1, hex(leaves)) }.join
        else [ [ 34, 42, 20 ], [ 66, 42, 20 ], [ 50, 24, 22 ] ].map { |x, y, r| circle(x, y, r, hex(leaves)) }.join
        end
        parts << ellipse(50, 78, 3, 4, INK) if extra.include?("hole")
        if extra.include?("fruit")
          count = @random.rand(3..6)
          [ [ 38, 30 ], [ 60, 26 ], [ 48, 44 ], [ 30, 46 ], [ 66, 44 ], [ 52, 16 ] ].first(count).each { |x, y| parts << circle(x, y, 3.5, hex(fruit)) }
        end
        parts << ellipse(74, 6, 7, 5, hex(bird)) << poly("80,5 86,6 80,8", hex("orange")) << circle(76, 4, 1, INK) if extra.include?("bird")

        [ { "kind" => "tree", "crown" => crown, "leaves" => leaves, "extras" => extra }, parts.join ]
      end

      def vehicle(extras)
        extra = extras_from(%w[stripe roof_rack headlights flag], extras)
        type  = pick(%w[car bus truck])
        body, other, stripe, rack = colors(4)
        radius = pick([ 8, 12 ])
        parts  = []

        case type
        when "car"
          parts << poly("25,57 35,37 68,37 78,57", hex(body)) << rect(8, 57, 84, 28, hex(body), %( rx="8"))
          parts << poly("31,55 38,41 50,41 50,55", GLASS) << poly("54,55 54,41 65,41 72,55", GLASS)
          wheels = [ 28, 72 ]
        when "bus"
          parts << rect(6, 30, 88, 55, hex(body), %( rx="6"))
          @random.rand(3..4).times { |i| parts << rect(12 + i * 18, 38, 12, 12, GLASS) }
          wheels = [ 24, 76 ]
        else
          parts << rect(6, 30, 54, 55, hex(other)) << rect(62, 42, 30, 43, hex(body), %( rx="4")) << rect(70, 48, 16, 14, GLASS)
          wheels = [ 18, 44, 78 ]
        end
        parts << rect(type == "truck" ? 6 : 8, 66, type == "truck" ? 54 : 84, 5, hex(stripe)) if extra.include?("stripe")
        if extra.include?("roof_rack")
          parts << { "car" => rect(36, 30, 32, 7, hex(rack)), "bus" => rect(22, 23, 50, 7, hex(rack)), "truck" => rect(12, 23, 40, 7, hex(rack)) }[type]
        end
        parts << circle(90, 70, 3.5, hex("yellow")) if extra.include?("headlights")
        if extra.include?("flag")
          base = { "car" => 30, "bus" => 30, "truck" => 42 }[type]
          parts << line(86, base, 86, base - 18) << poly("86,#{base - 18} 98,#{base - 14} 86,#{base - 10}", hex(rack))
        end
        wheels.each { |x| parts << circle(x, 100 - radius, radius, INK) << circle(x, 100 - radius, radius * 0.4, "#d1d5db") }

        [ { "kind" => "vehicle", "type" => type, "color" => body, "wheels" => wheels.size, "wheel_size" => radius == 8 ? "small" : "big",
            "extras" => extra }, parts.join ]
      end

      def boat(extras)
        extra = extras_from(%w[flag waves portholes stripe], extras)
        hull, sail, sail2, more = colors(4)
        sails = extras.zero? ? 1 : @random.rand(1..2)
        parts = [ line(50, 70, 50, 8, INK, 3), poly("52,12 52,64 86,64", hex(sail)) ]

        parts << poly("48,24 48,64 20,64", hex(sail2)) if sails == 2
        parts << poly("50,8 64,12 50,16", hex(more)) if extra.include?("flag")
        parts << poly("8,70 92,70 80,92 20,92", hex(hull))
        parts << rect(14, 74, 72, 5, hex(more)) if extra.include?("stripe")
        @random.rand(2..3).then { |n| n.times { |i| parts << circle(32 + i * 18, 84, 3.5, GLASS) } } if extra.include?("portholes")
        parts << curve("M0 97 Q 12 91 25 97 T 50 97 T 75 97 T 100 97", hex("blue"), 3) if extra.include?("waves")

        [ { "kind" => "boat", "hull" => hull, "sails" => sails, "extras" => extra }, parts.join ]
      end

      def animal(extras)
        extra   = extras_from(%w[pattern head neck], extras)
        species = pick(SPECIES.keys)
        ears, tail = SPECIES[species]
        fur     = species == "fox" ? "orange" : pick(COLORS.keys)
        accent  = pick(COLORS.keys - [ fur ])
        pattern = pick(%w[spots stripes]) if extra.include?("pattern")
        head    = pick(%w[hat bow]) if extra.include?("head")
        neck    = pick(%w[scarf collar]) if extra.include?("neck")
        color   = hex(fur)
        parts   = []

        parts << case tail
        when "long"  then curve("M18 62 Q 0 50 6 34", color, 5)
        when "short" then curve("M18 60 L 6 52", color, 5)
        when "puff"  then circle(14, 60, 6, color)
        when "thin"  then curve("M18 66 Q 2 72 4 88", INK, 1.6)
        else ellipse(10, 50, 7, 15, color, %( transform="rotate(-25 10 50)"))
        end
        [ 22, 32, 52, 62 ].each { |x| parts << rect(x, 76, 7, 24, color) }
        parts << ellipse(45, 66, 30, 18, color)
        parts << [ [ 34, 62, 4 ], [ 48, 72, 5 ], [ 58, 59, 3 ], [ 26, 70, 3 ] ].map { |x, y, r| circle(x, y, r, hex(accent)) }.join if pattern == "spots"
        parts << [ 30, 40, 50, 60 ].map { |x| line(x, 54, x, 78, hex(accent), 3) }.join if pattern == "stripes"
        parts << case ears
        when "long"  then ellipse(68, 18, 4, 14, color) + ellipse(80, 18, 4, 14, color)
        when "round" then circle(62, 31, 6, color) + circle(86, 31, 6, color)
        when "big"   then circle(60, 30, 9, color) + circle(88, 30, 9, color)
        else ""
        end
        parts << circle(74, 44, 16, color)
        parts << poly("62,36 63,18 72,30", color) + poly("76,30 85,18 86,36", color) if ears == "pointy"
        parts << ellipse(60, 47, 5, 10, color) + ellipse(88, 47, 5, 10, color) if ears == "floppy"
        parts << circle(69, 42, 2, INK) << circle(80, 42, 2, INK) << circle(74.5, 49, 2, INK)
        parts << line(78, 50, 92, 47, INK, 0.8) << line(78, 52, 92, 54, INK, 0.8) if %w[cat mouse].include?(species)
        parts << rect(64, 16, 20, 14, hex(accent)) << rect(60, 28, 28, 3, hex(accent)) if head == "hat"
        parts << poly("66,24 74,28 66,32", hex(accent)) << poly("82,24 74,28 82,32", hex(accent)) << circle(74, 28, 2, hex(accent)) if head == "bow"
        parts << rect(60, 56, 26, 6, hex(accent), %( rx="3")) << rect(64, 60, 6, 13, hex(accent)) if neck == "scarf"
        parts << rect(62, 57, 23, 4, hex(accent)) << circle(73.5, 63, 2.5, hex("yellow")) if neck == "collar"

        [ { "kind" => "animal", "species" => species, "color" => fur, "pattern" => pattern, "head" => head, "neck" => neck,
            "extras" => extra }, parts.join ]
      end

      def snowman(extras)
        extra = extras_from(%w[hat scarf broom earmuffs], extras)
        hat, scarf, muffs = colors(3)
        balls   = extras.zero? ? 2 : pick([ 2, 3 ])
        buttons = @random.rand(2..4)
        head_y, head_r = balls == 3 ? [ 20, 11 ] : [ 30, 15 ]
        parts = []

        parts << line(22, 62, 4, 50, hex("brown"), 2.5) << line(78, 62, 96, 50, hex("brown"), 2.5)
        if extra.include?("broom")
          parts << line(92, 100, 92, 40, hex("brown"), 2.5) << poly("86,100 98,100 95,86 89,86", hex("yellow"))
        end
        parts << (balls == 3 ? circle(50, 76, 22, WHITE) + circle(50, 46, 15, WHITE) : circle(50, 72, 26, WHITE))
        parts << circle(50, head_y, head_r, WHITE)
        parts << circle(45, head_y - 2, 1.8, INK) << circle(55, head_y - 2, 1.8, INK) << poly("50,#{head_y + 1} 62,#{head_y + 3} 50,#{head_y + 5}", hex("orange"))
        button_ys = balls == 3 ? [ 40, 50, 66, 78 ] : [ 58, 68, 78, 88 ]
        button_ys.first(buttons).each { |y| parts << circle(50, y, 2, INK) }
        neck = head_y + head_r - 2
        parts << rect(36, neck, 28, 6, hex(scarf), %( rx="3")) << rect(56, neck + 4, 6, 14, hex(scarf)) if extra.include?("scarf")
        if extra.include?("hat")
          top = head_y - head_r
          parts << rect(40, top - 14, 20, 16, hex(hat)) << rect(35, top, 30, 3, hex(hat))
        end
        if extra.include?("earmuffs")
          parts << curve("M#{50 - head_r} #{head_y} Q 50 #{head_y - head_r - 8} #{50 + head_r} #{head_y}", hex(muffs), 2.5)
          parts << circle(50 - head_r, head_y, 4, hex(muffs)) << circle(50 + head_r, head_y, 4, hex(muffs))
        end

        [ { "kind" => "snowman", "balls" => balls, "buttons" => buttons, "extras" => extra }, parts.join ]
      end

      def flower(extras)
        extra  = extras_from(%w[pot leaves bee second_flower], extras)
        petal, middle, pot, second = colors(4)
        petals = @random.rand(4..8)
        parts  = []

        parts << line(50, 40, 50, extra.include?("pot") ? 78 : 100, hex("green"), 3)
        parts << ellipse(41, 66, 4, 9, hex("green"), %( transform="rotate(-45 41 66)")) << ellipse(59, 58, 4, 9, hex("green"), %( transform="rotate(45 59 58)")) if extra.include?("leaves")
        parts << flower_head(50, 32, 1, petals, petal, middle)
        if extra.include?("second_flower")
          parts << line(80, 64, 80, 100, hex("green"), 2) << flower_head(80, 58, 0.6, @random.rand(4..8), second, middle)
        end
        parts << poly("34,78 66,78 62,100 38,100", hex(pot)) << rect(32, 74, 36, 6, hex(pot)) if extra.include?("pot")
        if extra.include?("bee")
          parts << ellipse(16, 18, 6, 4, WHITE, %( stroke-width="1")) << ellipse(16, 26, 8, 5, hex("yellow")) << line(14, 21.5, 14, 30.5, INK, 1.5) << line(19, 21.5, 19, 30.5, INK, 1.5)
        end

        [ { "kind" => "flower", "petals" => petals, "petal_color" => petal, "extras" => extra }, parts.join ]
      end

      def flower_head(cx, cy, scale, petals, petal, middle)
        petal_svg = petals.times.map do |i|
          ellipse(cx, cy - 13 * scale, 6 * scale, 10 * scale, hex(petal), %( transform="rotate(#{(360.0 * i / petals).round(1)} #{cx} #{cy})"))
        end
        petal_svg.join + circle(cx, cy, 7 * scale, hex(middle))
      end

      # ── Scenery (whole-picture coordinates, behind the objects) ──────────────

      def scenery_sun = circle(352, 50, 26, hex("yellow"))

      def scenery_clouds
        x = @difficulty == "hard" ? pick([ 70, 190 ]) : 62
        [ [ x - 24, 52, 20 ], [ x, 42, 26 ], [ x + 26, 52, 19 ] ].map { |cx, cy, r| circle(cx, cy, r, WHITE) }.join
      end

      def scenery_grass = rect(0, 280, WIDTH, 20, hex("green"))

      def scenery_mountains
        color = hex(pick(%w[blue purple brown]))
        poly("-10,290 70,190 150,290", color) + poly("130,290 220,175 310,290", color) + poly("270,290 345,200 420,290", color)
      end

      # ── Helpers ──────────────────────────────────────────────────────────────

      def extras_from(list, count) = list.sample(count, random: @random)

      def colors(count, except: [])
        names = (COLORS.keys - except).shuffle(random: @random)
        Array.new(count) { |i| names[i % names.size] }
      end

      def pick(list) = list.sample(random: @random)

      def hex(name) = COLORS.fetch(name)

      def rect(x, y, w, h, fill, extra = "") = %(<rect x="#{x}" y="#{y}" width="#{w}" height="#{h}" fill="#{fill}"#{extra}/>)

      def circle(cx, cy, r, fill, extra = "") = %(<circle cx="#{cx}" cy="#{cy}" r="#{r}" fill="#{fill}"#{extra}/>)

      def ellipse(cx, cy, rx, ry, fill, extra = "") = %(<ellipse cx="#{cx}" cy="#{cy}" rx="#{rx}" ry="#{ry}" fill="#{fill}"#{extra}/>)

      def poly(points, fill) = %(<polygon points="#{points}" fill="#{fill}"/>)

      def line(x1, y1, x2, y2, color = INK, width = 1.6) = %(<line x1="#{x1}" y1="#{y1}" x2="#{x2}" y2="#{y2}" stroke="#{color}" stroke-width="#{width}"/>)

      def curve(d, color, width) = %(<path d="#{d}" fill="none" stroke="#{color}" stroke-width="#{width}"/>)
    end
  end
end
