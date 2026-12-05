# Copyright (c) 2023 M.J.N. Corino, The Netherlands
#
# This software is released under the MIT license.

module Wx

  module DVW

    class DataViewCtrl < Wx::Control

      def _set_dnd_data_object(obj)
        @dnd_data_object = obj # makes sure this is marked for GC as long as this window is alive
      end
      protected :_set_dnd_data_object

    end

  end

end
