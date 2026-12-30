#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/encodable_value.h>
#include <flutter/plugin_registrar.h>

#include <cstdint>
#include <memory>
#include <optional>
#include <unordered_map>
#include <utility>
#include <vector>

#include "win32_window.h"
#include "ai_chat_window.h"
#include "browser_pane_layout.h"
#include "browser_gpu_texture.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project,
                         bool standalone_browser = false,
                         std::optional<POINT> tab_drag_grip = std::nullopt,
                         HWND standby_owner = nullptr,
                         bool primary = true,
                         HWND workbench_owner = nullptr,
                         bool activate_browser = true);
  virtual ~FlutterWindow();
  std::optional<LRESULT> ForwardCompositedBrowserInput(
      HWND view, UINT message, WPARAM wparam, LPARAM lparam);

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void AddTrayIcon();
  void RemoveTrayIcon();
  bool tray_registered_ = false;
  HANDLE browser_tray_mutex_ = nullptr;
  const bool primary_;
  const HWND workbench_owner_;
  bool owner_close_requested_ = false;
  bool WorkbenchClosed();
  void RequestExit();
  bool exit_requested_ = false;
  bool exit_prepared_ = false;
  void OpenWindow();
  bool SetWindowTheme(bool dark, bool refresh_material = false);
  void NotifyBrowserAttached(bool attached);
  double SetWebPaneExtended(bool extended, double pane_width);
  void ResizeWebPane(double pane_width, bool animate, bool prepare_only, bool allow_growth,
                     double retained_workspace,
                     std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void StepWebPaneResize();
  void FinishWebPaneResize();
  void FitFlutterSurfaceToClient();
  void SetWebPaneWorkspaceWidth(double workspace_width);
  void NotifyWebPaneWorkspaceWidth(int workspace_width);
  RECT FlutterClientArea();
  void NotifyClientViewport();
  void UpdateFlutterViewport(WPARAM sizeType);
  flutter::EncodableMap GetDetachedWebPaneFrame(double workspace_width);
  bool AttachNativeBrowser(HWND browser, int requested_width);
  void BeginNativeBrowserOpen(int requested_width);
  void StartPaneAnimationClock();
  void StopPaneAnimationClock();
  HANDLE pane_animation_timer_ = nullptr;
  PTP_WAIT pane_animation_wait_ = nullptr;
  ULONGLONG browser_close_start_ = 0;
  bool pane_animation_clock_running_ = false;
  int browser_sidebar_attempt_ = 0;
  void DetachNativeBrowser(HWND browser);
  void LayoutNativeBrowser(int pending_client_width = 0);
  void LayoutStandaloneBrowser();
  void UpdateDirectBrowserPopupRegion();
  void SetBrowserFullscreen(bool fullscreen);
  bool browser_fullscreen_ = false;
  bool browser_fullscreen_transition_ = false;
  WINDOWPLACEMENT browser_fullscreen_placement_{sizeof(WINDOWPLACEMENT)};
  LONG_PTR browser_fullscreen_style_ = 0;
  const bool standalone_browser_;
  const std::optional<POINT> tab_drag_grip_;
  POINT standalone_tab_origin_{};
  bool standalone_show_after_attach_ = false;
  bool standalone_show_activated_ = true;
  HWND standby_owner_ = nullptr;
  HANDLE standby_process_ = nullptr;
  HWND detached_standby_parent_ = nullptr;
  std::optional<POINT> pending_detached_grip_;
  bool dragging_single_tab_ = false;
  std::optional<POINT> detached_move_offset_;
  DWORD detached_input_thread_ = 0;
  bool detached_drag_raised_ = false;
  int pending_detached_tab_ = 0;
  int pending_browser_window_ = 0;
  ULONGLONG detached_browser_connect_deadline_ = 0;
  void PrepareDetachedBrowser();
  void StopPreparingDetachedBrowser();
  void RevealDraggedBrowser(POINT grip, HWND source);
  void FinishDetachedDrag();
  void FinishNativeBrowserReveal();
  void InitializeCompositedBrowser();
  void PostAfterFlutterFrame(UINT message, WPARAM value = 0);
  std::vector<std::pair<UINT, WPARAM>> after_flutter_frame_;
  void ReceiveCompositedFrame(bool popup, HANDLE handle, int tab, bool publish = true);
  void PublishCompositedBrowserState();
  void ClearCompositedBrowser();
  bool SendCompositedBrowserAction(const flutter::EncodableMap& action);
  void ApplyNativeSplitterPosition(int cursor_x);
  void RememberNativeBrowserWidth();
  void SetNativeBrowserAiWidth(double logical_width, bool ai_opened_first = false);
  void StepNativeAiAnimation(bool finish = false);
  void ResizeNativeAiDivider(int cursor_x, bool move_workspace_boundary = false);
  void BeginNativeBrowserAnimation(bool closing, int target_outer_width,
                                   int target_pane_width);
  void StepNativeBrowserAnimation(bool finish = false);


  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> close_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> web_pane_channel_;
  flutter::EncodableMap last_client_viewport_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> composited_browser_channel_;
  std::unique_ptr<flutter::PluginRegistrar> composited_browser_registrar_;
  std::unique_ptr<ecjtu::browser::BrowserGpuTexture> composited_page_texture_;
  std::unique_ptr<ecjtu::browser::BrowserGpuTexture> composited_popup_texture_;
  flutter::EncodableMap composited_browser_state_;
  flutter::EncodableMap last_composited_browser_state_;
  std::unordered_map<int, std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>> composited_queries_;
  int next_composited_query_ = 0;
  HWND composited_browser_window_ = nullptr;
  RECT composited_browser_frame_{};
  int composited_browser_layout_width_ = 0;
  ULONGLONG native_browser_reveal_deadline_ = 0;
  bool composited_page_visible_ = false;
  int composited_page_tab_ = 0;
  int composited_popup_tab_ = 0;
  bool composited_popup_visible_ = false;
  bool composited_browser_visible_ = false;
  bool composited_browser_uses_chrome_widget_ = false;
  bool native_browser_slot_clipped_ = false;
  std::optional<DWORD> browser_previous_display_affinity_;
  std::optional<RECT> browser_popup_bounds_;
  std::optional<RECT> pending_popup_bounds_;
  WPARAM popup_revision_ = 0;
  std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> popup_ready_;
  std::unordered_map<int, RECT> browser_submenus_;
  bool composited_browser_requires_native_ = false;
  bool composited_browser_input_focused_ = false;
  std::wstring browser_profile_claim_;
  std::unique_ptr<AiChatWindow> ai_chat_window_;
  UINT_PTR close_timeout_ = 0;
  bool window_theme_configured_ = false;
  bool window_theme_dark_ = false;
  int browser_color_scheme_ = -1;
  bool window_backdrop_applied_ = false;
  bool web_pane_extended_ = false;
  bool web_pane_ai_only_ = false;
  bool web_pane_was_maximized_ = false;
  WINDOWPLACEMENT web_pane_previous_placement_{sizeof(WINDOWPLACEMENT)};
  RECT web_pane_base_rect_{};
  int web_pane_base_width_ = 0;
  UINT_PTR web_pane_resize_timer_ = 0;
  int64_t web_pane_surface_sequence_ = 0;
  int64_t web_pane_surface_to_retire_ = 0;
  ULONGLONG web_pane_resize_started_ = 0;
  RECT web_pane_resize_from_{};
  RECT web_pane_resize_to_{};
  std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> web_pane_resize_result_;

  int web_pane_workspace_width_ = 0;
  int web_pane_pane_width_ = 0;
  int web_pane_resize_pane_width_ = 0;
  bool web_pane_resize_left_ = false;
  bool web_pane_manually_resized_ = false;
  bool web_pane_applying_resize_ = false;
  bool web_pane_sizing_ = false;
  SIZE web_pane_size_before_drag_{};
  HWND native_browser_ = nullptr;
  HWND native_browser_slot_ = nullptr;
  SIZE native_browser_backing_size_{};
  int standalone_toolbar_pixels_ = -1;
  HMONITOR browser_monitor_ = nullptr;
  int native_ai_width_ = 0;
  bool native_ai_before_browser_ = false;
  int native_ai_left_ = 0;
  int native_ai_original_left_ = 0;
  int native_ai_expanded_left_ = 0;
  int native_ai_growth_ = 0;
  int native_pre_ai_pane_ = 0;
  int native_ai_start_client_ = 0;
  int native_ai_start_pane_ = 0;
  int native_ai_start_width_ = 0;
  int native_ai_restore_pane_ = 0;
  HWND address_drop_window_ = nullptr;
  ULONGLONG native_ai_animation_start_ = 0;
  RECT native_ai_animation_from_{};
  RECT native_ai_animation_to_{};
  bool native_ai_animation_closing_ = false;
  int native_ai_visual_width_ = -1;
  bool native_ai_resizing_ = false;
  double native_ai_pending_width_ = -1;
  int native_workspace_backing_width_ = 0;
  bool native_workspace_live_resize_ = false;
  int workspace_surface_inset_ = 0;
  int left_resize_surface_span_ = 0;
  RECT native_live_resize_anchor_{};
  ecjtu::PaneResizeEdge native_pane_resize_edge_ = ecjtu::PaneResizeEdge::kNone;
  int native_workspace_viewport_width_ = 0;
  HWND native_splitter_ = nullptr;
  HWND native_ai_splitter_ = nullptr;
  int native_browser_width_ = 0;
  int flutter_browser_divider_x_ = -1;
  int flutter_ai_divider_x_ = -1;
  int native_base_outer_width_ = 0;
  int native_base_client_width_ = 0;
  bool native_base_was_maximized_ = false;
  bool native_animation_closing_ = false;
  bool native_animation_running_ = false;
  ULONGLONG native_animation_started_ = 0;
  int native_animation_from_left_ = 0;
  int native_animation_to_left_ = 0;
  int native_browser_open_left_ = 0;
  HWND native_browser_close_requested_ = nullptr;
  int native_animation_from_outer_width_ = 0;
  int native_animation_to_outer_width_ = 0;
  int native_animation_from_pane_width_ = 0;
  int native_animation_to_pane_width_ = 0;
  int native_animation_layout_pane_width_ = 0;
  int native_animation_workspace_width_ = 0;
  int native_resize_pending_width_ = 0;
  bool native_resize_pending_ = false;
  bool native_resize_dragging_ = false;
  int native_resize_drag_browser_width_ = 0;
  int native_resize_drag_workspace_width_ = 0;
  bool native_resize_drag_surfaces_prepared_ = false;
  RECT native_resize_drag_outer_rect_{};
  int native_splitter_pending_x_ = 0;
  bool native_splitter_pending_ = false;
  bool native_splitter_dragging_ = false;
  bool native_splitter_pending_ai_ = false;
  flutter::DartProject project_;
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
