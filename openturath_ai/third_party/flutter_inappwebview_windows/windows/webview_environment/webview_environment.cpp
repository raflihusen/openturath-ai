#include <WebView2EnvironmentOptions.h>
#include <wil/wrl.h>

#include "../utils/log.h"
#include "webview_environment.h"

#include "webview_environment_manager.h"

namespace flutter_inappwebview_plugin
{
  using namespace Microsoft::WRL;

  WebViewEnvironment::WebViewEnvironment(const FlutterInappwebviewWindowsPlugin* plugin, const std::string& id)
    : plugin(plugin), id(id),
    channelDelegate(std::make_unique<WebViewEnvironmentChannelDelegate>(this, plugin->registrar->messenger()))
  {}

  void WebViewEnvironment::create(const std::unique_ptr<WebViewEnvironmentSettings> settings, const std::function<void(HRESULT, const std::string&)> completionHandler)
  {
    if (!plugin || !plugin->webViewEnvironmentManager) {
      if (completionHandler) {
        completionHandler(E_FAIL, "plugin_null");
      }
      return;
    }

    auto hwnd = plugin->webViewEnvironmentManager->getHWND();

    // Only instantiate CoreWebView2EnvironmentOptions when custom options are
    // actually requested; otherwise pass nullptr so older WebView2 Runtimes on
    // Windows 10 are not rejected by SDK-baked option defaults.
    const bool hasCustomOptions = settings && (
      settings->additionalBrowserArguments.has_value() ||
      settings->allowSingleSignOnUsingOSPrimaryAccount.has_value() ||
      settings->language.has_value() ||
      settings->targetCompatibleBrowserVersion.has_value() ||
      settings->customSchemeRegistrations.has_value());

    ComPtr<CoreWebView2EnvironmentOptions> options;
    if (hasCustomOptions) {
      options = Make<CoreWebView2EnvironmentOptions>();
      if (settings->additionalBrowserArguments.has_value()) {
        options->put_AdditionalBrowserArguments(utf8_to_wide(settings->additionalBrowserArguments.value()).c_str());
      }
      if (settings->allowSingleSignOnUsingOSPrimaryAccount.has_value()) {
        options->put_AllowSingleSignOnUsingOSPrimaryAccount(settings->allowSingleSignOnUsingOSPrimaryAccount.value());
      }
      if (settings->language.has_value()) {
        options->put_Language(utf8_to_wide(settings->language.value()).c_str());
      }
      if (settings->targetCompatibleBrowserVersion.has_value()) {
        options->put_TargetCompatibleBrowserVersion(utf8_to_wide(settings->targetCompatibleBrowserVersion.value()).c_str());
      }
      wil::com_ptr<ICoreWebView2EnvironmentOptions4> options4;
      if (succeededOrLog(options->QueryInterface(IID_PPV_ARGS(&options4))) && settings->customSchemeRegistrations.has_value()) {
        std::vector<ICoreWebView2CustomSchemeRegistration*> registrations = {};
        for (auto& customSchemeRegistration : settings->customSchemeRegistrations.value()) {
          registrations.push_back(std::move(customSchemeRegistration->toWebView2CustomSchemeRegistration()));
        }
        options4->SetCustomSchemeRegistrations(static_cast<UINT32>(registrations.size()), registrations.data());
      }
    }

    std::wstring browserFolderW;
    PCWSTR browserFolderPtr = nullptr;
    if (settings && settings->browserExecutableFolder.has_value() && !settings->browserExecutableFolder.value().empty()) {
      browserFolderW = utf8_to_wide(settings->browserExecutableFolder.value());
      browserFolderPtr = browserFolderW.c_str();
    }

    std::wstring userDataFolderW;
    PCWSTR userDataFolderPtr = nullptr;
    if (settings && settings->userDataFolder.has_value() && !settings->userDataFolder.value().empty()) {
      userDataFolderW = utf8_to_wide(settings->userDataFolder.value());
      userDataFolderPtr = userDataFolderW.c_str();
    }

    auto alive = alive_;
    auto hr = CreateCoreWebView2EnvironmentWithOptions(
      browserFolderPtr,
      userDataFolderPtr,
      options.Get(),
      Callback<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler>(
        [this, alive, hwnd, completionHandler](HRESULT result, wil::com_ptr<ICoreWebView2Environment> environment) -> HRESULT
        {
          if (!*alive) {
            if (completionHandler) {
              completionHandler(E_ABORT, "env_cb_disposed");
            }
            return S_OK;
          }
          if (succeededOrLog(result) && environment) {
            environment_ = std::move(environment);

            // If helper HWND is unavailable, still succeed with the valid
            // ICoreWebView2Environment; InAppWebView creates its own controller
            // and CookieManager falls back to active WebViews.
            if (!hwnd) {
              if (completionHandler) {
                completionHandler(S_OK, "");
              }
              return S_OK;
            }

            auto hr = environment_->CreateCoreWebView2Controller(hwnd, Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(
              [this, alive, completionHandler](HRESULT result, wil::com_ptr<ICoreWebView2Controller> controller) -> HRESULT
              {
                if (!*alive) {
                  if (controller) {
                    controller->Close();
                  }
                  if (completionHandler) {
                    completionHandler(E_ABORT, "ctrl_cb_disposed");
                  }
                  return S_OK;
                }
                if (succeededOrLog(result) && controller) {
                  webViewController_ = std::move(controller);
                  webViewController_->get_CoreWebView2(&webView_);
                  webViewController_->put_IsVisible(false);
                }
                // Never discard a valid ICoreWebView2Environment if the hidden
                // utility controller fails on this system.
                if (completionHandler) {
                  completionHandler(S_OK, "");
                }
                return S_OK;
              }).Get());

            if (failedAndLog(hr) && completionHandler) {
              completionHandler(S_OK, "");
            }
          }
          else if (completionHandler) {
            completionHandler(FAILED(result) ? result : E_FAIL, "env_cb");
          }
          return S_OK;
        }).Get());

    if (failedAndLog(hr) && completionHandler) {
      completionHandler(hr, "env_call");
    }
  }

  WebViewEnvironment::~WebViewEnvironment()
  {
    debugLog("dealloc WebViewEnvironment");
    *alive_ = false;
    if (webViewController_) {
      failedLog(webViewController_->Close());
    }
    webView_ = nullptr;
    webViewController_ = nullptr;
    environment_ = nullptr;
  }
}
