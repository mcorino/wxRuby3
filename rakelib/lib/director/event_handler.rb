# Copyright (c) 2023 M.J.N. Corino, The Netherlands
#
# This software is released under the MIT license.

###
# wxRuby3 wxWidgets interface director
###

module WXRuby3

  class Director

    class EvtHandler < Director

      include Typemap::ClientData

      def setup
        super
        # update generated code for all event handlers
        spec.post_processors << :update_evthandler
        if spec.module_name == 'wxEvtHandler'
          # fully ignore
          spec.ignore(
              'wxEvtHandler::Connect',
              'wxEvtHandler::Disconnect')
          spec.ignore(%w[wxEVT_HOTKEY])
          spec.ignore(%w[wxEvtHandler::SetClientData wxEvtHandler::GetClientData])
          # Do not see much point in allowing/supporting this to be overridden when we
          # have TryBefore and TryAfter to handle this much cleaner
          spec.no_proxy 'wxEvtHandler::ProcessEvent'
          spec.regard('wxEvtHandler::ProcessEvent', regard_doc: false) # we provide customized docs
          # Do not see much use for allowing overrides for these either as wxWidgets do not either
          spec.no_proxy 'wxEvtHandler::QueueEvent',
                        'wxEvtHandler::AddPendingEvent'
          # Do not see much point in allowing/supporting these to be overridden
          spec.no_proxy 'wxEvtHandler::SetNextHandler',
                        'wxEvtHandler::SetPreviousHandler'
          # no doc for set_previous_handler
          spec.regard('wxEvtHandler::SetPreviousHandler', regard_doc: false)
          # make SWIG aware of these
          spec.regard 'wxEvtHandler::TryBefore', 'wxEvtHandler::TryAfter'
          # Special type mapping for wxEvtHandler::QueueEvent which assumes ownership of the C++ event.
          # We need to disown Ruby with respect to the C++ event object but remain tracking the pair to keep
          # the Ruby event object alive.
          spec.disown 'wxEvent *event'
          spec.map 'wxEvent *event' => 'Wx::Event' do
            add_header_code 'WXRUBY_EXPORT bool wxRuby_Is_RubyEvent(wxEvent* wx_event);'
            # Due to the fact that QueueEvent takes ownership of the event object and the fact that wxRuby3
            # tracks event objects we need some special handling.
            # As WxW defined system events are not extensible in wxRuby3 need to have tracking removed and the
            # Ruby object unlinked as WxW will take care of removing the C++ object later on and that will invalidate
            # the tracking register.
            # User defined events however need to maintain their tracking register as we need to keep
            # the state of the linked Ruby objects. As WxW will clean up later we can however release ownership.
            map_in code: <<~__CODE
              $1 = (wxEvent*)WXRUBY_WRAPPER_DATA_PTR($input);
              if (!wxRuby_Is_RubyEvent($1))
              {
                SWIG_RubyUnlinkObjects((void*)$1);
                wxRuby_RemoveTracking((void*)$1);
              }
              else
              {
                // no need to do anything as c++ dtor will untrack/unlink
                WXRUBY_WRAPPER_DATA_DFREE_RESET($input);
              }
              __CODE
          end

          # add special mapping for event filters so we can accept the app instance as well
          # although Wx::App is not derived from Wx::EventFilter in wxRuby (no multiple inheritance)
          spec.map 'wxEventFilter*' => 'Wx::EventFilter,Wx::App' do
            map_in code: <<~__CODE
              int res = SWIG_ERROR; 
              void *argp = 0;
              if (rb_obj_is_kind_of($input, ((swig_class*)SWIGTYPE_p_wxEventFilter->clientdata)->klass))
              {
                res = SWIG_ConvertPtr($input, &argp, SWIGTYPE_p_wxEventFilter, 0);  
                if (SWIG_IsOK(res)) $1 = reinterpret_cast< wxEventFilter * >(argp);
              }
              else
              {
                VALUE app_klass = rb_eval_string("Wx::App");
                if (rb_obj_is_kind_of($input, app_klass))
                {
                  res = SWIG_ConvertPtr($input, &argp, wxRuby_GetSwigTypeForClass(app_klass), 0);
                  if (SWIG_IsOK(res)) $1 = reinterpret_cast< wxApp * >(argp);
                }
              }
              if (!SWIG_IsOK(res)) 
              {
                SWIG_exception_fail(SWIG_ArgError(res), Ruby_Format_TypeError( "", "wxEventFilter *","$symname", 1, $input)); 
              }
              __CODE
          end
          spec.add_header_code <<~__HEREDOC
              // custom subclass for Ruby (derived) instances to cleanup event handler procs on destruction 
              class wxRubyEvtHandler : public wxEvtHandler
              {
              public:
                wxRubyEvtHandler() : wxEvtHandler() {}
                virtual ~wxRubyEvtHandler()
                {
                  wxRuby_ReleaseEvtHandlerProcs(this); 
                }
              };
          
            __HEREDOC
          # make Ruby director and wrappers use custom implementation
          spec.use_class_implementation('wxEvtHandler', 'wxRubyEvtHandler')
          spec.add_runtime_code <<~__HEREDOC
            WXRUBY_TRACE_GUARD(WxRubyTraceEventHandlers, "EVENTS_HANDLER");
            
            static swig_class wxRuby_GetSwigClassWxEvtHandler();
            WXRUBY_EXPORT VALUE wxRuby_GetEventTypeClassMap();

            class wxRbCallback;
            static void wxRuby_ReleaseEvtHandlerProc(void* evt_handler, wxRbCallback* proc_cb);
            
            // Class which stores the ruby proc associated with an event handler. We
            // also cache the "call" symbol as this improves speed for event
            // handlers which are called many times (eg evt_motion)
            class wxRbCallback : public wxObject 
            {
            public:
                wxRbCallback(VALUE func, void* evh) 
                  : m_func(func), m_evh(evh) {}
                wxRbCallback(const wxRbCallback &other) 
                  : wxObject(), m_func(other.m_func), m_evh(other.m_evh) {}
                ~wxRbCallback()
                { wxRuby_ReleaseEvtHandlerProc(m_evh, this); }
            
                // This method handles all events on the WxWidgets/C++ side. It link
                // inspects the event and based on the event's type wraps it in the
                // appropriate class (the mapping can be found in
                // lib/wx/classes/evthandler.rb). This wrapped event is then passed
                // into the ruby proc for handling on the ruby side
                void EventThunker(wxEvent &event)
                {
                  static WxRuby_ID call_id("call");

            #ifdef __WXRB_DEBUG__                
                  VALUE rb_event = wxRuby_WrapWxEventInRuby(0, &event);
            #else
                  VALUE rb_event = wxRuby_WrapWxEventInRuby(&event);
            #endif
                  wxRbCallback *cb = (wxRbCallback *)event.m_callbackUserData;
                  bool ex_caught = false;
                  VALUE rc = wxRuby_Funcall(ex_caught, cb->m_func, call_id(), 1, rb_event);
                  if (ex_caught)
                  {
            #ifdef __WXRB_DEBUG__                
                    if (!rb_obj_is_kind_of(rc, rb_eSystemExit) && WxRubyTraceEventHandlers.trace_level()>0)
                    {
                      wxRuby_PrintException(rc);
                    }
            #endif
                    wxRuby_ExitMainLoop(rc);
                  }
                }
            
                VALUE m_func;
                void* m_evh;
            };
  
            // Internally, all event handlers are anonymous ruby Proc objects,
            // created by EvtHandler#connect. These need to be preserved from Ruby's
            // GC until the EvtHandler object itself is destroyed. So we keep a hash
            // which maps C++ pointer addresses of EvtHandlers to lists of
            // the callback objects created to handle their events.
            #include <set>
            typedef std::set<wxRbCallback*> TEvtHandlerProcs;
            typedef std::unordered_map<void*, TEvtHandlerProcs> TPtrToEvtHandlerProcs; 
            static TPtrToEvtHandlerProcs _s__Evt_Handler_Handlers {};
            
            // Add a proc to the list of protected handler for an EvtHandler object
            void wxRuby_ProtectEvtHandlerProc(void* evt_handler, wxRbCallback* proc_cb) 
            {
              _s__Evt_Handler_Handlers[evt_handler].emplace(proc_cb);
            }
            
            static void wxRuby_ReleaseEvtHandlerProc(void* evt_handler, wxRbCallback* proc_cb) 
            {        
              auto itevh = _s__Evt_Handler_Handlers.find(evt_handler);
              if (itevh != _s__Evt_Handler_Handlers.end())
              {
                auto itproc = itevh->second.find(proc_cb); 
                if (itproc != itevh->second.end())
                {
                  itevh->second.erase(itproc);
                  return;
                }
              }
            }

            // Called by App's mark function; protect all currently needed procs
            void wxRuby_MarkProtectedEvtHandlerProcs() 
            {
              for(const auto& ehp :_s__Evt_Handler_Handlers )
              {
                for (const wxRbCallback* rb_cp : ehp.second)
                {
                  rb_gc_mark(rb_cp->m_func);
                }
              }
            }
            
            // Called when a Window (or other event handler) is destroyed; allows handler procs associated
            // with this object to be garbage collected at next run. See
            // swig/mark_free_impl.i
            WXRUBY_EXPORT void wxRuby_ReleaseEvtHandlerProcs(void* evt_handler) 
            {
              auto itevh = _s__Evt_Handler_Handlers.find(evt_handler);
              if (itevh != _s__Evt_Handler_Handlers.end())
              {
                _s__Evt_Handler_Handlers.erase(itevh);
              }
            }

            static WxRuby_ID __wxrb_method_id("method");
            static WxRuby_ID __wxrb_try_before_id("try_before");
            static WxRuby_ID __wxrb_try_after_id("try_after");
            static WxRuby_ID __wxrb_source_location_id("source_location");

            WXRUBY_EXPORT bool wxRuby_IsNativeMethod(VALUE object, ID method_id)
            {
              return Qnil == rb_funcall(rb_funcall(object, __wxrb_method_id(), 1, ID2SYM(method_id)), 
                                        __wxrb_source_location_id(), 
                                        0);
            }
            __HEREDOC
          spec.add_header_code <<~__HEREDOC
            static VALUE WxRuby_GetAsyncProcCallEvent_Class();
            static void GC_mark_AsyncMethodCallEvent(void *ptr);
            static void free_AsyncMethodCallEvent(void *ptr);

            #ifdef WXRUBY_SWIG_TYPED_DATA
   
            static const rb_data_type_t wxruby_async_call_event_data_type = {
              "RbAsyncProcCallEvent",
            #if RUBY_API_VERSION_MAJOR > 4 || (RUBY_API_VERSION_MAJOR == 4 && RUBY_API_VERSION_MINOR >= 1)
              { SWIG_Ruby_mark_swig_type, SWIG_Ruby_free_swig_type, 0, 0, 0, {}},
            #else
              { SWIG_Ruby_mark_swig_type, SWIG_Ruby_free_swig_type, 0, 0, {}},
            #endif
              0, 0
            #ifdef RUBY_TYPED_FREE_IMMEDIATELY
              , SWIG_RUBY_TYPED_DATA_FLAGS
            #endif
            };

            #endif

            class RbAsyncProcCallEvent : public wxAsyncMethodCallEvent
            {
            public:
              RbAsyncProcCallEvent(wxObject* evtObj, VALUE call) 
                : wxAsyncMethodCallEvent(evtObj)
                , m_rb_call(call)
              {}
  
              RbAsyncProcCallEvent(const RbAsyncProcCallEvent& other)
                : wxAsyncMethodCallEvent(other)
                , m_rb_call(other.m_rb_call)
              {}
  
              virtual ~RbAsyncProcCallEvent()
              {
                wxRuby_UnlinkObject(this);
                wxRuby_RemoveTracking(this);
              }
  
              virtual wxEvent *Clone() const wxOVERRIDE
              {
                RbAsyncProcCallEvent* wx_ev = new RbAsyncProcCallEvent(*this);
                // Create a new Ruby event object (owned) 
                VALUE rb_evt;
              #ifdef WXRUBY_SWIG_UNTYPED_DATA
                rb_evt = Data_Wrap_Struct(WxRuby_GetAsyncProcCallEvent_Class(), 
                                          VOIDFUNC(GC_mark_AsyncMethodCallEvent), 
                                          VOIDFUNC(free_AsyncMethodCallEvent), 
                                          wx_ev);
              #else
                struct swig_ruby_wrapped_object *wrobj;
                rb_evt = TypedData_Make_Struct(WxRuby_GetAsyncProcCallEvent_Class(), struct swig_ruby_wrapped_object, 
                                               &wxruby_async_call_event_data_type, wrobj);
                wrobj->data = wx_ev;
                wrobj->dmark = GC_mark_AsyncMethodCallEvent;
                wrobj->dfree = free_AsyncMethodCallEvent;
              #endif
                rb_iv_set(rb_evt, "@__swigtype__", rb_str_new2("RbAsyncProcCallEvent"));
                wxRuby_AddTracking( (void*)wx_ev, rb_evt);
                return wx_ev;
              }
          
              virtual void Execute() wxOVERRIDE
              {
                static WxRuby_ID call_id("call");
    
                bool ex_caught = false;
                VALUE rc;
                if (TYPE(m_rb_call) == T_ARRAY)
                {
                  VALUE proc = rb_ary_entry(m_rb_call, 0);
                  if (RARRAY_LEN(m_rb_call) > 1)
                  {
                    VALUE args = rb_ary_subseq(m_rb_call, 1, RARRAY_LEN(m_rb_call)-1);
                    rc = wxRuby_Funcall(ex_caught, proc, call_id(), args);
                  }
                  else
                  {
                    rc = wxRuby_Funcall(ex_caught, proc, call_id(), (int)0);
                  } 
                }
                else
                {
                  // should never happen
                  VALUE ex = rb_eval_string("x = RuntimeError.new('UNEXPECTED ERROR: Asynchronous Proc Event has invalid call spec!'); x.set_backtrace(caller); x"); 
                  wxRuby_PrintException(ex);
                  exit(1);
                }
                if (ex_caught)
                {
            #ifdef __WXRB_DEBUG__                
                  if (!rb_obj_is_kind_of(rc, rb_eSystemExit) && WxRubyTraceEventHandlers.trace_level()>0)
                  {
                    wxRuby_PrintException(rc);
                  }
            #endif
                  wxRuby_ExitMainLoop(rc);
                }
              }
          
              void GC_Mark()
              {
                rb_gc_mark(m_rb_call);
              }

            private:
              VALUE m_rb_call;
            };

            static void GC_mark_AsyncMethodCallEvent(void *ptr)
            {
              if (ptr)
              {
                RbAsyncProcCallEvent* evt = (RbAsyncProcCallEvent*)ptr;
                evt->GC_Mark();
              }
            }

            static void free_AsyncMethodCallEvent(void *ptr)
            {
              RbAsyncProcCallEvent *wx_evt = (RbAsyncProcCallEvent *)ptr;
              delete wx_evt;
            }

            static VALUE WxRuby_GetAsyncProcCallEvent_Class()
            {
              static VALUE WxRuby_cAsyncProcCallEvent = Qnil;
              if (WxRuby_cAsyncProcCallEvent == Qnil)
              {
                WxRuby_cAsyncProcCallEvent = rb_eval_string("Wx::AsyncProcCallEvent");
              } 
              return WxRuby_cAsyncProcCallEvent;
            }
            __HEREDOC
          spec.add_extend_code 'wxEvtHandler', <<~__HEREDOC
            // This provides the public Ruby 'connect' method
            VALUE connect(int firstId, int lastId, wxEventType eventType, VALUE proc)
            {
              wxRbCallback* userData = new wxRbCallback(proc, (void *)$self);
              wxRuby_ProtectEvtHandlerProc((void *)$self, userData);
          
              wxObjectEventFunction function = 
                  (wxObjectEventFunction )&wxRbCallback::EventThunker;
              $self->Connect(firstId, lastId, eventType, function, userData);
              return Qtrue;
            }
          
            // Implementation of disconnect, accepting either an EVT_XXX constant
            // or a symbol name of an event handler method
            VALUE disconnect(int firstId, 
                     int lastId = wxID_ANY, 
                     VALUE evtSpecifier = Qnil)
            {
              static WxRuby_ID event_type_for_name_id("event_type_for_name");

              wxEventType event_type;
            
              if ( TYPE(evtSpecifier) == T_FIXNUM ) // simply an Integer id
                event_type = NUM2INT(evtSpecifier);
              else if ( TYPE(evtSpecifier) == T_NIL ) // Not defined = any type
                event_type = wxEVT_NULL;
              else if ( TYPE(evtSpecifier) == T_SYMBOL ) // Symbol handler method
              {
                VALUE rb_evt_type = rb_funcall(wxRuby_GetSwigClassWxEvtHandler().klass, 
                                               event_type_for_name_id(),
                                               1, evtSpecifier);
                if ( rb_evt_type != Qnil )
                  event_type = NUM2INT( rb_evt_type );
                else
                {
                  VALUE msg = rb_inspect(evtSpecifier);
                  rb_raise(rb_eTypeError, "Unknown event handler %s", 
                                StringValuePtr(msg));
                }
              }
              else 
                rb_raise(rb_eTypeError, "Invalid specifier for event type");
          
              if ( $self->Disconnect(firstId, lastId, event_type))
                return Qtrue;
              else
                return Qfalse;
            }
  
            void call_after(VALUE call)
            {
              // valid call object?
              VALUE proc = TYPE(call) == T_ARRAY ? rb_ary_entry(call, 0) : Qnil;
              if (!NIL_P(proc) && 
                    (rb_obj_is_kind_of(proc, rb_cProc)
                     ||
                     rb_obj_is_kind_of(proc, rb_cMethod)))
              {
                // create C++ event
                RbAsyncProcCallEvent * evt = new RbAsyncProcCallEvent(self, call);
                // Create a new Ruby event object (leave ownership to wxWidgets C++) 
                VALUE rb_evt;
            #ifdef WXRUBY_SWIG_UNTYPED_DATA
                rb_evt = Data_Wrap_Struct(WxRuby_GetAsyncProcCallEvent_Class(), 
                                          VOIDFUNC(GC_mark_AsyncMethodCallEvent), 
                                          0, 
                                          evt);
            #else
                struct swig_ruby_wrapped_object *wrobj;
                rb_evt = TypedData_Make_Struct(WxRuby_GetAsyncProcCallEvent_Class(), struct swig_ruby_wrapped_object, 
                                               &wxruby_async_call_event_data_type, wrobj);
                wrobj->data = evt;
                wrobj->dmark = GC_mark_AsyncMethodCallEvent;
            #endif
                rb_iv_set(rb_evt, "@__swigtype__", rb_str_new2("RbAsyncProcCallEvent"));
                // track it and the call object
                wxRuby_AddTracking( (void*)evt, rb_evt);
                // queue it (wxWidgets takes ownership of C++ event object)
                self->wxEvtHandler::QueueEvent(evt);
              }
            }
            __HEREDOC
          spec.add_wrapper_code <<~__HEREDOC
            static swig_class wxRuby_GetSwigClassWxEvtHandler() {
              return SwigClassWxEvtHandler;
            }     
  
            WXRUBY_EXPORT VALUE wxRuby_GetEventTypeClassMap() {
              return rb_funcall(wxRuby_GetSwigClassWxEvtHandler().klass, 
                                rb_intern("send"), 
                                1, ID2SYM(rb_intern("get_event_type_class_map")), 0);
            }
            __HEREDOC
          spec.do_not_generate :typedefs, :variables, :enums, :defines, :functions
        end
      end

      def process(gendoc: false)
        defmod = super
        unless spec.module_name == 'wxEvtHandler'
          is_evt_handler = false
          spec.items.each do |citem|
            def_item = defmod.find_item(citem)
            if Extractor::ClassDef === def_item && spec.is_derived_from?(def_item, 'wxEvtHandler')
              spec.no_proxy "#{spec.class_name(citem)}::ProcessEvent"
              spec.no_proxy "#{spec.class_name(citem)}::QueueEvent"
              spec.no_proxy "#{spec.class_name(citem)}::AddPendingEvent"
              spec.no_proxy "#{spec.class_name(citem)}::SetNextHandler"
              spec.no_proxy "#{spec.class_name(citem)}::SetPreviousHandler"
              is_evt_handler = true
            end
          end
          # only once
          if is_evt_handler
            spec.add_header_code <<~__HEREDOC
              static WxRuby_ID __wxrb_try_before_id("try_before");
              static WxRuby_ID __wxrb_try_after_id("try_after");
              __HEREDOC
          end
        end
        defmod
      end

    end # class EvtHandler

  end # class Director

  module SwigRunner
    class Processor

      # Special post-processor for EvtHandler and derivatives.
      # This provides both an optimization and extra safe guarding for the
      # event processing path in wxRuby.
      # The processor inserts code in the 'TryXXX' methods of the director class which check
      # for existence of any Ruby implementation of these methods ('try_before' or 'try_after')
      # in the absence of which a direct call to the wxWidget implementation is made. If there
      # does exist a Ruby ('override') implementation the method continues and calls the Ruby
      # method implementation.
      # The original wxWidget implementations are available in Ruby as 'wx_try_before' and
      # 'wx_try_after' and can be called from the 'overrides'.
      # Additionally the inserted code first off checks if the event handler is actually (still)
      # able to handle events by calling wxRuby_FindTracking() since in wxRuby it is in rare occasions
      # possible the event handler instance gets garbage collected AFTER the event processing
      # path has started in which case the C++ and Ruby object are unlinked and any attempts to
      # access the (originally) associated Ruby object will have bad results (this is especially
      # true for dialogs which are not cleaned up by wxWidgets but rather garbage collected by Ruby).
      class UpdateEvthandler < Processor

        def run
          at_director_method = false
          director_method_id = nil
          director_wx_class = nil
          director_method_line = 0

          prev_line = nil

          update_source(at_end: ->(){ prev_line }) do |line|
            if at_director_method
              director_method_line += 1   # update line counter
              if director_method_line == 4 && line.strip.empty?   # are we at the right spot?
                code = <<~__CODE     # insert the code update
                // added by wxRuby3 Processor.update_evthandler
                // if Ruby object not registered anymore or no Ruby defined method override
                // reroute directly to C++ method
                if (Qnil == wxRuby_FindTracking(this) || wxRuby_IsNativeMethod(swig_get_self(), __wxrb_try_#{director_method_id.downcase}_id()))
                {
                  return this->#{class_implementation(director_wx_class)}::Try#{director_method_id}(event);
                }
                __CODE
                line << "\n  " << code.split("\n").join("\n  ")
                at_director_method = false  # end of update
              end
            elsif /bool\s+SwigDirector_(\w+)::Try(Before|After)\(.*\)\s+{/ =~ line
              director_wx_class = $1 == 'App' ? 'wxApp' : $1
              director_method_id = $2     # After or Before method?
              at_director_method = true   # we're at a director method to be updated
              director_method_line = 0    # keep track of the method lines
            end

            result = prev_line
            prev_line = line
            result
          end
        end

      end # class UpdateEvthandler

    end
  end

end # module WXRuby3
