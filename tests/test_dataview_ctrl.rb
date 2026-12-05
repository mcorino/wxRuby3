# Copyright (c) 2023 M.J.N. Corino, The Netherlands
#
# This software is released under the MIT license.

require_relative './lib/wxframe_runner'

class DataViewListCtrlTests < WxRuby::Test::GUITests

  def setup
    super
    @dvlist = Wx::DVW::DataViewListCtrl.new(frame_win)

    @dvlist.append_toggle_column("Toggle")
    @dvlist.append_text_column("Text")

    @dvlist.append_item([true, 'row 1'])

    @dvlist.append_item([false, 'row 2'])
  end

  def teardown
    @dvlist.destroy
    super
  end

  attr_reader :dvlist
  
  def test_basic
    assert_equal(2, dvlist.get_item_count)
    assert_equal(2, dvlist.get_column_count)

    assert_true(dvlist.get_toggle_value(0, 0))
    assert_equal('row 1', dvlist.get_text_value(0,1))
    assert_false(dvlist.get_toggle_value(1, 0))
    assert_equal('row 2', dvlist.get_text_value(1,1))
  end

  def test_mutate
    assert_equal(2, dvlist.get_item_count)
    assert_equal(2, dvlist.get_column_count)

    dvlist.append_item([true, 'row 3'])

    assert_equal(3, dvlist.get_item_count)

    dvlist.prepend_item([false, 'row 0'])

    assert_equal(4, dvlist.get_item_count)

    assert_true(dvlist.get_toggle_value(1, 0))
    assert_equal('row 1', dvlist.get_text_value(1,1))

    dvlist.delete_item(2)

    assert_equal(3, dvlist.get_item_count)

    assert_true(dvlist.get_toggle_value(2, 0))
    assert_equal('row 3', dvlist.get_text_value(2,1))

    dvlist.insert_item(2, [false, 'new row 2'])

    assert_false(dvlist.get_toggle_value(2, 0))
    assert_equal('new row 2', dvlist.get_text_value(2,1))
  end

end
