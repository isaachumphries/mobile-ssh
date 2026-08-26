import 'dart:convert';
import 'dart:typed_data';

/// The only type in this codebase that ever holds plaintext credential material.
///
/// Deliberately hostile to serialization: no `toJson`, no `==`, no getters, and
/// a redacting [toString] so it cannot leak into a log line or an error message.
/// Material is reachable only through [expose], which is named to be greppable.
///
/// [wipe] is BEST EFFORT and its guarantee is narrow: it zeroes only the byte
/// buffer this object owns. It cannot erase the original Dart `String` (immutable
/// and GC-managed), copies dartssh2 makes internally, or OS memory. Prefer
/// [Secret.fromBytes] with `utf8.encode(controller.text)` at call sites that
/// originate from a text field, and clear the controller separately.
final class Secret {
  Secret.fromBytes(Uint8List value) : _value = value;

  Secret.fromString(String value)
      : _value = Uint8List.fromList(utf8.encode(value));

  Uint8List _value;

  /// Returns the raw material. Every call site must be auditable.
  Uint8List expose() => _value;

  /// Material as a String, for APIs (like dartssh2 password auth) that demand one.
  String exposeAsString() => utf8.decode(_value);

  /// Best-effort zeroing of this wrapper's own buffer. See class docs.
  void wipe() {
    for (var i = 0; i < _value.length; i++) {
      _value[i] = 0;
    }
    _value = Uint8List(0);
  }

  @override
  String toString() => 'Secret(<redacted>)';
}
