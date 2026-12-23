import 'dart:io';

/// Reads a file on the Dart VM. The path starts at the package folder.
String readText(String path) => File(path).readAsStringSync();
