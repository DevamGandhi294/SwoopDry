/// Browser-only helpers (install hint, OneSignal web push). On Android every
/// call is a harmless no-op, so shared code can call them without kIsWeb.
library;

export 'web_env_stub.dart' if (dart.library.js_interop) 'web_env_web.dart';
