#include "flutter_window.h"

#include <optional>
#include <algorithm>
#include <string>
#include <vector>
#include <flutter_windows.h>

#include "flutter/generated_plugin_registrant.h"

namespace {

std::wstring Utf16FromUtf8Str(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  int len = ::MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, nullptr, 0);
  if (len <= 0) return std::wstring();
  std::wstring out(static_cast<size_t>(len), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, &out[0], len);
  if (!out.empty() && out.back() == L'\0') out.pop_back();
  return out;
}

std::wstring QuoteWinArg(const std::wstring& arg) {
  if (arg.empty()) return L"\"\"";
  if (arg.find_first_of(L" \t\n\v\"") == std::wstring::npos) {
    return arg;
  }
  std::wstring quoted = L"\"";
  for (auto it = arg.begin();; ++it) {
    unsigned backslashes = 0;
    while (it != arg.end() && *it == L'\\') {
      ++it;
      ++backslashes;
    }
    if (it == arg.end()) {
      quoted.append(backslashes * 2, L'\\');
      break;
    } else if (*it == L'"') {
      quoted.append(backslashes * 2 + 1, L'\\');
      quoted.push_back(L'"');
    } else {
      quoted.append(backslashes, L'\\');
      quoted.push_back(*it);
    }
  }
  quoted.push_back(L'"');
  return quoted;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  updater_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "com.openturath.ai/updater",
      &flutter::StandardMethodCodec::GetInstance());
  updater_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "quitForUpdate") {
      close_install_armed_ = false;
      close_install_exe_.clear();
      close_install_args_.clear();
      quit_for_update_in_progress_ = true;
      result->Success(flutter::EncodableValue(true));
      PostMessage(GetHandle(), WM_CLOSE, 0, 0);
    } else if (call.method_name() == "armCloseInstall") {
      const auto* map = std::get_if<flutter::EncodableMap>(call.arguments());
      if (!map) {
        result->Success(flutter::EncodableValue(false));
        return;
      }
      auto exe_it = map->find(flutter::EncodableValue("executable"));
      auto args_it = map->find(flutter::EncodableValue("arguments"));
      if (exe_it == map->end() || args_it == map->end()) {
        result->Success(flutter::EncodableValue(false));
        return;
      }
      const auto* exe = std::get_if<std::string>(&exe_it->second);
      const auto* args = std::get_if<flutter::EncodableList>(&args_it->second);
      if (!exe || exe->empty() || !args) {
        result->Success(flutter::EncodableValue(false));
        return;
      }
      std::vector<std::string> parsed_args;
      for (const auto& item : *args) {
        if (const auto* s = std::get_if<std::string>(&item)) {
          parsed_args.push_back(*s);
        }
      }
      close_install_exe_ = *exe;
      close_install_args_ = std::move(parsed_args);
      close_install_armed_ = true;
      result->Success(flutter::EncodableValue(true));
    } else if (call.method_name() == "disarmCloseInstall") {
      close_install_armed_ = false;
      close_install_exe_.clear();
      close_install_args_.clear();
      result->Success(flutter::EncodableValue(true));
    } else {
      result->NotImplemented();
    }
  });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::LaunchCloseInstallIfArmed() {
  if (!close_install_armed_ || quit_for_update_in_progress_ ||
      close_install_exe_.empty()) {
    return;
  }
  close_install_armed_ = false;
  std::wstring cmdline = QuoteWinArg(Utf16FromUtf8Str(close_install_exe_));
  for (const auto& arg : close_install_args_) {
    cmdline.push_back(L' ');
    cmdline.append(QuoteWinArg(Utf16FromUtf8Str(arg)));
  }
  STARTUPINFOW si{};
  si.cb = sizeof(si);
  PROCESS_INFORMATION pi{};
  std::vector<wchar_t> mutable_cmd(cmdline.begin(), cmdline.end());
  mutable_cmd.push_back(L'\0');
  if (::CreateProcessW(nullptr, mutable_cmd.data(), nullptr, nullptr, FALSE,
                       CREATE_NO_WINDOW | CREATE_NEW_PROCESS_GROUP, nullptr,
                       nullptr, &si, &pi)) {
    ::CloseHandle(pi.hProcess);
    ::CloseHandle(pi.hThread);
  }
}

void FlutterWindow::OnDestroy() {
  LaunchCloseInstallIfArmed();
  updater_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == WM_GETMINMAXINFO) {
    const auto monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
    MONITORINFO info{sizeof(MONITORINFO)};
    if (GetMonitorInfo(monitor, &info)) {
      const auto dpi = FlutterDesktopGetDpiForMonitor(monitor);
      auto* limits = reinterpret_cast<MINMAXINFO*>(lparam);
      limits->ptMinTrackSize.x = (std::min)(MulDiv(860, dpi, 96),
          static_cast<int>(info.rcWork.right - info.rcWork.left));
      limits->ptMinTrackSize.y = (std::min)(MulDiv(600, dpi, 96),
          static_cast<int>(info.rcWork.bottom - info.rcWork.top));
    }
    return 0;
  }
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      if (flutter_controller_) flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
