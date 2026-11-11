import 'dart:js_interop';
import 'dart:js_interop_unsafe';

void installBridge(String Function() state) {
  globalContext.setProperty('wiggle2'.toJS, (() => state().toJS).toJS);
}
