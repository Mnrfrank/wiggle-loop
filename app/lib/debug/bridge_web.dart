import 'dart:js_interop';
import 'dart:js_interop_unsafe';

void installBridge(String Function() state, void Function(int level) goto) {
  globalContext.setProperty('wiggle2'.toJS, (() => state().toJS).toJS);
  globalContext.setProperty('wiggle2goto'.toJS, ((JSNumber i) => goto(i.toDartInt)).toJS);
}
