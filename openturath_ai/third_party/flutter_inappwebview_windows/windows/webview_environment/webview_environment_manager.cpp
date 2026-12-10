#include <cstdio>
#include <DispatcherQueue.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include "../in_app_webview/in_app_webview_settings.h"
#include "../utils/flutter.h"
#include "../utils/log.h"
#include "../utils/string.h"
#include "../utils/vector.h"
#include "webview_environment_manager.h"

namespace flutter_inappwebview_plugin
{
  WebViewEnvironmentManager::WebViewEnvironmentManager(const FlutterInappwebviewWindowsPlugin* plugin)
    : plugin(plugin),
    ChannelDelegate(plugin->registrar->messenger(), WebViewEnvironmentManager::METHOD_CHANNEL_NAME)
  {
    windowClass_.lpszClassName = WebViewEnvironmentManager::CLASS_NAME;
    windowClass_.lpfnWndProc = &DefWindowProc;
    windowClass_.hInstance = GetModuleHandle(nullptr);

    RegisterClass(&windowClass_);

    hwnd_ = getHWND();
  }

  HWND WebViewEnvironmentManager::getHWND()
  {
    if (hwnd_ && IsWindow(hwnd_)) {
      return hwnd_;
    }
    if (!windowClass_.hInstance) {
      windowClass_.hInstance = GetModuleHandle(nullptr);
    }
    hwnd_ = CreateWindowEx(0, windowClass_.lpszClassName, L"", WS_OVERLAPPED, 0,
      0, 1, 1,
      nullptr,
      nullptr,
      windowClass_.hInstance, nullptr);
    if (!hwnd_ && plugin && plugin->registrar && plugin->registrar->GetView()) {
      hwnd_ = CreateWindowEx(0, windowClass_.lpszClassName, L"", 0, 0,
        0, 1, 1,
        plugin->registrar->GetView()->GetNativeWindow(),
        nullptr,
        windowClass_.hInstance, nullptr);
    }
    return hwnd_;
  }

  void WebViewEnvironmentManager::HandleMethodCall(const flutter::MethodCall<flutter::EncodableValue>& method_call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result)
  {
    auto* arguments = std::get_if<flutter::EncodableMap>(method_call.arguments());
    auto& methodName = method_call.method_name();
    if (!arguments) {
      result->Error("0", "Invalid method arguments");
      return;
    }

    if (string_equals(methodName, "create")) {
      auto id = get_fl_map_value<std::string>(*arguments, "id");
      auto settingsMap = get_optional_fl_map_value<flutter::EncodableMap>(*arguments, "settings");
      auto settings = settingsMap.has_value() ? std::make_unique<WebViewEnvironmentSettings>(settingsMap.value()) : nullptr;
      createWebViewEnvironment(id, std::move(settings), std::move(result));
    }
    else if (string_equals(methodName, "getAvailableVersion")) {
      auto browserExecutableFolder = get_optional_fl_map_value<std::string>(*arguments, "browserExecutableFolder");
      result->Success(make_fl_value(getAvailableVersion(browserExecutableFolder)));
    }
    else if (string_equals(methodName, "compareBrowserVersions")) {
      auto version1 = get_fl_map_value<std::string>(*arguments, "version1");
      auto version2 = get_fl_map_value<std::string>(*arguments, "version2");
      result->Success(make_fl_value(compareBrowserVersions(version1, version2)));
    }
    else {
      result->NotImplemented();
    }
  }

  void WebViewEnvironmentManager::createWebViewEnvironment(const std::string& id, std::unique_ptr<WebViewEnvironmentSettings> settings, std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result)
  {
    auto result_ = std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>>(std::move(result));
    auto alive = alive_;

    auto webViewEnvironment = std::make_unique<WebViewEnvironment>(plugin, id);
    auto* envPtr = webViewEnvironment.get();
    webViewEnvironments.insert_or_assign(id, std::move(webViewEnvironment));
    envPtr->create(std::move(settings),
      [this, alive, id, result_](HRESULT errorCode, const std::string& stage)
      {
        if (!*alive) {
          result_->Error("0", "WebViewEnvironmentManager disposed");
          return;
        }
        if (succeededOrLog(errorCode)) {
          result_->Success(true);
        }
        else {
          char hrHex[32];
          snprintf(hrHex, sizeof(hrHex), "0x%08lX", static_cast<unsigned long>(errorCode));
          std::string msg = "Cannot create WebViewEnvironment";
          if (!stage.empty()) {
            msg += " [" + stage + " " + std::string(hrHex) + "]";
          }
          msg += ": " + getHRMessage(errorCode);
          result_->Error("0", msg);
          if (map_contains(webViewEnvironments, id)) {
            webViewEnvironments.erase(id);
          }
        }
      });
  }

  void WebViewEnvironmentManager::createOrGetDefaultWebViewEnvironment(const std::function<void(WebViewEnvironment*)> completionHandler)
  {
    if (defaultEnvironment_ && defaultEnvironmentReady_ && defaultEnvironment_->getEnvironment()) {
      if (completionHandler) {
        completionHandler(defaultEnvironment_.get());
      }
      return;
    }

    if (completionHandler) {
      defaultEnvironmentPendingCallbacks_.push_back(completionHandler);
    }

    if (defaultEnvironmentCreating_) {
      return;
    }

    defaultEnvironmentCreating_ = true;
    defaultEnvironmentReady_ = false;
    defaultEnvironment_ = std::make_unique<WebViewEnvironment>(plugin, "-1");
    auto alive = alive_;
    defaultEnvironment_->create(nullptr, [this, alive](HRESULT errorCode, const std::string& /*stage*/)
      {
        if (!*alive) {
          return;
        }
        defaultEnvironmentCreating_ = false;
        auto callbacks = std::move(defaultEnvironmentPendingCallbacks_);
        defaultEnvironmentPendingCallbacks_.clear();

        if (succeededOrLog(errorCode) && defaultEnvironment_ && defaultEnvironment_->getEnvironment()) {
          defaultEnvironmentReady_ = true;
          for (auto& cb : callbacks) {
            if (cb) {
              cb(defaultEnvironment_.get());
            }
          }
        }
        else {
          defaultEnvironmentReady_ = false;
          defaultEnvironment_ = nullptr;
          for (auto& cb : callbacks) {
            if (cb) {
              cb(nullptr);
            }
          }
        }
      });
  }

  std::optional<std::string> WebViewEnvironmentManager::getAvailableVersion(std::optional<std::string> browserExecutableFolder)
  {
    wil::unique_cotaskmem_string versionInfo;
    if (succeededOrLog(GetAvailableCoreWebView2BrowserVersionString(browserExecutableFolder.has_value() ? utf8_to_wide(browserExecutableFolder.value()).c_str() : nullptr, &versionInfo))) {
      return wide_to_utf8(versionInfo.get());
    }
    return std::nullopt;
  }

  std::optional<int> WebViewEnvironmentManager::compareBrowserVersions(std::string version1, std::string version2)
  {
    int result = 0;
    if (succeededOrLog(CompareBrowserVersions(utf8_to_wide(version1).c_str(), utf8_to_wide(version2).c_str(), &result))) {
      return result;
    }
    return std::nullopt;
  }

  WebViewEnvironmentManager::~WebViewEnvironmentManager()
  {
    debugLog("dealloc WebViewEnvironmentManager");
    *alive_ = false;
    defaultEnvironmentPendingCallbacks_.clear();
    webViewEnvironments.clear();
    plugin = nullptr;
    defaultEnvironment_ = nullptr;
    if (hwnd_) {
      DestroyWindow(hwnd_);
    }
    UnregisterClass(windowClass_.lpszClassName, windowClass_.hInstance);
  }
}
