#pragma once

#if defined(ECJTU_DEV_EDITION)
#define ECJTU_RUNNER_WINDOW_CLASS L"HUAZHU_COMMUNITY_DEV_RUNNER_WINDOW"
#elif defined(ECJTU_TEST_EDITION)
#define ECJTU_RUNNER_WINDOW_CLASS L"HUAZHU_COMMUNITY_TEST_RUNNER_WINDOW"
#else
#define ECJTU_RUNNER_WINDOW_CLASS L"HUAZHU_COMMUNITY_RUNNER_WINDOW"
#endif

inline constexpr wchar_t kPrimaryWindowProperty[] = L"HuazhuPrimaryWindow";
inline constexpr unsigned kRestoreInstance = WM_APP + 47;
