import 'dart:js_interop';

@JS('sendDesktopAction')
external void _sendDesktopAction(JSString action, [JSAny? data]);

void sendDesktopAction(String action, [dynamic data]) {
  try {
    if (data != null) {
      _sendDesktopAction(action.toJS, (data.toString()).toJS);
    } else {
      _sendDesktopAction(action.toJS);
    }
  } catch (_) {}
}
