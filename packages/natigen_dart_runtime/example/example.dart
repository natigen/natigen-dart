/// The annotations generated facades use: what still needs a human, and how to
/// dispatch on the current platform.
///
/// ```dart
/// String greet(NatigenDartPlatform platform) => switch (platform) {
///   NatigenDartPlatform.android => 'hi',
///   _ => throw const NatigenDartUnsupported('greet', NatigenDartPlatform.linux),
/// };
/// ```
library;

void main() {}
