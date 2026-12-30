#ifndef RUNNER_BROWSER_PANE_OWNER_H_
#define RUNNER_BROWSER_PANE_OWNER_H_

#include <windows.h>

#include <algorithm>
#include <cmath>

#include "../../packages/flutter_inappwebview_windows/windows/utils/native_browser_bridge.h"
#include "browser_pane_layout.h"

// The single owner of the docked browser layout.
//
// The main window holds three real child regions: the Flutter workspace, the
// divider, and the browser region. This class commits all three rectangles in
// one DeferWindowPos batch, so a drag on one edge can never move the region the
// user is not touching:
//
//   left outer edge  -> the browser region keeps its width, so its screen
//                       rectangle and the WebView bounds stay identical.
//   divider drag     -> the window rectangle is frozen; only the split moves.
//   right outer edge -> the workspace keeps its width.
//
// Docking is a real Win32 reparent of one live browser window: the same HWND
// (and therefore the same WebView2 controller and page) becomes a child region
// of the main window, and undocking restores its own top-level frame and
// bounds. No page is recreated in either direction.
//
// Both the runner and the automated native tests compile this header, so the
// behaviour asserted by the tests is the behaviour the product runs.

namespace ecjtu {

class BrowserPaneOwner {
 public:
  // Records the windows this owner arranges. The browser handle is supplied by
  // Attach/Release, not here.
  void SetHostWindows(HWND main, HWND flutter_view, HWND splitter) {
    main_ = main;
    flutter_view_ = flutter_view;
    splitter_ = splitter;
  }

  void SetFlutterView(HWND flutter_view) { flutter_view_ = flutter_view; }

  HWND browser() const { return browser_; }
  bool docked() const { return browser_ != nullptr && IsWindow(browser_); }
  int pane_width() const { return pane_width_; }
  int workspace_width() const { return workspace_width_; }

  // Current metrics derived from the main window, in physical pixels.
  PaneMetrics Metrics() const {
    PaneMetrics metrics;
    if (!IsWindow(main_)) return metrics;
    metrics.minimum_workspace = Scale(kBrowserWorkspaceMinimumWidth);
    metrics.minimum_pane = Scale(kBrowserPaneMinimumWidth);
    metrics.splitter_width = std::max(1, Scale(kBrowserSplitterWidth));
    RECT outer{}, client{};
    if (GetWindowRect(main_, &outer) && GetClientRect(main_, &client)) {
      metrics.nonclient_width =
          static_cast<int>((outer.right - outer.left) -
                           (client.right - client.left));
    }
    return metrics;
  }

  // Smallest outer width that still satisfies both minimum regions.
  int MinimumOuterWidth() const {
    const PaneMetrics metrics = Metrics();
    return metrics.minimum_workspace + metrics.splitter_width +
           metrics.minimum_pane + metrics.nonclient_width;
  }

  // Docks a live browser window into the right region. The main window is not
  // resized here: the caller owns window growth so the browser never appears
  // before the window it lives in.
  void Attach(HWND browser, int requested_pane_width) {
    if (browser == nullptr || !IsWindow(browser)) return;
    if (browser_ == browser && docked()) {
      if (requested_pane_width > 0) pane_width_ = requested_pane_width;
      Layout();
      return;
    }
    if (docked()) Release(false);
    browser_ = browser;
    saved_style_ = GetWindowLongPtrW(browser, GWL_STYLE);
    saved_ex_style_ = GetWindowLongPtrW(browser, GWL_EXSTYLE);
    saved_parent_ = GetParent(browser);
    GetWindowRect(browser, &saved_rect_);
    const int width = std::max(0, requested_pane_width);
    pane_width_ = width > 0 ? width : PaneFallbackWidth();
    MakeChildOfMainWindow();
    Layout();
  }

  // Undocks: the browser becomes its own top-level window again and the main
  // window gives the pane width back to the workspace.
  void Detach() {
    if (!docked()) {
      Release();
      return;
    }
    const int occupied_width = pane_width_ + SplitterWidth();
    RestoreTopLevelFrame(saved_rect_.left, saved_rect_.top,
                         saved_rect_.right - saved_rect_.left,
                         saved_rect_.bottom - saved_rect_.top);
    browser_ = nullptr;
    pane_width_ = 0;
    HideSplitter();
    ShrinkMainWindowByPaneWidth(occupied_width);
    Layout();
  }

  bool ReplaceBrowser(HWND replacement) {
    if (!docked() || !IsWindow(replacement) || replacement == browser_) {
      return false;
    }
    const HWND previous = browser_;
    ShowWindow(previous, SW_HIDE);
    RestoreTopLevelFrame(saved_rect_.left, saved_rect_.top,
                         saved_rect_.right - saved_rect_.left,
                         saved_rect_.bottom - saved_rect_.top, false);
    ShowWindow(previous, SW_HIDE);
    browser_ = replacement;
    saved_style_ = GetWindowLongPtrW(replacement, GWL_STYLE);
    saved_ex_style_ = GetWindowLongPtrW(replacement, GWL_EXSTYLE);
    saved_parent_ = GetParent(replacement);
    GetWindowRect(replacement, &saved_rect_);
    MakeChildOfMainWindow();
    Layout();
    return true;
  }

  // Forgets the browser without resizing the main window. Used when the
  // browser is being destroyed or the account changed.
  void Release(bool shrink_main = true) {
    const int occupied_width = pane_width_ + SplitterWidth();
    browser_ = nullptr;
    pane_width_ = 0;
    HideSplitter();
    if (shrink_main) ShrinkMainWindowByPaneWidth(occupied_width);
    Layout();
  }

  // Commits the three region rectangles in one batch.
  void Layout() {
    if (!IsWindow(main_)) return;
    RECT client{};
    GetClientRect(main_, &client);
    const int height = static_cast<int>(client.bottom - client.top);
    if (!docked()) {
      if (IsWindow(splitter_)) ShowWindow(splitter_, SW_HIDE);
      if (flutter_view_ != nullptr && IsWindow(flutter_view_)) {
        SetWindowPos(flutter_view_, nullptr, 0, 0, client.right, client.bottom,
                     SWP_NOZORDER | SWP_NOACTIVATE);
      }
      workspace_width_ = static_cast<int>(client.right);
      return;
    }
    const PaneMetrics metrics = Metrics();
    const PaneLayout layout =
        ComputePaneLayout(client.right, height, pane_width_,
                          metrics.minimum_workspace, SplitterWidth());
    pane_width_ = layout.pane_width;
    workspace_width_ = layout.workspace_width;
    HDWP positions = BeginDeferWindowPos(3);
    if (positions != nullptr && IsWindow(flutter_view_)) {
      positions = DeferWindowPos(positions, flutter_view_, nullptr,
                                 layout.workspace.left, layout.workspace.top,
                                 layout.workspace.right - layout.workspace.left,
                                 layout.workspace.bottom - layout.workspace.top,
                                 SWP_NOZORDER | SWP_NOACTIVATE);
    }
    if (positions != nullptr && IsWindow(splitter_)) {
      positions = DeferWindowPos(positions, splitter_, nullptr,
                                 layout.splitter.left, layout.splitter.top,
                                 layout.splitter.right - layout.splitter.left,
                                 layout.splitter.bottom - layout.splitter.top,
                                 SWP_NOZORDER | SWP_NOACTIVATE);
    }
    if (positions != nullptr && IsWindow(browser_)) {
      positions = DeferWindowPos(positions, browser_, nullptr,
                                 layout.browser.left, layout.browser.top,
                                 layout.browser.right - layout.browser.left,
                                 layout.browser.bottom - layout.browser.top,
                                 SWP_NOZORDER | SWP_NOACTIVATE |
                                     SWP_NOSENDCHANGING);
    }
    if (positions != nullptr) {
      EndDeferWindowPos(positions);
    } else {
      if (IsWindow(flutter_view_)) {
        SetWindowPos(flutter_view_, nullptr, layout.workspace.left,
                     layout.workspace.top,
                     layout.workspace.right - layout.workspace.left,
                     layout.workspace.bottom - layout.workspace.top,
                     SWP_NOZORDER | SWP_NOACTIVATE);
      }
      if (IsWindow(splitter_)) {
        SetWindowPos(splitter_, nullptr, layout.splitter.left,
                     layout.splitter.top,
                     layout.splitter.right - layout.splitter.left,
                     layout.splitter.bottom - layout.splitter.top,
                     SWP_NOZORDER | SWP_NOACTIVATE);
      }
      if (IsWindow(browser_)) {
        SetWindowPos(browser_, nullptr, layout.browser.left, layout.browser.top,
                     layout.browser.right - layout.browser.left,
                     layout.browser.bottom - layout.browser.top,
                     SWP_NOZORDER | SWP_NOACTIVATE | SWP_NOSENDCHANGING);
      }
    }
    if (IsWindow(splitter_)) {
      ShowWindow(splitter_, docked() ? SW_SHOWNA : SW_HIDE);
    }
  }

  // Handles WM_SIZING. Returns true when this owner constrained the proposed
  // rectangle. The dragged edge is the only edge that moves.
  bool OnSizing(WPARAM edge, RECT* proposed) {
    if (!docked() || proposed == nullptr) return false;
    const PaneResizeEdge resize_edge = PaneResizeEdgeForSizingEdge(edge);
    if (resize_edge == PaneResizeEdge::kNone) return false;
    PaneMetrics metrics = Metrics();
    // The resize resolution and the committed layout must agree on the divider
    // width, otherwise the two regions drift apart by the rounding difference.
    metrics.splitter_width = SplitterWidth();
    const PaneResize resolved =
        ConstrainSizingRect(resize_edge, proposed, metrics, pane_width_,
                            workspace_width_);
    pane_width_ = resolved.pane_width;
    workspace_width_ = resolved.workspace_width;
    return true;
  }

  // Handles WM_SIZE: the pane keeps its width and the workspace absorbs the
  // change; the browser rectangle therefore does not move on a height-only or
  // left-edge resize.
  void OnSize() {
    if (!IsWindow(main_)) return;
    if (!docked()) {
      Layout();
      return;
    }
    RECT client{};
    GetClientRect(main_, &client);
    const PaneMetrics metrics = Metrics();
    const int available =
        std::max(0, static_cast<int>(client.right) -
                        metrics.minimum_workspace - SplitterWidth());
    if (pane_width_ > available) pane_width_ = available;
    if (pane_width_ <= 0) {
      // The window shrank below the pane minimum: keep the pane as small as
      // the rules allow rather than dropping it out of the layout.
      pane_width_ = std::max(0, std::min(metrics.minimum_pane, available));
    }
    Layout();
  }

  // The width the pane takes when no explicit request reached this owner.
  int PaneFallbackWidth() const {
    if (pane_width_ > 0) return pane_width_;
    return Scale(kBrowserPaneMinimumWidth);
  }

  // Sets the pane width directly (divider drag). The value is clamped by the
  // same rules as an outer-edge drag.
  void SetPaneWidth(int width) {
    if (!IsWindow(main_)) return;
    RECT client{};
    GetClientRect(main_, &client);
    const PaneMetrics metrics = Metrics();
    pane_width_ = PaneClampWidth(width, client.right, metrics.minimum_workspace,
                                 SplitterWidth());
    workspace_width_ =
        std::max(0, static_cast<int>(client.right) - SplitterWidth() - pane_width_);
  }

  // Test-only: pin the splitter width so geometry assertions do not depend on
  // the DPI of the machine running the test.
  void SetSplitterWidthOverride(int width) { splitter_width_override_ = width; }

 private:
  // Splitter width in physical pixels; the override pins it for tests so
  // geometry assertions do not depend on the DPI of the test machine.
  int SplitterWidth() const {
    if (splitter_width_override_ > 0) return splitter_width_override_;
    return std::max(1, Scale(kBrowserSplitterWidth));
  }

  int Scale(double logical) const {
    UINT dpi = IsWindow(main_) ? GetDpiForWindow(main_) : 96;
    if (dpi == 0) dpi = 96;
    return static_cast<int>(logical * dpi / 96.0 + 0.5);
  }

  void HideSplitter() {
    if (IsWindow(splitter_)) ShowWindow(splitter_, SW_HIDE);
  }

  void MakeChildOfMainWindow() {
    if (!IsWindow(browser_) || !IsWindow(main_)) return;
    const LONG_PTR style = GetWindowLongPtrW(browser_, GWL_STYLE);
    const LONG_PTR ex_style = GetWindowLongPtrW(browser_, GWL_EXSTYLE);
    const LONG_PTR child_style =
        (style & ~(WS_POPUP | WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU |
                   WS_THICKFRAME | WS_MINIMIZEBOX | WS_MAXIMIZEBOX |
                   WS_OVERLAPPEDWINDOW)) |
        WS_CHILD | WS_CLIPCHILDREN | WS_CLIPSIBLINGS;
    SetWindowLongPtrW(browser_, GWL_STYLE, child_style);
    SetWindowLongPtrW(browser_, GWL_EXSTYLE,
                      ex_style & ~(WS_EX_APPWINDOW | WS_EX_TOPMOST |
                                   WS_EX_WINDOWEDGE | WS_EX_CLIENTEDGE |
                                   WS_EX_DLGMODALFRAME));
    SetParent(browser_, main_);
    SetWindowPos(browser_, nullptr, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE |
                     SWP_FRAMECHANGED);
    ShowWindow(browser_, SW_SHOWNA);
  }

  void RestoreTopLevelFrame(int x, int y, int width, int height,
                            bool show = true) {
    if (!IsWindow(browser_)) return;
    SetParent(browser_, saved_parent_);
    SetWindowLongPtrW(browser_, GWL_STYLE, saved_style_);
    SetWindowLongPtrW(browser_, GWL_EXSTYLE, saved_ex_style_);
    SetWindowPos(browser_, nullptr, x, y, std::max(1, width),
                 std::max(1, height),
                 SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED |
                     (show ? SWP_SHOWWINDOW : 0));
  }

  void ShrinkMainWindowByPaneWidth(int occupied_width) {
    if (!IsWindow(main_) || occupied_width <= 0) return;
    if (IsZoomed(main_) || IsIconic(main_)) return;
    RECT outer{};
    if (!GetWindowRect(main_, &outer)) return;
    const int width = static_cast<int>(outer.right - outer.left);
    const int target = std::max(
        Scale(kBrowserWorkspaceMinimumWidth) + Metrics().nonclient_width,
        width - occupied_width);
    SetWindowPos(main_, nullptr, outer.left, outer.top, target,
                 outer.bottom - outer.top, SWP_NOZORDER | SWP_NOACTIVATE);
  }

  HWND main_ = nullptr;
  HWND flutter_view_ = nullptr;
  HWND splitter_ = nullptr;
  HWND browser_ = nullptr;
  int pane_width_ = 0;
  int workspace_width_ = 0;
  int splitter_width_override_ = 0;
  LONG_PTR saved_style_ = 0;
  LONG_PTR saved_ex_style_ = 0;
  HWND saved_parent_ = nullptr;
  RECT saved_rect_{};
};

}  // namespace ecjtu

#endif  // RUNNER_BROWSER_PANE_OWNER_H_
