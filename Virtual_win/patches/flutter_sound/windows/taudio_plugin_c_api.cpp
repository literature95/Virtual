#include "include/taudio/taudio_plugin_c_api.h"

#include <flutter/plugin_registrar_windows.h>

#include "taudio_plugin.h"

void TaudioPluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  taudio::TaudioPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrarWindows>(registrar));
}

// Compatibility alias: pubspec declares pluginClass FlutterSoundPluginCApi,
// the generated registrant calls this symbol with C++ linkage (legacy
// Taudio* name kept inside the package).
FLUTTER_PLUGIN_EXPORT void FlutterSoundPluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  TaudioPluginCApiRegisterWithRegistrar(registrar);
}
