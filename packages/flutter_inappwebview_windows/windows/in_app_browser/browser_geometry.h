#pragma once

#include <windows.h>
#include <algorithm>
#include <cmath>

namespace ecjtu {

inline RECT BrowserPageBounds(HWND window, RECT bounds, double chrome_height,
                              bool docked) {
  const auto dpi = GetDpiForWindow(window);
  bounds.top = static_cast<LONG>(std::ceil(chrome_height * dpi / 96.0));
  if (docked) {
    bounds.left += MulDiv(5, dpi, 96);
    bounds.right -= MulDiv(9, dpi, 96);
    bounds.bottom -= MulDiv(9, dpi, 96);
  }
  bounds.right = (std::max)(bounds.left, bounds.right);
  bounds.bottom = (std::max)(bounds.top, bounds.bottom);
  return bounds;
}

inline void ApplyBrowserDockRegion(HWND window, RECT client, bool docked,
                                   const RECT* page = nullptr, bool redraw = true) {
  HRGN previous = CreateRectRgn(0, 0, 0, 0);
  const bool has_region = GetWindowRgn(window, previous) != ERROR;
  if (!docked) {
    DeleteObject(previous);
    if (has_region) SetWindowRgn(window, nullptr, FALSE);
    return;
  }
  const auto dpi = GetDpiForWindow(window);
  const int top = page ? 0 : MulDiv(44, dpi, 96);
  HRGN region = CreateRectRgn(0, 0, client.right, top);
  const auto margin = MulDiv(8, dpi, 96);
  const auto corner = MulDiv(24, dpi, 96);
  const int left = page ? page->left : MulDiv(4, dpi, 96);
  const int right = page ? page->right : static_cast<int>(client.right) - margin;
  const int bottom = page ? page->bottom : static_cast<int>(client.bottom) - margin;
  HRGN body = CreateRoundRectRgn(left, page ? 0 : top,
      (std::max)(left + 1, right + (page ? 1 : 0)),
      (std::max)(top + 1, bottom + (page ? 1 : 0)), corner, corner);
  CombineRgn(region, region, body, RGN_OR);
  DeleteObject(body);
  const bool unchanged = has_region && EqualRgn(previous, region);
  DeleteObject(previous);
  if (unchanged || !SetWindowRgn(window, region, redraw && page != nullptr))
    DeleteObject(region);
}

}  // namespace ecjtu
