#ifndef ECJTU_BROWSER_CHROME_HOST_H_
#define ECJTU_BROWSER_CHROME_HOST_H_
#include <windows.h>
#include <commctrl.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/encodable_value.h>
#include <functional>
#include <filesystem>
#include <memory>
#include <atomic>

namespace flutter_inappwebview_plugin {
class BrowserChromeEngine;
class BrowserChromeHost {
 public:
  using Value = flutter::EncodableValue;
  using Map = flutter::EncodableMap;
  using Service = std::function<void(HWND, const flutter::MethodCall<Value>&,
      std::unique_ptr<flutter::MethodResult<Value>>)>;
  static std::shared_ptr<BrowserChromeEngine> acquireEngine(
      const std::filesystem::path& dataRoot);
  BrowserChromeHost(HWND parent, std::function<Map()> state,
    std::function<void(const Map&)> action, std::function<void(double)> height,
    std::function<void()> firstFrame = {}, Service service = {},
    std::function<void(HWND)> dismissNativeMenu = {},
    const std::filesystem::path& dataRoot = {}, bool retainBackingWidth = false);
  ~BrowserChromeHost();
  void layout(double height);
  void syncWindowLayout();
  void setVisible(bool visible);
  void publish(std::function<void()> presented = {});
  void afterNextFrame(std::function<void()> callback);
  void publishPageFrame(int64_t id, SIZE pixels, int tab);
  void dismissMenu();
  static Value captureBackdrop(HWND window, const Map& bounds);
  void beginClose();
  void handleTopLevel(HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam);
  bool ready() const { return ready_; }
  bool firstFramePresented() const { return firstFramePresented_; }
  bool valid() const { return controller_ != nullptr; }
  HWND viewWindow() const;
  flutter::TextureRegistrar* textureRegistrar() const;
  bool graphicsAdapter(IDXGIAdapter** adapter) const;
 private:
  static LRESULT CALLBACK ViewProc(HWND, UINT, WPARAM, LPARAM, UINT_PTR, DWORD_PTR);
  void postAfterFrame(UINT message);
  void updateRegion();
  void resizeBackingView(int contentBottom);
  Map snapshot();
  void publishNow();
  void waitForFrame();
  void updatePresentation(const Map& state);
  std::shared_ptr<std::atomic_bool> alive_ = std::make_shared<std::atomic_bool>(true);
  HWND parent_;
  const bool retainBackingWidth_;
  std::shared_ptr<BrowserChromeEngine> engine_;
  FlutterDesktopViewControllerRef controller_ = nullptr;
  std::unique_ptr<flutter::MethodChannel<Value>> channel_;
  std::function<Map()> state_;
  Service service_;
  std::function<void(HWND)> dismissNativeMenu_;
  std::function<void()> firstFrame_;
  std::function<void()> presented_;
  std::function<void()> frameCallback_;
  unsigned presentationRevision_ = 0;
  bool ready_ = false;
  bool visible_ = true;
  bool firstFramePresented_ = false;
  bool addressFocusPending_ = false;
  bool contentReady_ = false;
  bool popupFramePending_ = false;
  bool popupCapturesInput_ = true;
  bool frameCallbackPending_ = false;
  bool layoutPending_ = false;
  bool publishPending_ = false;
  bool showError_ = false;
  bool paintsPage_ = false;
  bool textureFullscreen_ = false;
  bool wholeFrame_ = false;
  bool windowRegionApplied_ = false;
  std::optional<SIZE> texturePageSize_;
  double height_ = 89;
  std::optional<RECT> popup_;
  std::optional<RECT> backdropBounds_;
  std::unique_ptr<flutter::MethodResult<Value>> popupReady_;
};
}
#endif
