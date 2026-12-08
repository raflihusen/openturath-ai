#include <ctime>
#include <nlohmann/json.hpp>
#include <Shlwapi.h>
#include <wil/wrl.h>
#include <winrt/base.h>
#include <wrl/event.h>

#include "cookie_manager.h"
#include "in_app_webview/in_app_webview_manager.h"
#include "types/callbacks_complete.h"
#include "utils/flutter.h"
#include "utils/log.h"

namespace flutter_inappwebview_plugin
{
  using namespace Microsoft::WRL;

  namespace
  {
    wil::com_ptr<ICoreWebView2> resolveWebViewForCookies(
      const FlutterInappwebviewWindowsPlugin* plugin,
      WebViewEnvironment* webViewEnvironment)
    {
      if (webViewEnvironment && webViewEnvironment->getWebView()) {
        return webViewEnvironment->getWebView();
      }
      if (plugin && plugin->inAppWebViewManager) {
        for (const auto& kv : plugin->inAppWebViewManager->webViews) {
          if (kv.second && kv.second->view && kv.second->view->webView) {
            return kv.second->view->webView;
          }
        }
        for (const auto& kv : plugin->inAppWebViewManager->keepAliveWebViews) {
          if (kv.second && kv.second->view && kv.second->view->webView) {
            return kv.second->view->webView;
          }
        }
      }
      return nullptr;
    }

    wil::com_ptr<ICoreWebView2CookieManager> getNativeCookieManager(
      const FlutterInappwebviewWindowsPlugin* plugin,
      WebViewEnvironment* webViewEnvironment)
    {
      auto webView = resolveWebViewForCookies(plugin, webViewEnvironment);
      if (!webView) {
        return nullptr;
      }
      wil::com_ptr<ICoreWebView2_2> webView2;
      if (FAILED(webView->QueryInterface(IID_PPV_ARGS(&webView2))) || !webView2) {
        return nullptr;
      }
      wil::com_ptr<ICoreWebView2CookieManager> cookieManager;
      if (FAILED(webView2->get_CookieManager(&cookieManager)) || !cookieManager) {
        return nullptr;
      }
      return cookieManager;
    }

    flutter::EncodableMap cookieToEncodableMap(ICoreWebView2Cookie* cookie)
    {
      wil::unique_cotaskmem_string cookieName;
      wil::unique_cotaskmem_string cookieValue;
      wil::unique_cotaskmem_string cookieDomain;
      wil::unique_cotaskmem_string cookiePath;
      double expires = -1;
      BOOL isHttpOnly = FALSE;
      BOOL isSecure = FALSE;
      BOOL isSession = FALSE;
      COREWEBVIEW2_COOKIE_SAME_SITE_KIND sameSite = COREWEBVIEW2_COOKIE_SAME_SITE_KIND_LAX;

      cookie->get_Name(&cookieName);
      cookie->get_Value(&cookieValue);
      cookie->get_Domain(&cookieDomain);
      cookie->get_Path(&cookiePath);
      cookie->get_Expires(&expires);
      cookie->get_IsHttpOnly(&isHttpOnly);
      cookie->get_IsSecure(&isSecure);
      cookie->get_IsSession(&isSession);
      cookie->get_SameSite(&sameSite);

      std::string sameSiteStr = "Lax";
      if (sameSite == COREWEBVIEW2_COOKIE_SAME_SITE_KIND_NONE) {
        sameSiteStr = "None";
      }
      else if (sameSite == COREWEBVIEW2_COOKIE_SAME_SITE_KIND_STRICT) {
        sameSiteStr = "Strict";
      }

      const int64_t expiresVal = (!isSession && expires > 0)
        ? static_cast<int64_t>(expires * 1000.0)
        : -1;

      return flutter::EncodableMap{
        {"name", cookieName ? wide_to_utf8(cookieName.get()) : std::string{}},
        {"value", cookieValue ? wide_to_utf8(cookieValue.get()) : std::string{}},
        {"domain", cookieDomain ? wide_to_utf8(cookieDomain.get()) : std::string{}},
        {"path", cookiePath ? wide_to_utf8(cookiePath.get()) : std::string{}},
        {"expiresDate", expiresVal},
        {"isHttpOnly", isHttpOnly == TRUE},
        {"isSecure", isSecure == TRUE},
        {"isSessionOnly", isSession == TRUE},
        {"sameSite", flutter::EncodableValue(sameSiteStr)}
      };
    }
  }

  CookieManager::CookieManager(const FlutterInappwebviewWindowsPlugin* plugin)
    : plugin(plugin), ChannelDelegate(plugin->registrar->messenger(), CookieManager::METHOD_CHANNEL_NAME_PREFIX)
  {}

  void CookieManager::HandleMethodCall(const flutter::MethodCall<flutter::EncodableValue>& method_call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result)
  {
    auto* argumentsPtr = std::get_if<flutter::EncodableMap>(method_call.arguments());
    if (!argumentsPtr || !plugin || !plugin->webViewEnvironmentManager) {
      result->Error("0", "CookieManager is unavailable");
      return;
    }
    auto arguments = *argumentsPtr;
    auto& methodName = method_call.method_name();

    auto webViewEnvironmentId = get_optional_fl_map_value<std::string>(arguments, "webViewEnvironmentId");

    auto webViewEnvironment = webViewEnvironmentId.has_value() && map_contains(plugin->webViewEnvironmentManager->webViewEnvironments, webViewEnvironmentId.value())
      ? plugin->webViewEnvironmentManager->webViewEnvironments.at(webViewEnvironmentId.value()).get() : nullptr;

    auto result_ = std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>>(std::move(result));
    auto alive = alive_;
    auto callback = [this, alive, result_, methodName, arguments](WebViewEnvironment* webViewEnvironment)
      {
        if (!*alive || (!webViewEnvironment && !resolveWebViewForCookies(plugin, nullptr))) {
          result_->Error("0", "Cannot obtain the WebViewEnvironment!");
          return;
        }

        if (string_equals(methodName, "setCookie")) {
          setCookie(webViewEnvironment, arguments, [result_](const bool& created)
            {
              result_->Success(created);
            });
        }
        else if (string_equals(methodName, "getCookie")) {
          auto url = get_fl_map_value<std::string>(arguments, "url");
          auto name = get_fl_map_value<std::string>(arguments, "name");
          getCookie(webViewEnvironment, url, name, [result_](const flutter::EncodableValue& cookie)
            {
              result_->Success(cookie);
            });
        }
        else if (string_equals(methodName, "getCookies")) {
          if (!getNativeCookieManager(plugin, webViewEnvironment)) {
            result_->Error("0", "CookieManager is unavailable");
            return;
          }
          auto url = get_fl_map_value<std::string>(arguments, "url");
          getCookies(webViewEnvironment, url, [result_](const flutter::EncodableList& cookies)
            {
              result_->Success(cookies);
            });
        }
        else if (string_equals(methodName, "deleteCookie")) {
          auto url = get_fl_map_value<std::string>(arguments, "url");
          auto name = get_fl_map_value<std::string>(arguments, "name");
          auto path = get_fl_map_value<std::string>(arguments, "path");
          auto domain = get_optional_fl_map_value<std::string>(arguments, "domain");
          deleteCookie(webViewEnvironment, url, name, path, domain, [result_](const bool& deleted)
            {
              result_->Success(deleted);
            });
        }
        else if (string_equals(methodName, "deleteCookies")) {
          auto url = get_fl_map_value<std::string>(arguments, "url");
          auto path = get_fl_map_value<std::string>(arguments, "path");
          auto domain = get_optional_fl_map_value<std::string>(arguments, "domain");
          deleteCookies(webViewEnvironment, url, path, domain, [result_](const bool& deleted)
            {
              result_->Success(deleted);
            });
        }
        else if (string_equals(methodName, "deleteAllCookies")) {
          deleteAllCookies(webViewEnvironment, [result_](const bool& deleted)
            {
              result_->Success(deleted);
            });
        }
        else {
          result_->NotImplemented();
        }
      };

    if (webViewEnvironment) {
      callback(webViewEnvironment);
    }
    else {
      plugin->webViewEnvironmentManager->createOrGetDefaultWebViewEnvironment([callback](WebViewEnvironment* webViewEnvironment)
        {
          callback(webViewEnvironment);
        });
    }
  }

  void CookieManager::setCookie(WebViewEnvironment* webViewEnvironment, const flutter::EncodableMap& map, std::function<void(const bool&)> completionHandler) const
  {
    auto webView = resolveWebViewForCookies(plugin, webViewEnvironment);
    if (!plugin || !plugin->webViewEnvironmentManager || !webView) {
      if (completionHandler) {
        completionHandler(false);
      }
      return;
    }

    auto url = get_fl_map_value<std::string>(map, "url");
    auto name = get_fl_map_value<std::string>(map, "name");
    auto value = get_fl_map_value<std::string>(map, "value");
    auto path = get_fl_map_value<std::string>(map, "path");
    auto domain = get_optional_fl_map_value<std::string>(map, "domain");
    auto expiresDate = get_optional_fl_map_value<int64_t>(map, "expiresDate");
    auto maxAge = get_optional_fl_map_value<int64_t>(map, "maxAge");
    auto isSecure = get_optional_fl_map_value<bool>(map, "isSecure");
    auto isHttpOnly = get_optional_fl_map_value<bool>(map, "isHttpOnly");
    auto sameSite = get_optional_fl_map_value<std::string>(map, "sameSite");

    nlohmann::json parameters = {
      {"url", url},
      {"name", name},
      {"value", value},
      {"path", path}
    };
    if (domain.has_value()) {
      parameters["domain"] = domain.value();
    }
    if (expiresDate.has_value()) {
      parameters["expires"] = expiresDate.value() / 1000;
    }
    if (maxAge.has_value()) {
      // time(NULL) represents the current unix timestamp in seconds
      parameters["expires"] = time(NULL) + maxAge.value();
    }
    if (isSecure.has_value()) {
      parameters["secure"] = isSecure.value();
    }
    if (isHttpOnly.has_value()) {
      parameters["httpOnly"] = isHttpOnly.value();
    }
    if (sameSite.has_value()) {
      parameters["sameSite"] = sameSite.value();
    }

    auto hr = webView->CallDevToolsProtocolMethod(L"Network.setCookie", utf8_to_wide(parameters.dump()).c_str(), Callback<ICoreWebView2CallDevToolsProtocolMethodCompletedHandler>(
      [completionHandler](HRESULT errorCode, LPCWSTR returnObjectAsJson)
      {
        if (completionHandler) {
          completionHandler(succeededOrLog(errorCode));
        }
        return S_OK;
      }
    ).Get());

    if (failedAndLog(hr) && completionHandler) {
      completionHandler(false);
    }
  }

  void CookieManager::getCookie(WebViewEnvironment* webViewEnvironment, const std::string& url, const std::string& name, std::function<void(const flutter::EncodableValue&)> completionHandler) const
  {
    getCookies(webViewEnvironment, url, [name, completionHandler](const flutter::EncodableList& cookies)
      {
        for (const auto& entry : cookies) {
          const auto* cookieMap = std::get_if<flutter::EncodableMap>(&entry);
          if (!cookieMap) {
            continue;
          }
          auto it = cookieMap->find(flutter::EncodableValue("name"));
          if (it != cookieMap->end()) {
            const auto* cookieName = std::get_if<std::string>(&it->second);
            if (cookieName && string_equals(name, *cookieName)) {
              if (completionHandler) {
                completionHandler(entry);
              }
              return;
            }
          }
        }
        if (completionHandler) {
          completionHandler(make_fl_value());
        }
      });
  }

  void CookieManager::getCookies(WebViewEnvironment* webViewEnvironment, const std::string& url, std::function<void(const flutter::EncodableList&)> completionHandler) const
  {
    auto cookieManager = getNativeCookieManager(plugin, webViewEnvironment);
    if (!plugin || !plugin->webViewEnvironmentManager || !cookieManager) {
      if (completionHandler) {
        completionHandler({});
      }
      return;
    }

    const std::wstring wideUrl = utf8_to_wide(url);
    auto hr = cookieManager->GetCookies(
      url.empty() ? nullptr : wideUrl.c_str(),
      Callback<ICoreWebView2GetCookiesCompletedHandler>(
        [completionHandler](HRESULT errorCode, ICoreWebView2CookieList* list) -> HRESULT
        {
          std::vector<flutter::EncodableValue> cookies = {};
          if (succeededOrLog(errorCode) && list != nullptr) {
            UINT count = 0;
            if (SUCCEEDED(list->get_Count(&count))) {
              cookies.reserve(count);
              for (UINT i = 0; i < count; i++) {
                wil::com_ptr<ICoreWebView2Cookie> cookie;
                if (SUCCEEDED(list->GetValueAtIndex(i, &cookie)) && cookie) {
                  cookies.push_back(cookieToEncodableMap(cookie.get()));
                }
              }
            }
          }
          if (completionHandler) {
            completionHandler(cookies);
          }
          return S_OK;
        }
      ).Get());

    if (failedAndLog(hr) && completionHandler) {
      completionHandler({});
    }
  }

  void CookieManager::deleteCookie(WebViewEnvironment* webViewEnvironment, const std::string& url, const std::string& name, const std::string& path, const std::optional<std::string>& domain, std::function<void(const bool&)> completionHandler) const
  {
    auto cookieManager = getNativeCookieManager(plugin, webViewEnvironment);
    if (!plugin || !plugin->webViewEnvironmentManager || !cookieManager) {
      if (completionHandler) {
        completionHandler(false);
      }
      return;
    }

    HRESULT hr = E_FAIL;
    if (domain.has_value()) {
      hr = cookieManager->DeleteCookiesWithDomainAndPath(
        utf8_to_wide(name).c_str(),
        utf8_to_wide(domain.value()).c_str(),
        utf8_to_wide(path).c_str());
    }
    else {
      hr = cookieManager->DeleteCookies(
        utf8_to_wide(name).c_str(),
        utf8_to_wide(url).c_str());
    }

    if (completionHandler) {
      completionHandler(succeededOrLog(hr));
    }
  }

  void CookieManager::deleteCookies(WebViewEnvironment* webViewEnvironment, const std::string& url, const std::string& path, const std::optional<std::string>& domain, std::function<void(const bool&)> completionHandler) const
  {
    auto webView = resolveWebViewForCookies(plugin, webViewEnvironment);
    if (!plugin || !plugin->webViewEnvironmentManager || !webView) {
      if (completionHandler) {
        completionHandler(false);
      }
      return;
    }

    getCookies(webViewEnvironment, url, [this, webViewEnvironment, url, path, domain, completionHandler](const flutter::EncodableList& cookies)
      {
        if (cookies.empty()) {
          if (completionHandler) {
            completionHandler(true);
          }
          return;
        }
        auto callbacksComplete = std::make_shared<CallbacksComplete<bool>>(
          [completionHandler](const std::vector<bool>& values)
          {
            if (completionHandler) {
              completionHandler(true);
            }
          });

        for (auto& cookie : cookies) {
          auto cookieMap = std::get<flutter::EncodableMap>(cookie);
          auto name = get_fl_map_value<std::string>(cookieMap, "name");
          deleteCookie(webViewEnvironment, url, name, path, domain, [callbacksComplete](const bool& deleted)
            {
              callbacksComplete->addValue(deleted);
            });
        }
      });
  }

  void CookieManager::deleteAllCookies(WebViewEnvironment* webViewEnvironment, std::function<void(const bool&)> completionHandler) const
  {
    auto cookieManager = getNativeCookieManager(plugin, webViewEnvironment);
    if (!plugin || !plugin->webViewEnvironmentManager || !cookieManager) {
      if (completionHandler) {
        completionHandler(false);
      }
      return;
    }

    auto hr = cookieManager->DeleteAllCookies();
    if (completionHandler) {
      completionHandler(succeededOrLog(hr));
    }
  }

  CookieManager::~CookieManager()
  {
    debugLog("dealloc CookieManager");
    *alive_ = false;
    plugin = nullptr;
  }
}
