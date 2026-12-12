class GameFactory
  def self.build(room)
    case room.game.code.downcase
    when 'fisherman'
      GameServices::Fisherman.new(room)
    when 'how_want_be_billionare'
      GameServices::HowWantBeBillionare.new(room)
    when 'battle_city'
      GameServices::BattleCity.new(room)
    when 'guess_the_color'
      GameServices::GuessTheColor.new(room)
    when 'count_birds'
      GameServices::CountBirds.new(room)
    when 'sequence_memory'
      GameServices::SequenceMemory.new(room)
    when 'submarine_combat'
      GameServices::SubmarineCombat.new(room)
    when 'mind_match'
      GameServices::MindMatch.new(room)
    when 'soup_of_numbers'
      GameServices::SoupOfNumbers.new(room)
    when 'matching_pairs'
      GameServices::MatchingPairs.new(room)
    when 'doodle_dash'
      GameServices::DoodleDash.new(room)
    when 'haunted_house'
      GameServices::HauntedHouse.new(room)
    when 'monster_mash'
      GameServices::MonsterMash.new(room)
    when 'character_hunt'
      GameServices::CharacterHunt.new(room)
    when 'tug_of_war'
      GameServices::TugOfWar.new(room)
    when 'color_chain'
      GameServices::ColorChain.new(room)
    when "letter_wheel"
      GameServices::LetterWheel.new(room)
    when "crowd_says"
      GameServices::CrowdSays.new(room)
    when "count_up"
      GameServices::CountUp.new(room)
    when "draw_impostor"
      GameServices::DrawImpostor.new(room)
    when "draw_my_words"
      GameServices::DrawMyWords.new(room)
    when 'impostor'
      ## TODO
    else
      raise "Game logic not implemented for: #{room.game.name}"
    end
  end
end
