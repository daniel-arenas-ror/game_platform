require "test_helper"

# The lookups every game makes many times a second need an index (production had none and slowed
# down as rooms piled up). Production gets them with `bin/rails db:mongoid:create_indexes`.
class IndexesTest < ActiveSupport::TestCase
  def keys(model) = model.index_specifications.map(&:key)

  test "rooms are found by code through a unique index" do
    spec = Room.index_specifications.find { _1.key == { code: 1 } }
    assert spec, "Room needs an index on code"
    assert spec.options[:unique]
  end

  test "a room's players are found through an index" do
    assert_includes keys(Player), { room_id: 1 }
  end
end
