import 'dart:js_interop';

/// Reads a file in Node.js. The path starts at the package folder.
String readText(String path) => _builtinModule('fs').readFileSync(path, 'utf8');

@JS('process.getBuiltinModule')
external _FileSystem _builtinModule(String name);

extension type _FileSystem(JSObject _) implements JSObject {
  external String readFileSync(String path, String encoding);
}
