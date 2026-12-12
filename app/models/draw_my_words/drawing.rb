module DrawMyWords
  class Drawing
    include Mongoid::Document
    include Mongoid::Timestamps

    field :room_id, type: BSON::ObjectId
    field :game_id, type: String
    field :turn, type: Integer
    field :player_id, type: String
    field :strokes, type: Array, default: []
    field :done, type: Boolean, default: false

    index({ room_id: 1, game_id: 1, turn: 1, player_id: 1 }, { unique: true })
  end
end
