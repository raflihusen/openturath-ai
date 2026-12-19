#include <algorithm>
#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Single-instance guard: prevent multiple running instances from locking
  // the user profile, WebView2 UDF, or colliding during background OTA updates.
  HANDLE instance_mutex = ::CreateMutexW(
      nullptr, TRUE, L"Local\\OpenTurathAI_SingleInstance_Mutex");
  if (instance_mutex != nullptr &&
      ::GetLastError() == ERROR_ALREADY_EXISTS) {
    HWND existing =
        ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"OpenTurath AI");
    if (existing != nullptr) {
      if (::IsIconic(existing)) {
        ::ShowWindow(existing, SW_RESTORE);
      }
      ::SetForegroundWindow(existing);
    }
    ::CloseHandle(instance_mutex);
    return EXIT_SUCCESS;
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  // Keep fixed-size desktop window clamped inside the primary monitor workarea
  // so small laptops (e.g. 1366x768 or 1080p at 125-150% scale) are never clipped.
  RECT workArea = {0, 0, 1280, 960};
  ::SystemParametersInfo(SPI_GETWORKAREA, 0, &workArea, 0);
  const int maxW = std::max<int>(640, (workArea.right - workArea.left) - 24);
  const int maxH = std::max<int>(540, (workArea.bottom - workArea.top) - 48);
  const int winW = std::min<int>(920, maxW);
  const int winH = std::min<int>(920, maxH);
  Win32Window::Point origin(
      workArea.left + std::max<int>(0, ((workArea.right - workArea.left) - winW) / 2),
      workArea.top + std::max<int>(0, ((workArea.bottom - workArea.top) - winH) / 2));
  Win32Window::Size size(winW, winH);
  if (!window.Create(L"OpenTurath AI", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (instance_mutex != nullptr) {
    ::CloseHandle(instance_mutex);
  }
  return EXIT_SUCCESS;
}
