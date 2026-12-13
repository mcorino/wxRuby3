# Copyright (c) 2023 M.J.N. Corino, The Netherlands
#
# This software is released under the MIT license.

###
# wxRuby3 wxWidgets interface director
###

require_relative './ctrl_with_items'

module WXRuby3

  class Director

    class BitmapComboBox < ControlWithItems

      include Typemap::ComboPopup # for generic impl

      def setup
        super
        if Config.instance.features_set?('WXOSX')
          # inheritance for the generic implementation deviates from the native
          # versions
          spec.override_inheritance_chain('wxBitmapComboBox',
                                          %w[wxOwnerDrawnComboBox
                                             wxComboCtrl
                                             wxControl
                                             wxWindow
                                             wxEvtHandler
                                             wxObject])
        else
          setup_ctrl_with_items('wxBitmapComboBox')
          spec.override_inheritance_chain('wxBitmapComboBox',
                                          %w[wxComboBox
                                             wxControlWithItems
                                             wxControl
                                             wxWindow
                                             wxEvtHandler
                                             wxObject])
        end
        if Config.instance.wx_version_check('3.3.0') <= 0
          spec.ignore 'wxBitmapComboBox::Insert(const wxString &, const wxBitmap &, unsigned int, void *)',
                      'wxBitmapComboBox::Append(const wxString &, const wxBitmap &, void *)'
        end
        if Config.instance.features_set?('WXOSX')
          # not documented but inherited from wxComboCtrl in case of the generic implementation
          spec.extend_interface 'wxBitmapComboBox',
                                'void SetPopupMaxHeight(int height)',
                                'void SetPopupMinWidth(int width)',
                                visibility: 'public'
        end
        spec.map_apply 'long * OUTPUT' => [ 'long *from', 'long *to' ]
      end

    end # class BitmapComboBox

  end # class Director

end # module WXRuby3
