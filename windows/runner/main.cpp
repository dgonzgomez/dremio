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

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"Dremio", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  // Alt+Enter toggles full screen. It's taken here, before the Flutter view
  // sees it, so it never also presses the focused button, and Windows never
  // goes looking for a menu shortcut (which plays the error sound).
  bool swallow_enter_up = false;
  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    if (msg.wParam == VK_RETURN) {
      const bool alt = (msg.lParam & (1 << 29)) != 0;
      const bool repeat = (msg.lParam & (1 << 30)) != 0;
      if (msg.message == WM_SYSKEYDOWN && alt) {
        if (!repeat) window.ToggleFullScreen();
        swallow_enter_up = true;
        continue;
      }
      if (swallow_enter_up && msg.message == WM_KEYDOWN) {
        // Alt was let go first and Enter is still held: not a new press.
        if (repeat) continue;
        swallow_enter_up = false;
      }
      if (swallow_enter_up &&
          (msg.message == WM_SYSKEYUP || msg.message == WM_KEYUP)) {
        swallow_enter_up = false;
        continue;
      }
    }
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
