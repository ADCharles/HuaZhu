#pragma once

#include <d3d11.h>
#include <wrl/client.h>

namespace ecjtu::browser {

inline Microsoft::WRL::ComPtr<ID3D11Device> BrowserGraphicsDevice(IDXGIAdapter* adapter) {
  DXGI_ADAPTER_DESC description{};
  if (!adapter || FAILED(adapter->GetDesc(&description))) return nullptr;
  // All browser texture I/O runs on its owning UI thread.
  struct Cache {
    LUID adapter{};
    Microsoft::WRL::ComPtr<ID3D11Device> device;
  };
  static thread_local Cache cache;
  const auto luid = description.AdapterLuid;
  if (cache.device && cache.adapter.LowPart == luid.LowPart &&
      cache.adapter.HighPart == luid.HighPart &&
      SUCCEEDED(cache.device->GetDeviceRemovedReason())) return cache.device;
  Microsoft::WRL::ComPtr<ID3D11Device> device;
  if (FAILED(D3D11CreateDevice(adapter, D3D_DRIVER_TYPE_UNKNOWN, nullptr,
      D3D11_CREATE_DEVICE_BGRA_SUPPORT, nullptr, 0, D3D11_SDK_VERSION,
      &device, nullptr, nullptr))) return nullptr;
  cache = {luid, device};
  return device;
}

}  // namespace ecjtu::browser
