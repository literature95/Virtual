// Shim header: flutter tooling generates
// #include <flutter_sound/flutter_sound_plugin_c_api.h> based on the pub
// package name, but this package (formerly "taudio") still ships its header
// under include/taudio/.
#ifndef FLUTTER_PLUGIN_FLUTTER_SOUND_PLUGIN_C_API_H_
#define FLUTTER_PLUGIN_FLUTTER_SOUND_PLUGIN_C_API_H_

#include "../taudio/taudio_plugin_c_api.h"

// Compatibility alias declaration: the generated registrant calls the symbol
// derived from the pubspec pluginClass (FlutterSoundPluginCApi), while the
// shipped implementation keeps the legacy Taudio* name.
FLUTTER_PLUGIN_EXPORT void FlutterSoundPluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar);

#endif  // FLUTTER_PLUGIN_FLUTTER_SOUND_PLUGIN_C_API_H_
