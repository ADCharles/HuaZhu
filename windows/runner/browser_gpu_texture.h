#pragma once

#include <d3d11.h>
#include <deque>
#include <flutter/texture_registrar.h>
#include <wrl/client.h>

namespace ecjtu::browser {

class BrowserGpuTexture {
 public:
  BrowserGpuTexture(flutter::TextureRegistrar* registrar, IDXGIAdapter* adapter,
                    bool keep_frame_size = false);
  ~BrowserGpuTexture();
  BrowserGpuTexture(const BrowserGpuTexture&) = delete;
  BrowserGpuTexture& operator=(const BrowserGpuTexture&) = delete;

  int64_t id() const { return current_.id; }
  SIZE size() const;
  bool Present(HANDLE handle, int expected_width = 0, bool replace_source = false);
  void ConfirmPresented(int64_t id);

 private:
  struct Source;
  struct Registration {
    int64_t id = -1;
    std::shared_ptr<Source> source;
    std::shared_ptr<flutter::TextureVariant> texture;
  };
  Registration Register();
  void Retire(Registration registration);

  flutter::TextureRegistrar* registrar_;
  Microsoft::WRL::ComPtr<ID3D11Device> device_;
  Registration current_;
  std::deque<Registration> retired_;
  int64_t presented_id_ = -1;
  bool keep_frame_size_;
};

}  // namespace ecjtu::browser
