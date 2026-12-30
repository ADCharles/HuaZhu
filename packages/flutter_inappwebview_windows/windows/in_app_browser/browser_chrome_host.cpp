#include "browser_chrome_host.h"
#include "../utils/window_resize.h"
#include <flutter/standard_method_codec.h>
#include <flutter/method_result_functions.h>
#include <filesystem>
#include <algorithm>
#include <cmath>
#include <utility>
#include <vector>
#include <dwmapi.h>

// Flutter's Windows multi-view entry point is exported by the engine and
// declared in flutter_windows_internal.h, which is absent from the SDK bundle.
extern "C" FLUTTER_EXPORT FlutterDesktopViewControllerRef
FlutterDesktopEngineCreateViewController(FlutterDesktopEngineRef engine,
    const struct FlutterDesktopViewControllerProperties* properties);
struct FlutterDesktopViewControllerProperties {
  int width;
  int height;
};

namespace flutter_inappwebview_plugin {
class BrowserChromeEngine {
 public:
  static std::shared_ptr<BrowserChromeEngine> acquire(const std::filesystem::path& dataRoot) {
    static std::weak_ptr<BrowserChromeEngine> shared;
    if (auto engine = shared.lock()) return engine;
    auto engine = std::make_shared<BrowserChromeEngine>(dataRoot);
    if (!engine->anchor_) return {};
    shared = engine;
    return engine;
  }

  explicit BrowserChromeEngine(const std::filesystem::path& dataRoot) {
    wchar_t executable[32768]{};
    GetModuleFileNameW(nullptr, executable, 32768);
    const auto root = dataRoot.empty()
      ? std::filesystem::path(executable).parent_path() / L"data" : dataRoot;
    const auto assets = root / L"flutter_assets";
    const auto icu = root / L"icudtl.dat";
    const auto aot = root / L"app.so";
    FlutterDesktopEngineProperties properties{};
    properties.assets_path = assets.c_str();
    properties.icu_data_path = icu.c_str();
    properties.aot_library_path = aot.c_str();
    properties.dart_entrypoint = "browserChromeMain";
    properties.ui_thread_policy = RunOnSeparateThread;
    properties.gpu_preference = LowPowerPreference;
    const auto engine = FlutterDesktopEngineCreate(&properties);
    if (!engine) return;
    // Keep the implicit view hidden. Browser windows are removable views on
    // the same raster thread, so closing one cannot tear down another's engine.
    anchor_ = FlutterDesktopViewControllerCreate(1, 1, engine);
    if (!anchor_) return;
    engine_ = engine;
    const auto registrar = FlutterDesktopEngineGetPluginRegistrar(
        engine_, "EcjtuBrowserChrome");
    registrar_ = std::make_unique<flutter::PluginRegistrar>(registrar);
  }

  ~BrowserChromeEngine() {
    registrar_.reset();
    if (anchor_) FlutterDesktopViewControllerDestroy(anchor_);
  }

  FlutterDesktopViewControllerRef createView(int width, int height) const {
    const FlutterDesktopViewControllerProperties properties{width, height};
    return FlutterDesktopEngineCreateViewController(engine_, &properties);
  }

  flutter::BinaryMessenger* messenger() const { return registrar_->messenger(); }
  flutter::TextureRegistrar* textureRegistrar() const { return registrar_->texture_registrar(); }
  bool graphicsAdapter(IDXGIAdapter** adapter) const {
    return FlutterDesktopEngineGetGraphicsAdapter(engine_, adapter);
  }

  void afterFrame(std::function<void()> callback) {
    const bool pending = !callbacks_.empty();
    callbacks_.push_back(std::move(callback));
    if (pending) return;
    FlutterDesktopEngineSetNextFrameCallback(engine_, [](void* data) {
      auto* self = static_cast<BrowserChromeEngine*>(data);
      auto callbacks = std::exchange(self->callbacks_, {});
      for (auto& callback : callbacks) callback();
    }, this);
  }

 private:
  FlutterDesktopEngineRef engine_ = nullptr;
  FlutterDesktopViewControllerRef anchor_ = nullptr;
  std::unique_ptr<flutter::PluginRegistrar> registrar_;
  std::vector<std::function<void()>> callbacks_;
};

namespace {
constexpr UINT kLayoutChrome = WM_APP + 0x4f1;
constexpr UINT kFirstChromeFrame = WM_APP + 0x4f2;
constexpr UINT kPublishChrome = WM_APP + 0x4f3;
constexpr UINT kChromeFrame = WM_APP + 0x4f4;
double number(const flutter::EncodableMap& map, const char* key) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return 0;
  if (auto d = std::get_if<double>(&it->second)) return *d;
  if (auto i = std::get_if<int32_t>(&it->second)) return *i;
  return 0;
}
using Value = flutter::EncodableValue;

RECT popupBounds(const flutter::EncodableMap& map, double scale) {
  return {static_cast<LONG>(std::floor(number(map, "left") * scale)),
    static_cast<LONG>(std::floor(number(map, "top") * scale)),
    static_cast<LONG>(std::ceil(number(map, "right") * scale)),
    static_cast<LONG>(std::ceil(number(map, "bottom") * scale))};
}

Value capturePopupBackdrop(HWND window, RECT bounds, int chromeBottom) {
  const HWND root = GetAncestor(window, GA_ROOT);
  if (!root || !IsWindowVisible(root) || IsIconic(root)) return {};
  RECT client{};
  if (!GetClientRect(window, &client) || !IntersectRect(&bounds, &bounds, &client))
    return {};
  const LONG width = bounds.right - bounds.left;
  const LONG height = bounds.bottom - bounds.top;
  if (width > 900 || height > 800) return {};
  POINT origin{bounds.left, bounds.top};
  if (!ClientToScreen(window, &origin)) return {};
  const POINT corners[] = {{origin.x, origin.y}, {origin.x + width - 1, origin.y},
    {origin.x, origin.y + height - 1}, {origin.x + width - 1, origin.y + height - 1}};
  for (const POINT& corner : corners) {
    if (GetAncestor(WindowFromPoint(corner), GA_ROOT) != root) return {};
  }
  const RECT screenBounds{origin.x, origin.y, origin.x + width, origin.y + height};
  for (HWND above = GetWindow(root, GW_HWNDPREV); above;
       above = GetWindow(above, GW_HWNDPREV)) {
    if (!IsWindowVisible(above) || IsIconic(above)) continue;
    DWORD cloaked = 0;
    if (SUCCEEDED(DwmGetWindowAttribute(above, DWMWA_CLOAKED,
                                       &cloaked, sizeof(cloaked))) && cloaked) continue;
    RECT obstruction{}, overlap{};
    if (FAILED(DwmGetWindowAttribute(above, DWMWA_EXTENDED_FRAME_BOUNDS,
                                     &obstruction, sizeof(obstruction))) &&
        !GetWindowRect(above, &obstruction)) continue;
    if (IntersectRect(&overlap, &screenBounds, &obstruction)) return {};
  }

  const HDC screen = GetDC(nullptr);
  if (!screen) return {};
  const HDC memory = CreateCompatibleDC(screen);
  BITMAPINFO info{};
  info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  info.bmiHeader.biWidth = width;
  info.bmiHeader.biHeight = -height;
  info.bmiHeader.biPlanes = 1;
  info.bmiHeader.biBitCount = 32;
  info.bmiHeader.biCompression = BI_RGB;
  void* buffer = nullptr;
  const HBITMAP bitmap = memory
    ? CreateDIBSection(memory, &info, DIB_RGB_COLORS, &buffer, nullptr, 0)
    : nullptr;
  Value result;
  if (bitmap && buffer) {
    const HGDIOBJ old = SelectObject(memory, bitmap);
    if (BitBlt(memory, 0, 0, width, height, screen, origin.x, origin.y, SRCCOPY)) {
      GdiFlush();
      const auto* first = static_cast<const uint8_t*>(buffer);
      std::vector<uint8_t> pixels(first, first + width * height * 4);
      // Flutter already paints the live toolbar above the WebView.
      const auto chromeRows = std::clamp(chromeBottom - bounds.top, 0L, height);
      const size_t chromePixels = static_cast<size_t>(chromeRows) * width * 4;
      std::fill_n(pixels.begin(), chromePixels, 0);
      for (size_t i = chromePixels + 3; i < pixels.size(); i += 4) pixels[i] = 255;
      result = Value(flutter::EncodableList{
        Value(static_cast<int32_t>(width)), Value(static_cast<int32_t>(height)),
        Value(std::move(pixels))});
    }
    SelectObject(memory, old);
  }
  if (bitmap) DeleteObject(bitmap);
  if (memory) DeleteDC(memory);
  ReleaseDC(nullptr, screen);
  return result;
}

}

std::shared_ptr<BrowserChromeEngine> BrowserChromeHost::acquireEngine(
    const std::filesystem::path& dataRoot) {
  return BrowserChromeEngine::acquire(dataRoot);
}

BrowserChromeHost::BrowserChromeHost(HWND parent, std::function<Map()> state,
  std::function<void(const Map&)> action, std::function<void(double)> height,
  std::function<void()> firstFrame, Service service,
  std::function<void(HWND)> dismissNativeMenu, const std::filesystem::path& dataRoot,
  bool retainBackingWidth)
  : parent_(parent), retainBackingWidth_(retainBackingWidth), state_(std::move(state)), service_(std::move(service)),
    dismissNativeMenu_(std::move(dismissNativeMenu)),
    firstFrame_(std::move(firstFrame)) {
  engine_ = acquireEngine(dataRoot);
  if (!engine_) return;
  RECT client{};
  GetClientRect(parent_, &client);
  controller_ = engine_->createView(
    (std::max)(1L, client.right), (std::max)(1L, client.bottom));
  if (!valid()) return;
  HWND view = viewWindow();
  SetParent(view, parent_);
  // Flutter creates its host offscreen; SetParent preserves that position.
  SetWindowPos(view, HWND_TOP, 0, 0, 0, 0, SWP_NOSIZE | SWP_NOACTIVATE);
  ShowWindow(view, SW_HIDE);
  SetWindowSubclass(view, ViewProc, 1, reinterpret_cast<DWORD_PTR>(this));
  channel_ = std::make_unique<flutter::MethodChannel<Value>>(
    engine_->messenger(), "ecjtu/browser_chrome/" +
        std::to_string(FlutterDesktopViewControllerGetViewId(controller_)),
    &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this, action = std::move(action), height = std::move(height)](
    const flutter::MethodCall<Value>& call, std::unique_ptr<flutter::MethodResult<Value>> result) {
    if (!alive_->load()) {
      result->Error("window_closed");
      return;
    }
    if (call.method_name() == "ready") {
      ready_ = true;
      auto state = snapshot();
      updatePresentation(state);
      updateRegion();
      result->Success(Value(state));
    } else if (call.method_name() == "firstFrame") {
      if (!firstFramePresented_) postAfterFrame(kFirstChromeFrame);
      result->Success();
    } else if (call.method_name() == "action") {
      auto map = std::get_if<Map>(call.arguments());
      if (map) action(*map);
      result->Success();
    } else if (call.method_name() == "focusAddress") {
      const auto view = viewWindow();
      if (view && !firstFramePresented_) addressFocusPending_ = true;
      else if (view && IsWindowVisible(view) &&
          GetForegroundWindow() == GetAncestor(parent_, GA_ROOT)) {
        SetFocus(view);
      }
      result->Success();
    } else if (call.method_name() == "height") {
      const auto* value = std::get_if<double>(call.arguments());
      if (value && std::isfinite(*value) && *value >= 80 && *value < 300) {
        height_ = *value;
        height(*value);
        layout(height_);
      }
      result->Success();
    } else if (call.method_name() == "popupBackdrop") {
      const auto* bounds = std::get_if<Map>(call.arguments());
      backdropBounds_.reset();
      if (bounds) {
        const double scale = GetDpiForWindow(parent_) / 96.0;
        const auto rect = popupBounds(*bounds, scale);
        auto image = capturePopupBackdrop(parent_, rect, static_cast<int>(std::ceil(height_ * scale)));
        if (!image.IsNull()) backdropBounds_ = rect;
        result->Success(image);
      } else result->Success();
    } else if (call.method_name() == "popup") {
      if (auto map = std::get_if<Map>(call.arguments())) {
        const bool opening = !popup_;
        const auto capture = map->find(Value("capture"));
        const auto* flag = capture == map->end() ? nullptr : std::get_if<bool>(&capture->second);
        popupCapturesInput_ = !flag || *flag;
        const double scale = GetDpiForWindow(parent_) / 96.0;
        popup_ = popupBounds(*map, scale);
        if (opening && !wholeFrame_) {
          popupFramePending_ = true;
          popupReady_ = std::move(result);
          updateRegion();
          waitForFrame();
          return;
        } else if (!popupFramePending_) {
          updateRegion();
        }
      } else {
        popup_.reset();
        backdropBounds_.reset();
        popupFramePending_ = false;
        if (auto pending = std::move(popupReady_)) pending->Success();
        const HWND view = viewWindow();
        if (GetCapture() == view) ReleaseCapture();
        updateRegion();
      }
      result->Success();
    } else if (service_) {
      service_(viewWindow(), call, std::move(result));
    } else {
      result->NotImplemented();
    }
  });
  layout(height_);

}
BrowserChromeHost::~BrowserChromeHost() {
  *alive_ = false;
  if (channel_) channel_->SetMethodCallHandler(nullptr);
  channel_.reset();
  if (valid()) {
    RemoveWindowSubclass(viewWindow(), ViewProc, 1);
    FlutterDesktopViewControllerDestroy(controller_);
  }
}
HWND BrowserChromeHost::viewWindow() const {
  return FlutterDesktopViewGetHWND(FlutterDesktopViewControllerGetView(controller_));
}
flutter::TextureRegistrar* BrowserChromeHost::textureRegistrar() const {
  return engine_ ? engine_->textureRegistrar() : nullptr;
}

bool BrowserChromeHost::graphicsAdapter(IDXGIAdapter** adapter) const {
  return engine_ && engine_->graphicsAdapter(adapter);
}
void BrowserChromeHost::postAfterFrame(UINT message) {
  const HWND view = viewWindow();
  engine_->afterFrame([view, alive = alive_, message]() {
    if (alive->load()) PostMessageW(view, message, 0, 0);
  });
  FlutterDesktopViewControllerForceRedraw(controller_);
}
void BrowserChromeHost::beginClose() {
  *alive_ = false;
  if (valid()) {
    const HWND view = viewWindow();
    if (GetCapture() == view) ReleaseCapture();
    ShowWindow(view, SW_HIDE);
  }
}
void BrowserChromeHost::layout(double height) {
  if (!valid()) return;
  height_ = height;
  if (!layoutPending_) {
    layoutPending_ = PostMessage(viewWindow(),
      kLayoutChrome, 0, 0) != FALSE;
  }
}
void BrowserChromeHost::syncWindowLayout() {
  if (!visible_) return;
  if (retainBackingWidth_) layout(height_);
  else updateRegion();
}
void BrowserChromeHost::setVisible(bool visible) {
  if (visible_ == visible) return;
  visible_ = visible;
  if (valid() && firstFramePresented_) {
    if (visible) syncWindowLayout();
    ShowWindow(viewWindow(), visible ? SW_SHOWNA : SW_HIDE);
  }
}
void BrowserChromeHost::resizeBackingView(int contentBottom) {
  if (!valid() || IsIconic(parent_)) return;
  RECT client{}, previous{};
  GetClientRect(parent_, &client);
  const HWND view = viewWindow();
  GetClientRect(view, &previous);
  int width = client.right;
  int height = client.bottom;
  if (wholeFrame_) {
    // Leave enough room for several live-resize updates before reallocating the swap chain.
    constexpr int granularity = 128;
    const auto reserve = [granularity](int size, int previous) {
      const int rounded = (size + granularity - 1) / granularity * granularity;
      return previous < size || previous - size > granularity * 4
          ? rounded : previous;
    };
    width = reserve(width, previous.right);
    height = reserve(height, previous.bottom);
  } else if (retainBackingWidth_) {
    height = popup_ ? (std::max)(contentBottom, static_cast<int>(popup_->bottom))
                    : contentBottom;
    const HWND root = GetAncestor(parent_, GA_ROOT);
    MONITORINFO monitor{sizeof(monitor)};
    if (GetMonitorInfoW(MonitorFromWindow(root, MONITOR_DEFAULTTONEAREST), &monitor)) {
      width = (std::max)(width, static_cast<int>(monitor.rcWork.right - monitor.rcWork.left));
    }
    width = (std::max)(width, static_cast<int>(previous.right));
  }
  if (width > 0 && height > 0 &&
      (previous.right != width || previous.bottom != height)) {
    SetWindowPos(view, nullptr, 0, 0, width, height,
      SWP_NOZORDER | SWP_NOACTIVATE);
  }
}
void BrowserChromeHost::updateRegion() {
  if (!valid() || IsIconic(parent_)) return;
  RECT client{};
  GetClientRect(parent_, &client);
  const UINT dpi = GetDpiForWindow(parent_);
  const int bottom = showError_ || !contentReady_ || (paintsPage_ && !texturePageSize_) ? client.bottom
      : static_cast<int>(std::ceil(height_ * dpi / 96.0));
  const HWND view = viewWindow();
  if (wholeFrame_) {
    resizeBackingView(client.bottom);
    if (windowRegionApplied_ && SetWindowRgn(view, nullptr, FALSE)) windowRegionApplied_ = false;
    return;
  }
  const auto popup = popupFramePending_ ? std::optional<RECT>{} : popup_;
  resizeBackingView(bottom + (paintsPage_ && !showError_ && texturePageSize_
      ? texturePageSize_->cy : 0));
  const int regionWidth = (std::max)(static_cast<int>(client.right),
    GetSystemMetrics(SM_CXVIRTUALSCREEN));
  HRGN region = CreateRectRgn(0, 0, regionWidth, bottom);
  if (texturePageSize_ && paintsPage_ && !showError_) {
    const HRGN page = CreateRectRgn(0, bottom, texturePageSize_->cx,
                                    bottom + texturePageSize_->cy);
    if (page) {
      CombineRgn(region, region, page, RGN_OR);
      DeleteObject(page);
    }
  }
  if (popup) {
    const int diameter = MulDiv(20, dpi, 96);
    const bool captured = backdropBounds_ && EqualRect(&*backdropBounds_, &*popup);
    HRGN menu = captured
      ? CreateRectRgn(popup->left, popup->top, popup->right, popup->bottom)
      : CreateRoundRectRgn(popup->left, popup->top,
        popup->right, popup->bottom, diameter, diameter);
    CombineRgn(region, region, menu, RGN_OR);
    DeleteObject(menu);
  }
  HRGN previousRegion = CreateRectRgn(0, 0, 0, 0);
  const bool unchanged = GetWindowRgn(view, previousRegion) != ERROR && EqualRgn(previousRegion, region);
  DeleteObject(previousRegion);
  if (unchanged) DeleteObject(region);
  else {
    // The Flutter viewport update paints the new title contents. Forcing a
    // second whole-child redraw here on every width change flashes the chrome.
    if (!SetWindowRgn(view, region, FALSE)) DeleteObject(region);
    else windowRegionApplied_ = true;
  }
  if (GetWindow(view, GW_HWNDPREV))
    SetWindowPos(view, HWND_TOP, 0, 0, 0, 0,
      SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
}
BrowserChromeHost::Map BrowserChromeHost::snapshot() {
  auto state = state_();
  RECT client{};
  GetClientRect(parent_, &client);
  const double scale = GetDpiForWindow(parent_) / 96.0;
  state[Value("viewportWidth")] = Value(client.right / scale);
  state[Value("viewportHeight")] = Value(client.bottom / scale);
  return state;
}
void BrowserChromeHost::publish(std::function<void()> presented) {
  if (presented) {
    ++presentationRevision_;
    presented_ = std::move(presented);
  }
  if (!valid() || publishPending_) return;
  publishPending_ = PostMessageW(viewWindow(),
    kPublishChrome, 0, 0) != FALSE;
}
void BrowserChromeHost::publishPageFrame(int64_t id, SIZE pixels, int tab) {
  if (publishPending_) return;
  if (!wholeFrame_ || !ready_ || !channel_) {
    publish();
    return;
  }
  channel_->InvokeMethod("pageFrame", std::make_unique<Value>(flutter::EncodableList{
      Value(id), Value(flutter::EncodableList{
        Value(static_cast<int32_t>(pixels.cx)), Value(static_cast<int32_t>(pixels.cy))}),
      Value(tab)}));
}

void BrowserChromeHost::publishNow() {
  publishPending_ = false;
  if (!alive_->load() || IsIconic(parent_)) return;
  auto state = snapshot();
  updatePresentation(state);
  if (!ready_ || !channel_) return;
  if (!presented_) {
    channel_->InvokeMethod("state", std::make_unique<Value>(std::move(state)));
    return;
  }
  auto acknowledge = [this, alive = alive_, revision = presentationRevision_]() {
    if (!alive->load() || revision != presentationRevision_ || !presented_) return;
    auto presented = std::move(presented_);
    presented();
  };
  state[Value("presentWithChrome")] = Value(true);
  channel_->InvokeMethod("state", std::make_unique<Value>(std::move(state)),
    std::make_unique<flutter::MethodResultFunctions<Value>>(
      [acknowledge](const Value*) { acknowledge(); },
      [acknowledge](const std::string&, const std::string&, const Value*) { acknowledge(); },
      acknowledge));
}
void BrowserChromeHost::waitForFrame() {
  if (!valid() || !firstFramePresented_ || frameCallbackPending_) return;
  frameCallbackPending_ = true;
  postAfterFrame(kChromeFrame);
}

void BrowserChromeHost::afterNextFrame(std::function<void()> callback) {
  frameCallback_ = std::move(callback);
  waitForFrame();
}
void BrowserChromeHost::updatePresentation(const Map& state) {
  const auto found = state.find(Value("contentReady"));
  const auto* available = found == state.end() ? nullptr : std::get_if<bool>(&found->second);
  const auto engine = state.find(Value("cefBrowser"));
  const auto* cef = engine == state.end() ? nullptr : std::get_if<bool>(&engine->second);
  const auto error = state.find(Value("error"));
  const auto* errorText = error == state.end() ? nullptr : std::get_if<std::string>(&error->second);
  // CEF owns the page surface even while its first document is loading.
  const bool contentReady = (cef && *cef) || (available && *available);
  const bool showError = errorText && !errorText->empty();
  const bool paintsPage = state.find(Value("pageTexture")) != state.end();
  const auto fullscreen = state.find(Value("textureFullscreen"));
  const auto* isFullscreen = fullscreen == state.end() ? nullptr : std::get_if<bool>(&fullscreen->second);
  const bool textureFullscreen = isFullscreen && *isFullscreen;
  const auto whole = state.find(Value("wholeFrame"));
  const auto* wholeFrame = whole == state.end() ? nullptr : std::get_if<bool>(&whole->second);
  const bool paintsWholeFrame = wholeFrame && *wholeFrame;
  const auto size = state.find(Value("pageTextureSize"));
  const auto* logicalSize = size == state.end() ? nullptr : std::get_if<flutter::EncodableList>(&size->second);
  std::optional<SIZE> pageSize;
  if (logicalSize && logicalSize->size() == 2) {
    const auto* width = std::get_if<double>(&logicalSize->at(0));
    const auto* height = std::get_if<double>(&logicalSize->at(1));
    const double scale = GetDpiForWindow(parent_) / 96.0;
    if (width && height) pageSize = SIZE{std::lround(*width * scale), std::lround(*height * scale)};
  }
  const bool samePageSize = !pageSize && !texturePageSize_ ||
      pageSize && texturePageSize_ &&
          pageSize->cx == texturePageSize_->cx && pageSize->cy == texturePageSize_->cy;
  if (contentReady_ == contentReady && showError_ == showError &&
      paintsPage_ == paintsPage && textureFullscreen_ == textureFullscreen &&
      wholeFrame_ == paintsWholeFrame && samePageSize) return;
  contentReady_ = contentReady;
  showError_ = showError;
  paintsPage_ = paintsPage;
  textureFullscreen_ = textureFullscreen;
  wholeFrame_ = paintsWholeFrame;
  texturePageSize_ = pageSize;
  layout(height_);
}
BrowserChromeHost::Value BrowserChromeHost::captureBackdrop(HWND window, const Map& bounds) {
  return capturePopupBackdrop(window, popupBounds(bounds, GetDpiForWindow(window) / 96.0), 0);
}
void BrowserChromeHost::dismissMenu() {
  if (dismissNativeMenu_) dismissNativeMenu_(parent_);
  if (ready_ && channel_ && alive_->load()) {
    channel_->InvokeMethod("dismissMenu", nullptr);
    return;
  }
  popup_.reset();
  updateRegion();
}
void BrowserChromeHost::handleTopLevel(HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam) {
  LRESULT result{};
  if (controller_) FlutterDesktopViewControllerHandleTopLevelWindowProc(
    controller_, hwnd, message, wparam, lparam, &result);
}
LRESULT CALLBACK BrowserChromeHost::ViewProc(HWND hwnd, UINT message, WPARAM wparam,
  LPARAM lparam, UINT_PTR, DWORD_PTR data) {
  auto* self = reinterpret_cast<BrowserChromeHost*>(data);
  if (message == kFirstChromeFrame) {
    if (self->alive_->load() && !self->firstFramePresented_) {
      self->firstFramePresented_ = true;
      if (self->visible_) ShowWindow(hwnd, SW_SHOWNA);
      if (self->firstFrame_) self->firstFrame_();
      if (std::exchange(self->addressFocusPending_, false) &&
          GetForegroundWindow() == GetAncestor(hwnd, GA_ROOT)) {
        SetFocus(hwnd);
      }
      if (self->popupFramePending_) self->waitForFrame();
    }
    return 0;
  }
  if (message == kChromeFrame) {
    self->frameCallbackPending_ = false;
    if (!self->alive_->load()) return 0;
    if (self->popupFramePending_) {
      self->popupFramePending_ = false;
      self->updateRegion();
      if (self->popup_ && self->popupCapturesInput_ &&
          GetForegroundWindow() == GetAncestor(hwnd, GA_ROOT)) {
        SetFocus(hwnd);
        SetCapture(hwnd);
      }
      FlutterDesktopViewControllerForceRedraw(self->controller_);
      if (auto pending = std::move(self->popupReady_)) pending->Success();
    }
    if (auto callback = std::exchange(self->frameCallback_, {})) callback();
    return 0;
  }
  if (message == kPublishChrome) {
    self->publishNow();
    return 0;
  }
  if (message == kLayoutChrome) {
    self->layoutPending_ = false;
    if (!self->alive_->load() || !self->visible_ || IsIconic(self->parent_)) return 0;
    self->updateRegion();
    if (self->ready_ && self->channel_) {
      RECT client{};
      GetClientRect(self->parent_, &client);
      const double scale = GetDpiForWindow(self->parent_) / 96.0;
      self->channel_->InvokeMethod("viewport", std::make_unique<Value>(Map{
        {Value("viewportWidth"), Value(client.right / scale)},
        {Value("viewportHeight"), Value(client.bottom / scale)}}));
    }
    return 0;
  }
  if (self->popup_ &&
      (message == WM_LBUTTONDOWN || message == WM_RBUTTONDOWN || message == WM_MBUTTONDOWN)) {
    POINT point{static_cast<short>(LOWORD(lparam)), static_cast<short>(HIWORD(lparam))};
    if (!PtInRect(&*self->popup_, point)) self->dismissMenu();
  }
  if (message == WM_NCHITTEST) {
    const LRESULT edge = ecjtu::ResizeHitTest(
        GetAncestor(self->parent_, GA_ROOT), lparam);
    if (edge != HTCLIENT) return HTTRANSPARENT;
    if (self->paintsPage_ && !self->showError_) {
      POINT point{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
      ScreenToClient(hwnd, &point);
      const int top = self->textureFullscreen_ ? 0
          : static_cast<int>(std::ceil(self->height_ * GetDpiForWindow(hwnd) / 96.0));
      const bool menu_takes_input =
          self->wholeFrame_ && self->popup_ && self->popupCapturesInput_;
      if (point.y >= top && !menu_takes_input &&
          (!self->popup_ || !PtInRect(&*self->popup_, point))) {
        return HTTRANSPARENT;
      }
    }
  }
  return DefSubclassProc(hwnd, message, wparam, lparam);
}
}
