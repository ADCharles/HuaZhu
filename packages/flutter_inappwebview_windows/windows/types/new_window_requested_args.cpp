#include "new_window_requested_args.h"

namespace flutter_inappwebview_plugin
{
  NewWindowRequestedArgs::NewWindowRequestedArgs(wil::com_ptr<ICoreWebView2NewWindowRequestedEventArgs> args,
    wil::com_ptr<ICoreWebView2Deferral> deferral,
    wil::com_ptr<ICoreWebView2Environment> environment)
    : args(std::move(args)), deferral(std::move(deferral)), environment(std::move(environment))
  {}

  NewWindowRequestedArgs::~NewWindowRequestedArgs()
  {
    complete();
  }

  HRESULT NewWindowRequestedArgs::complete(ICoreWebView2* target)
  {
    if (!deferral) return S_FALSE;
    auto pending = std::move(deferral);
    const HRESULT attached = target ? args->put_NewWindow(target) : S_OK;
    args->put_Handled(TRUE);
    const HRESULT completed = pending->Complete();
    return FAILED(attached) ? attached : completed;
  }
}
