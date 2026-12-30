#include <windows.h>
#include <userenv.h>
#include <aclapi.h>
#include <sddl.h>
#include <objbase.h>
#include <wintrust.h>
#include <softpub.h>
#include <wincrypt.h>
#include <appmodel.h>
#include <filesystem>
#include <iostream>
#include <string>
#include <vector>
#include <memory>
#include <set>

namespace {
struct AclLock {
  HANDLE handle = CreateMutexW(nullptr, FALSE, L"Local\\DongCharles.Agent.AclChanges.v1");
  bool acquired = false;
  AclLock() {
    if (handle) {
      const auto result = WaitForSingleObject(handle, 30000);
      acquired = result == WAIT_OBJECT_0 || result == WAIT_ABANDONED;
    }
  }
  ~AclLock() {
    if (acquired) ReleaseMutex(handle);
    if (handle) CloseHandle(handle);
  }
};
struct Grant {
  std::wstring path;
  PSID sid;
  bool active = false;
  bool inherit = true;
  DWORD Change(ACCESS_MODE mode, DWORD rights) {
    // ACL replacement and inherited propagation must not overwrite another
    // command's still-active container grant during concurrent launches.
    AclLock lock;
    if (!lock.acquired) return ERROR_LOCK_FAILED;
    PACL old_acl = nullptr, next = nullptr;
    PSECURITY_DESCRIPTOR descriptor = nullptr;
    DWORD error = GetNamedSecurityInfoW(path.c_str(), SE_FILE_OBJECT,
        DACL_SECURITY_INFORMATION, nullptr, nullptr, &old_acl, nullptr, &descriptor);
    if (error != ERROR_SUCCESS) return error;
    EXPLICIT_ACCESSW access{};
    access.grfAccessPermissions = rights;
    access.grfAccessMode = mode;
    access.grfInheritance = inherit ? SUB_CONTAINERS_AND_OBJECTS_INHERIT : NO_INHERITANCE;
    access.Trustee.TrusteeForm = TRUSTEE_IS_SID;
    access.Trustee.TrusteeType = TRUSTEE_IS_UNKNOWN;
    access.Trustee.ptstrName = static_cast<LPWSTR>(sid);
    error = SetEntriesInAclW(1, &access, old_acl, &next);
    if (error == ERROR_SUCCESS) {
      if (inherit) {
        error = SetNamedSecurityInfoW(path.data(), SE_FILE_OBJECT,
            DACL_SECURITY_INFORMATION, nullptr, nullptr, next, nullptr);
      } else {
        SECURITY_DESCRIPTOR direct{};
        InitializeSecurityDescriptor(&direct, SECURITY_DESCRIPTOR_REVISION);
        SetSecurityDescriptorDacl(&direct, TRUE, next, FALSE);
        error = SetFileSecurityW(path.c_str(), DACL_SECURITY_INFORMATION, &direct)
            ? ERROR_SUCCESS : GetLastError();
      }
    }
    if (next) LocalFree(next);
    LocalFree(descriptor);
    return error;
  }
  bool Allow(DWORD rights) {
    const DWORD error = Change(GRANT_ACCESS, rights);
    active = error == ERROR_SUCCESS;
    if (!active) SetLastError(error);
    return active;
  }
  ~Grant() { if (active) Change(REVOKE_ACCESS, 0); }
};

bool ReparseAncestor(const std::filesystem::path& path) {
  for (auto part = path; !part.empty();) {
    const DWORD attr = GetFileAttributesW(part.c_str());
    if (attr == INVALID_FILE_ATTRIBUTES || (attr & FILE_ATTRIBUTE_REPARSE_POINT))
      return true;
    const auto parent = part.parent_path();
    if (parent == part) break;
    part = parent;
  }
  return false;
}

std::wstring Quote(const std::wstring& value) {
  std::wstring result = L"\"";
  size_t slashes = 0;
  for (const wchar_t c : value) {
    if (c == L'\\') { ++slashes; continue; }
    result.append(c == L'\"' ? slashes * 2 + 1 : slashes, L'\\');
    slashes = 0;
    result += c;
  }
  result.append(slashes * 2, L'\\');
  return result + L"\"";
}

struct Profile {
  std::wstring name;
  PSID sid = nullptr;
  ~Profile() {
    if (sid) { DeleteAppContainerProfile(name.c_str()); FreeSid(sid); }
  }
};

int Fail(const char* stage) {
  std::cerr << "sandbox_setup_failed: " << stage << " (" << GetLastError() << ")\n";
  return 125;
}

bool PackageReadable(const std::filesystem::path& folder) {
  PSID sid = nullptr;
  PACL acl = nullptr;
  PSECURITY_DESCRIPTOR descriptor = nullptr;
  if (!ConvertStringSidToSidW(L"S-1-15-2-1", &sid)) return false;
  DWORD rights = 0;
  TRUSTEE_W trustee{};
  trustee.TrusteeForm = TRUSTEE_IS_SID;
  trustee.ptstrName = static_cast<LPWSTR>(sid);
  const bool readable = GetNamedSecurityInfoW(folder.c_str(), SE_FILE_OBJECT,
      DACL_SECURITY_INFORMATION, nullptr, nullptr, &acl, nullptr, &descriptor) == ERROR_SUCCESS &&
      GetEffectiveRightsFromAclW(acl, &trustee, &rights) == ERROR_SUCCESS &&
      (rights & (FILE_GENERIC_READ | FILE_GENERIC_EXECUTE)) == (FILE_GENERIC_READ | FILE_GENERIC_EXECUTE);
  if (descriptor) LocalFree(descriptor);
  LocalFree(sid);
  return readable;
}

bool MicrosoftRuntime(const wchar_t* file) {
  WINTRUST_FILE_INFO info{};
  info.cbStruct = sizeof(info);
  info.pcwszFilePath = file;
  WINTRUST_DATA trust{};
  trust.cbStruct = sizeof(trust);
  trust.dwUIChoice = WTD_UI_NONE;
  trust.fdwRevocationChecks = WTD_REVOKE_NONE;
  trust.dwUnionChoice = WTD_CHOICE_FILE;
  trust.pFile = &info;
  trust.dwStateAction = WTD_STATEACTION_VERIFY;
  trust.dwProvFlags = WTD_CACHE_ONLY_URL_RETRIEVAL;
  GUID policy = WINTRUST_ACTION_GENERIC_VERIFY_V2;
  const LONG status = WinVerifyTrust(nullptr, &policy, &trust);
  bool publisher = false;
  if (status == ERROR_SUCCESS) {
    const auto* data = WTHelperProvDataFromStateData(trust.hWVTStateData);
    const auto* signer = data ? WTHelperGetProvSignerFromChain(const_cast<CRYPT_PROVIDER_DATA*>(data), 0, FALSE, 0) : nullptr;
    if (signer && signer->csCertChain > 0) {
      wchar_t name[256]{};
      CertGetNameStringW(signer->pasCertChain[0].pCert, CERT_NAME_SIMPLE_DISPLAY_TYPE,
          0, nullptr, name, 256);
      publisher = std::wstring(name) == L"Microsoft Corporation";
    }
  }
  trust.dwStateAction = WTD_STATEACTION_CLOSE;
  WinVerifyTrust(nullptr, &policy, &trust);
  if (status != ERROR_SUCCESS || !publisher) return false;
  DWORD ignored = 0;
  const DWORD size = GetFileVersionInfoSizeW(file, &ignored);
  if (!size) return false;
  std::vector<unsigned char> version(size);
  if (!GetFileVersionInfoW(file, 0, size, version.data())) return false;
  VS_FIXEDFILEINFO* fixed = nullptr;
  UINT length = 0;
  const bool version_ok = VerQueryValueW(version.data(), L"\\", reinterpret_cast<void**>(&fixed), &length) &&
      length >= sizeof(VS_FIXEDFILEINFO) && fixed->dwSignature == 0xFEEF04BD &&
      HIWORD(fixed->dwFileVersionMS) >= 7;
  if (!version_ok) return false;
  struct Language { WORD language; WORD codepage; };
  Language* languages = nullptr;
  UINT language_bytes = 0;
  if (!VerQueryValueW(version.data(), L"\\VarFileInfo\\Translation",
      reinterpret_cast<void**>(&languages), &language_bytes)) return false;
  for (UINT i = 0; i < language_bytes / sizeof(Language); ++i) {
    wchar_t query[80]{};
    swprintf_s(query, L"\\StringFileInfo\\%04x%04x\\ProductName", languages[i].language, languages[i].codepage);
    wchar_t* product = nullptr;
    UINT chars = 0;
    if (VerQueryValueW(version.data(), query, reinterpret_cast<void**>(&product), &chars) &&
        chars > 0 && std::wstring(product) == L"PowerShell") return true;
  }
  return false;
}

void JsonString(const std::wstring& value) {
  const int size = WideCharToMultiByte(CP_UTF8, 0, value.data(),
      static_cast<int>(value.size()), nullptr, 0, nullptr, nullptr);
  std::string utf8(size, '\0');
  WideCharToMultiByte(CP_UTF8, 0, value.data(), static_cast<int>(value.size()),
      utf8.data(), size, nullptr, nullptr);
  std::cout << '"';
  for (const unsigned char c : utf8) {
    if (c == '"' || c == '\\') std::cout << '\\';
    if (c < 0x20) {
      const char* digits = "0123456789abcdef";
      std::cout << "\\u00" << digits[c >> 4] << digits[c & 15];
    } else {
      std::cout << static_cast<char>(c);
    }
  }
  std::cout << '"';
}

void DiscoverRuntimes() {
  bool comma = false;
  std::set<std::wstring> seen;
  auto emit = [&](const std::wstring& folder, const std::wstring& package) {
    const auto exe = (std::filesystem::path(folder) / L"pwsh.exe").wstring();
    if (!seen.insert(exe).second || GetFileAttributesW(exe.c_str()) == INVALID_FILE_ATTRIBUTES) return;
    if (comma) std::cout << ',';
    comma = true;
    std::cout << "{\"path\":"; JsonString(exe);
    std::cout << ",\"package\":"; JsonString(package);
    std::cout << '}';
  };
  std::cout << '[';
  for (const auto hive : {HKEY_CURRENT_USER, HKEY_LOCAL_MACHINE}) {
    for (const DWORD view : {KEY_WOW64_64KEY, KEY_WOW64_32KEY}) {
      HKEY versions = nullptr;
      if (RegOpenKeyExW(hive, L"SOFTWARE\\Microsoft\\PowerShellCore\\InstalledVersions",
          0, KEY_READ | view, &versions) != ERROR_SUCCESS) continue;
      for (DWORD index = 0;; ++index) {
        wchar_t name[256]{};
        DWORD count = 256;
        const LONG status = RegEnumKeyExW(versions, index, name, &count, nullptr, nullptr, nullptr, nullptr);
        if (status == ERROR_NO_MORE_ITEMS) break;
        if (status != ERROR_SUCCESS) continue;
        HKEY installed = nullptr;
        if (RegOpenKeyExW(versions, name, 0, KEY_READ, &installed) != ERROR_SUCCESS) continue;
        wchar_t folder[32768]{};
        DWORD bytes = sizeof(folder);
        if (RegGetValueW(installed, nullptr, L"InstallLocation", RRF_RT_REG_SZ,
            nullptr, folder, &bytes) == ERROR_SUCCESS) emit(folder, L"");
        RegCloseKey(installed);
      }
      RegCloseKey(versions);
    }
  }
  for (const auto family : {L"Microsoft.PowerShell_8wekyb3d8bbwe", L"Microsoft.PowerShellPreview_8wekyb3d8bbwe"}) {
    UINT32 count = 0, chars = 0;
    if (GetPackagesByPackageFamily(family, &count, nullptr, &chars, nullptr) != ERROR_INSUFFICIENT_BUFFER ||
        !count || count > 64 || chars > 65536) continue;
    std::vector<PWSTR> names(count);
    std::vector<wchar_t> buffer(chars);
    if (GetPackagesByPackageFamily(family, &count, names.data(), &chars, buffer.data()) != ERROR_SUCCESS) continue;
    for (UINT32 i = 0; i < count; ++i) {
      UINT32 length = 0;
      if (GetPackagePathByFullName(names[i], &length, nullptr) != ERROR_INSUFFICIENT_BUFFER || length > 32768) continue;
      std::vector<wchar_t> folder(length);
      if (GetPackagePathByFullName(names[i], &length, folder.data()) == ERROR_SUCCESS) emit(folder.data(), names[i]);
    }
  }
  std::cout << "]\n";
}
}

int wmain(int argc, wchar_t** argv) {
  // A separate process owns the profile and ACL grants for exactly one launch.
  // Child processes inherit the launch container and the job lifetime.
  if (argc == 2 && std::wstring(argv[1]) == L"--discover-runtimes") {
    DiscoverRuntimes();
    return 0;
  }
  if (argc == 3 && std::wstring(argv[1]) == L"--verify-runtime")
    return std::filesystem::path(argv[2]).filename() == L"pwsh.exe" && MicrosoftRuntime(argv[2]) ? 0 : 125;
  if (argc == 3 && std::wstring(argv[1]) == L"--can-grant-runtime") {
    const auto folder = std::filesystem::path(argv[2]).parent_path();
    if (PackageReadable(folder)) return 0;
    HANDLE handle = CreateFileW(folder.c_str(), WRITE_DAC, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
        nullptr, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, nullptr);
    if (handle == INVALID_HANDLE_VALUE) return 1;
    CloseHandle(handle);
    return 0;
  }
  if (argc < 5 || argc > 53) return Fail("arguments");
  bool global = false;
  std::vector<std::filesystem::path> programs;
  std::vector<std::filesystem::path> resources;
  for (int i = 5; i < argc; ++i) {
    const std::wstring arg(argv[i]);
    if (arg == L"--global") { global = true; continue; }
    if (arg.rfind(L"--read-resource=", 0) == 0) {
      const auto path = std::filesystem::path(arg.substr(16));
      if (!path.is_absolute() || ReparseAncestor(path) || path == path.root_path())
        return Fail("read_resource");
      const auto folder = std::filesystem::is_directory(path) ? path : path.parent_path();
      if (folder == folder.root_path() || !std::filesystem::exists(path))
        return Fail("read_resource");
      resources.push_back(folder);
      continue;
    }
    if (arg.rfind(L"--read-runtime=", 0) != 0) return Fail("arguments");
    const auto file = std::filesystem::path(arg.substr(15));
    if (!file.is_absolute() || file.extension() != L".exe" ||
        !std::filesystem::is_regular_file(file) || ReparseAncestor(file) ||
        file.parent_path() == file.root_path()) return Fail("read_runtime");
    programs.push_back(file);
  }
  const std::filesystem::path workspace = std::filesystem::absolute(argv[1]).lexically_normal();
  const std::filesystem::path executable = std::filesystem::absolute(argv[2]).lexically_normal();
  const std::filesystem::path cwd = std::filesystem::absolute(argv[3]).lexically_normal();
  if (ReparseAncestor(workspace) || ReparseAncestor(executable.parent_path()) ||
      ReparseAncestor(cwd) || executable.filename() != L"pwsh.exe")
    return Fail("paths");
  if (!MicrosoftRuntime(executable.c_str())) return Fail("runtime_signature");
  const auto relative = cwd.lexically_relative(workspace);
  if (relative.empty() || *relative.begin() == L"..") return Fail("workspace");
  wchar_t image[MAX_PATH]{};
  if (!GetModuleFileNameW(nullptr, image, MAX_PATH)) return Fail("image");
  const auto install = std::filesystem::path(image).parent_path();
  const auto install_relative = install.lexically_relative(workspace);
  const auto runtime_relative = executable.parent_path().lexically_relative(workspace);
  if ((!install_relative.empty() && *install_relative.begin() != L"..") ||
      (!runtime_relative.empty() && *runtime_relative.begin() != L".."))
    return Fail("protected_runtime");
  GUID id{};
  if (FAILED(CoCreateGuid(&id))) return Fail("identity");
  wchar_t guid[40]{};
  StringFromGUID2(id, guid, 40);
  Profile profile;
  profile.name = L"DongCharles.Agent." + std::wstring(guid + 1, 36);
  if (!global && FAILED(CreateAppContainerProfile(profile.name.c_str(), L"Assistant command",
      L"Assistant command", nullptr, 0, &profile.sid))) return Fail("profile");
  Grant runtime{executable.parent_path().wstring(), profile.sid};
  Grant files{workspace.wstring(), profile.sid};
  if (!global && (!runtime.Allow(FILE_GENERIC_READ | FILE_GENERIC_EXECUTE) ||
      !files.Allow(FILE_GENERIC_READ | FILE_GENERIC_WRITE | FILE_GENERIC_EXECUTE | DELETE)))
    return Fail("filesystem");
  std::vector<std::unique_ptr<Grant>> read_roots;
  if (!global) {
    std::set<std::wstring> seen;
    for (const auto& program : programs) {
      const auto root = program.parent_path();
      if (PackageReadable(root)) continue;
      if (root == executable.parent_path() || !seen.insert(root.wstring()).second) continue;
      const auto relative_root = root.lexically_relative(workspace);
      if (!relative_root.empty() && *relative_root.begin() != L"..") continue;
      auto grant = std::make_unique<Grant>(Grant{root.wstring(), profile.sid});
      if (!grant->Allow(FILE_GENERIC_READ | FILE_GENERIC_EXECUTE))
        return Fail("read_runtime_access");
      read_roots.push_back(std::move(grant));
    }
    for (const auto& root : resources) {
      const auto relative_root = root.lexically_relative(workspace);
      if ((!relative_root.empty() && *relative_root.begin() != L"..") ||
          !seen.insert(root.wstring()).second || PackageReadable(root)) continue;
      auto grant = std::make_unique<Grant>(Grant{root.wstring(), profile.sid});
      if (!grant->Allow(FILE_GENERIC_READ | FILE_GENERIC_EXECUTE)) return Fail("read_resource_access");
      read_roots.push_back(std::move(grant));
    }
  }
  PSID network_sid = nullptr;
  if (!global && !ConvertStringSidToSidW(L"S-1-15-3-1", &network_sid)) return Fail("network");
  SID_AND_ATTRIBUTES network{network_sid, SE_GROUP_ENABLED};
  SECURITY_CAPABILITIES capabilities{profile.sid, &network, 1, 0};
  SIZE_T attribute_bytes = 0;
  const DWORD attribute_count = global ? 1 : 2;
  InitializeProcThreadAttributeList(nullptr, attribute_count, 0, &attribute_bytes);
  std::vector<unsigned char> attributes(attribute_bytes);
  auto* list = reinterpret_cast<LPPROC_THREAD_ATTRIBUTE_LIST>(attributes.data());
  if (!InitializeProcThreadAttributeList(list, attribute_count, 0, &attribute_bytes)) {
    if (network_sid) LocalFree(network_sid);
    return Fail("attributes");
  }
  HANDLE handles[]{GetStdHandle(STD_INPUT_HANDLE), GetStdHandle(STD_OUTPUT_HANDLE),
      GetStdHandle(STD_ERROR_HANDLE)};
  bool valid_handles = true;
  for (HANDLE handle : handles)
    valid_handles &= handle != nullptr && handle != INVALID_HANDLE_VALUE &&
        SetHandleInformation(handle, HANDLE_FLAG_INHERIT, HANDLE_FLAG_INHERIT) != 0;
  const bool ready = valid_handles &&
      (global || UpdateProcThreadAttribute(list, 0, PROC_THREAD_ATTRIBUTE_SECURITY_CAPABILITIES,
          &capabilities, sizeof(capabilities), nullptr, nullptr)) &&
      UpdateProcThreadAttribute(list, 0, PROC_THREAD_ATTRIBUTE_HANDLE_LIST,
          handles, sizeof(handles), nullptr, nullptr);
  if (!ready) {
    DeleteProcThreadAttributeList(list);
    if (network_sid) LocalFree(network_sid);
    return Fail("capabilities");
  }
  STARTUPINFOEXW startup{};
  startup.StartupInfo.cb = sizeof(startup);
  wchar_t desktop[] = L"winsta0\\default";
  startup.StartupInfo.lpDesktop = desktop;
  startup.StartupInfo.dwFlags = STARTF_USESTDHANDLES;
  startup.StartupInfo.hStdInput = handles[0];
  startup.StartupInfo.hStdOutput = handles[1];
  startup.StartupInfo.hStdError = handles[2];
  startup.lpAttributeList = list;
  const auto temp = workspace / (L".agent-temp-" + std::wstring(guid + 1, 36));
  if (!CreateDirectoryW(temp.c_str(), nullptr)) {
    DeleteProcThreadAttributeList(list);
    if (network_sid) LocalFree(network_sid);
    return Fail("temp");
  }
  SetEnvironmentVariableW(L"TEMP", temp.c_str());
  SetEnvironmentVariableW(L"TMP", temp.c_str());
  SetEnvironmentVariableW(L"DOTNET_CLI_HOME", temp.c_str());
  SetEnvironmentVariableW(L"POWERSHELL_TELEMETRY_OPTOUT", L"1");
  std::wstring command = Quote(executable.wstring()) + L" -NoLogo -NoProfile -OutputFormat Text -EncodedCommand " + Quote(argv[4]);
  HANDLE job = CreateJobObjectW(nullptr, nullptr);
  JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits{};
  limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE |
      JOB_OBJECT_LIMIT_ACTIVE_PROCESS;
  limits.BasicLimitInformation.ActiveProcessLimit = 64;
  PROCESS_INFORMATION child{};
  const DWORD flags = EXTENDED_STARTUPINFO_PRESENT | CREATE_NO_WINDOW | CREATE_SUSPENDED;
  bool launched = job && SetInformationJobObject(job, JobObjectExtendedLimitInformation,
      &limits, sizeof(limits)) && CreateProcessW(executable.c_str(), command.data(),
      nullptr, nullptr, TRUE, flags, nullptr, cwd.c_str(), &startup.StartupInfo, &child);
  DeleteProcThreadAttributeList(list);
  if (network_sid) LocalFree(network_sid);
  if (!launched || !AssignProcessToJobObject(job, child.hProcess)) {
    if (child.hProcess) { TerminateProcess(child.hProcess, 125); CloseHandle(child.hProcess); }
    if (child.hThread) CloseHandle(child.hThread);
    if (job) CloseHandle(job);
    RemoveDirectoryW(temp.c_str());
    return Fail("launch");
  }
  ResumeThread(child.hThread);
  CloseHandle(child.hThread);
  WaitForSingleObject(child.hProcess, INFINITE);
  DWORD code = 125;
  GetExitCodeProcess(child.hProcess, &code);
  CloseHandle(child.hProcess);
  CloseHandle(job);
  RemoveDirectoryW(temp.c_str());
  return static_cast<int>(code);
}
