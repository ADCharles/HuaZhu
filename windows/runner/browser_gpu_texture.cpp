#include "browser_gpu_texture.h"
#include "browser_graphics_device.h"

#include <algorithm>
#include <cstdlib>
#include <mutex>
#include <utility>

// Adapted from hlwhl/webview_cef at 64e5f8ac3e0ca823013248fc4a1dbfaa8abbc2f4.
// See ../browser_runtime/LICENSE.webview_cef. The descriptor retains an
// imported resource until Flutter is finished with it.
namespace ecjtu::browser {

using Microsoft::WRL::ComPtr;

namespace {
struct Frame {
  ComPtr<ID3D11Texture2D> resource;
  FlutterDesktopGpuSurfaceDescriptor descriptor{};
};
}  // namespace

struct BrowserGpuTexture::Source {
  const FlutterDesktopGpuSurfaceDescriptor* ObtainDescriptor() {
    const std::lock_guard guard(lock);
    if (!frame.resource) return nullptr;
    auto* retained = new Frame(frame);
    retained->descriptor.release_context = retained;
    retained->descriptor.release_callback = [](void* context) {
      delete static_cast<Frame*>(context);
    };
    return &retained->descriptor;
  }

  std::mutex lock;
  Frame frame;
};

BrowserGpuTexture::BrowserGpuTexture(flutter::TextureRegistrar* registrar,
                                     IDXGIAdapter* adapter, bool keep_frame_size)
    : registrar_(registrar), device_(BrowserGraphicsDevice(adapter)),
      keep_frame_size_(keep_frame_size) {
  if (!registrar_ || !device_) return;
  current_ = Register();
}

BrowserGpuTexture::Registration BrowserGpuTexture::Register() {
  auto source = std::make_shared<Source>();
  auto texture = std::make_shared<flutter::TextureVariant>(flutter::GpuSurfaceTexture(
      kFlutterDesktopGpuSurfaceTypeDxgiSharedHandle,
      [source](size_t, size_t) { return source->ObtainDescriptor(); }));
  const auto id = registrar_->RegisterTexture(texture.get());
  return {id, std::move(source), std::move(texture)};
}

BrowserGpuTexture::~BrowserGpuTexture() {
  for (auto& registration : retired_) Retire(std::move(registration));
  Retire(std::move(current_));
}

void BrowserGpuTexture::Retire(Registration registration) {
  if (registration.id >= 0) {
    registrar_->UnregisterTexture(registration.id,
        [texture = std::move(registration.texture)] {});
  }
}

SIZE BrowserGpuTexture::size() const {
  if (!current_.source) return {};
  const auto& frame = current_.source->frame.descriptor;
  return {static_cast<LONG>(frame.visible_width), static_cast<LONG>(frame.visible_height)};
}

void BrowserGpuTexture::ConfirmPresented(int64_t id) {
  const auto found = std::find_if(retired_.begin(), retired_.end(),
      [id](const auto& registration) { return registration.id == id; });
  if (found == retired_.end() && id != current_.id) return;
  presented_id_ = id;
  while (!retired_.empty() && retired_.front().id != id) {
    Retire(std::move(retired_.front()));
    retired_.pop_front();
  }
}

bool BrowserGpuTexture::Present(HANDLE handle, int expected_width, bool replace_source) {
  if (current_.id < 0 || !handle) return false;
  const auto matches_width = [expected_width](size_t width) {
    return expected_width <= 0 || std::abs(static_cast<int>(width) - expected_width) <= 1;
  };
  const auto& previous = current_.source->frame.descriptor;
  if (replace_source || previous.handle != handle) {
    Frame next;
    if (FAILED(device_->OpenSharedResource(handle, IID_PPV_ARGS(&next.resource)))) {
      return false;
    }
    D3D11_TEXTURE2D_DESC info{};
    next.resource->GetDesc(&info);
    if (!matches_width(info.Width)) return false;
    next.descriptor.struct_size = sizeof(FlutterDesktopGpuSurfaceDescriptor);
    next.descriptor.handle = handle;
    next.descriptor.width = next.descriptor.visible_width = info.Width;
    next.descriptor.height = next.descriptor.visible_height = info.Height;
    next.descriptor.format = info.Format == DXGI_FORMAT_R8G8B8A8_UNORM ||
            info.Format == DXGI_FORMAT_R8G8B8A8_UNORM_SRGB
        ? kFlutterDesktopPixelFormatRGBA8888 : kFlutterDesktopPixelFormatBGRA8888;
    if (previous.handle && (replace_source || (keep_frame_size_ &&
        (previous.visible_width != info.Width || previous.visible_height != info.Height)))) {
      auto registration = Register();
      if (registration.id < 0) return false;
      retired_.push_back(std::exchange(current_, std::move(registration)));
      // Keep the displayed frame while Flutter picks up the replacement.
      if (retired_.size() > 8) {
        auto unused = retired_.begin();
        if (unused->id == presented_id_) ++unused;
        Retire(std::move(*unused));
        retired_.erase(unused);
      }
    }
    const std::lock_guard guard(current_.source->lock);
    current_.source->frame = std::move(next);
  } else if (!matches_width(previous.visible_width)) {
    return false;
  }
  return registrar_->MarkTextureFrameAvailable(current_.id);
}

}  // namespace ecjtu::browser
