# Copyright (c) 2023 M.J.N. Corino, The Netherlands
#
# This software is released under the MIT license.

module Wx

  module DVW

    class DataViewEvent < Wx::NotifyEvent

      # implement overloads to handle keeping the assigned DnD data object safe inside the
      # associated DataViewCtrl

      wx_set_data_object = self.instance_method(:set_data_object)
      wx_redefine_method :set_data_object do |obj|
        self.get_event_object.__send__(:_set_dnd_data_object, obj) if self.get_event_object
        wx_set_data_object.bind(self).call(obj)
      end
      alias :data_object= :set_data_object

      # this will normally never be used in wxRuby3 but still...
      wx_set_event_object = self.instance_method(:set_event_object)
      wx_redefine_method :set_event_object do |evt_obj|
        raise ArgumentError, 'needs Wx::DVW::DataViewCtrl' unless Wx::DVW::DataViewCtrl === evt_obj
        if self.get_data_object
          old_evt_obj = self.get_event_object
          obj.__send__(:_set_dnd_data_object, self.get_data_object)
          old_evt_obj.__send__(:_set_dnd_data_object, nil) if old_evt_obj != obj
        end
        wx_set_event_object.bind(self).call(evt_obj)
      end

    end

  end

end
