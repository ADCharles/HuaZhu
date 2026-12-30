#ifndef RUNNER_AI_CHAT_WINDOW_H_
#define RUNNER_AI_CHAT_WINDOW_H_

#include <windows.h>
#include <flutter/binary_messenger.h>
#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>

#include <atomic>
#include <memory>
#include <optional>
#include <string>
#include <vector>

class AiChatWindow {
 public:
  AiChatWindow(HWND parent, const flutter::DartProject& project,
               flutter::BinaryMessenger* messenger);
  ~AiChatWindow();
  AiChatWindow(const AiChatWindow&) = delete;
  AiChatWindow& operator=(const AiChatWindow&) = delete;

  bool HandleMessage(UINT message);

 private:
  using Value = flutter::EncodableValue;
  using Map = flutter::EncodableMap;
  using Result = flutter::MethodResult<Value>;
  struct View;

  static std::optional<LRESULT> WindowMessage(View* view, HWND window,
      UINT message, WPARAM wparam, LPARAM lparam);
  void ParentCall(const flutter::MethodCall<Value>& call,
                  std::unique_ptr<Result> result);
  bool Open(const Map& frame, const std::string& id);
  void Close(const std::shared_ptr<View>& view, bool notify);
  void Forward(const std::shared_ptr<View>& view,
               const flutter::MethodCall<Value>& call,
               std::unique_ptr<Result> result);
  static void Resize(const std::shared_ptr<View>& view);
  static void NotifyViewport(const std::shared_ptr<View>& view, bool force = false);
  static void UpdateFrame(const std::shared_ptr<View>& view, const Map& frame);
  static void Focus(const std::shared_ptr<View>& view);

  HWND parent_;
  flutter::DartProject project_;
  std::unique_ptr<flutter::MethodChannel<Value>> channel_;
  std::shared_ptr<View> view_;
  std::vector<std::shared_ptr<View>> retired_;
  UINT_PTR next_token_ = 0;
  std::shared_ptr<std::atomic_bool> alive_ = std::make_shared<std::atomic_bool>(true);
};

#endif  // RUNNER_AI_CHAT_WINDOW_H_
