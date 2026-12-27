require "test_helper"
require_relative "../schema"

class BoardStatsTest < ActiveSupport::TestCase
  setup do
    Rails.cache.clear
    @board = Board.create!(title: "Work")
    @calls = 0
    @compute = -> { @calls += 1 }
  end

  teardown { Board.delete_all }

  test "the first call computes the value and the next one reads it" do
    assert_equal [1, 1], [count, count]
    assert_equal 1, @calls
  end

  test "each record has its own entry, and a saved change starts a new one" do
    count
    Stats::BoardStats.count_for(Board.create!(title: "Home"), @compute)
    assert_equal 2, @calls
    travel(1.minute) { @board.touch }
    count
    assert_equal 3, @calls
  end

  test "the value is computed again after its time" do
    count
    travel(11.minutes) { count }

    assert_equal 2, @calls
  end

  test "structures, enums and maps come back equal" do
    first = Stats::BoardStats.report
    Board.create!(title: "Home")

    assert_equal "Work:0:none:+2 since May:2", first
    assert_equal first, Stats::BoardStats.report
    assert Stats::BoardStats.steady_after_the_cache?
  end

  test "a callback that returns early" do
    assert_equal %w[big small], [Stats::BoardStats.size(11), Stats::BoardStats.size(2)]
  end

  test "write, read, exist and delete" do
    assert Stats::BoardStats.remember(4)
    assert Stats::BoardStats.forget
    assert_nil Rails.cache.read("boards/card_count")
  end

  private

  def count
    Stats::BoardStats.count_for(@board, @compute)
  end
end
