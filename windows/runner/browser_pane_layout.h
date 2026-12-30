#ifndef RUNNER_BROWSER_PANE_LAYOUT_H_
#define RUNNER_BROWSER_PANE_LAYOUT_H_

#include <windows.h>

#include <algorithm>

// Geometry rules for the docked browser layout.
//
// The main window contains three real child regions: the Flutter workspace on
// the left, a draggable divider, and the browser region on the right. Exactly
// one owner (the runner) commits all three rectangles together, so a drag can
// never move the region the user is not touching.
//
//   left outer edge   -> the browser region keeps its width, so the browser's
//                        screen rectangle and the WebView bounds are unchanged
//                        and only the workspace absorbs the difference.
//   divider drag      -> the window rectangle is frozen; the two regions are
//                        redistributed inside it.
//   right outer edge  -> the workspace keeps its width; only the browser
//                        region changes.
//
// These functions are deliberately free of HWND state so the same code that
// runs in the window procedure can be asserted directly in tests.

namespace ecjtu {

// Which outer edge the user is dragging.
enum class PaneResizeEdge { kNone, kLeft, kRight };

inline PaneResizeEdge PaneResizeEdgeForSizingEdge(WPARAM edge) {
  const UINT value = static_cast<UINT>(edge);
  if (value == WMSZ_LEFT || value == WMSZ_TOPLEFT ||
      value == WMSZ_BOTTOMLEFT) {
    return PaneResizeEdge::kLeft;
  }
  if (value == WMSZ_RIGHT || value == WMSZ_TOPRIGHT ||
      value == WMSZ_BOTTOMRIGHT) {
    return PaneResizeEdge::kRight;
  }
  return PaneResizeEdge::kNone;
}

// The three committed rectangles, in main-window client coordinates.
struct PaneLayout {
  RECT workspace{};
  RECT splitter{};
  RECT browser{};
  int client_width = 0;
  int pane_width = 0;
  int workspace_width = 0;
};

// The widths a resize resolves to.
struct PaneResize {
  int client_width = 0;
  int pane_width = 0;
  int workspace_width = 0;
};

// Fixed metrics of one main window, in physical pixels.
struct PaneMetrics {
  int nonclient_width = 0;
  int minimum_workspace = 0;
  int minimum_pane = 0;
  int splitter_width = 0;
};

// Use spare monitor width first. A maximized window splits its existing area.
inline int PaneOpeningWidth(int requested, int available_growth,
                            int minimum, bool maximized) {
  if (maximized) return requested;
  return std::min(requested, std::max(minimum, available_growth));
}

inline int PaneClampWidth(int pane_width, int client_width,
                          int minimum_workspace, int splitter_width) {
  const int available =
      std::max(0, client_width - minimum_workspace - splitter_width);
  return std::clamp(pane_width, 0, available);
}

// Constrains a proposed client width to the pane rules and reports the widths
// that result. A left drag never changes the browser width; a right drag never
// changes the workspace width; both grow the window when the other region would
// fall below its minimum.
inline PaneResize ResolvePaneResize(PaneResizeEdge edge,
                                    int proposed_client_width, int pane_width,
                                    int workspace_width, int minimum_workspace,
                                    int minimum_pane, int splitter_width) {
  const int divider = std::max(0, splitter_width);
  PaneResize result;
  if (edge == PaneResizeEdge::kLeft) {
    const int pane = std::max(0, pane_width);
    result.client_width =
        std::max(proposed_client_width, minimum_workspace + divider + pane);
    result.pane_width = pane;
    result.workspace_width =
        std::max(0, result.client_width - divider - pane);
  } else if (edge == PaneResizeEdge::kRight) {
    const int workspace = std::max(minimum_workspace, workspace_width);
    result.client_width =
        std::max(proposed_client_width, workspace + divider + minimum_pane);
    result.workspace_width = workspace;
    result.pane_width =
        std::max(0, result.client_width - divider - workspace);
  } else {
    result.client_width = std::max(0, proposed_client_width);
    result.pane_width = PaneClampWidth(pane_width, result.client_width,
                                       minimum_workspace, divider);
    result.workspace_width =
        std::max(0, result.client_width - divider - result.pane_width);
  }
  return result;
}

// Applies the pane rules to the outer window rectangle the window procedure
// receives in WM_SIZING, editing it in place for the dragged edge only.
inline PaneResize ConstrainSizingRect(PaneResizeEdge edge, RECT* proposed,
                                      const PaneMetrics& metrics,
                                      int pane_width, int workspace_width) {
  const int proposed_client =
      std::max(0, static_cast<int>(proposed->right - proposed->left) -
                      metrics.nonclient_width);
  const PaneResize resolved =
      ResolvePaneResize(edge, proposed_client, pane_width, workspace_width,
                        metrics.minimum_workspace, metrics.minimum_pane,
                        metrics.splitter_width);
  const LONG outer_width = resolved.client_width + metrics.nonclient_width;
  if (edge == PaneResizeEdge::kLeft) {
    proposed->left = proposed->right - outer_width;
  } else if (edge == PaneResizeEdge::kRight) {
    proposed->right = proposed->left + outer_width;
  }
  return resolved;
}

// Splits a client area into the three committed rectangles.
inline PaneLayout ComputePaneLayout(int client_width, int client_height,
                                    int pane_width, int minimum_workspace,
                                    int splitter_width) {
  PaneLayout layout;
  layout.client_width = std::max(0, client_width);
  const int height = std::max(0, client_height);
  const int divider = std::max(0, splitter_width);
  layout.pane_width = PaneClampWidth(pane_width, layout.client_width,
                                     minimum_workspace, divider);
  layout.workspace_width =
      std::max(0, layout.client_width - divider - layout.pane_width);
  layout.workspace = RECT{0, 0, layout.workspace_width, height};
  layout.splitter = RECT{layout.workspace_width, 0,
                         layout.workspace_width + divider, height};
  layout.browser = RECT{layout.workspace_width + divider, 0,
                        layout.client_width, height};
  return layout;
}

}  // namespace ecjtu

#endif  // RUNNER_BROWSER_PANE_LAYOUT_H_
