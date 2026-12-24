#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <shobjidl.h>
#include <shlobj.h>
#include <shellapi.h>
#include <shlwapi.h>
#include <servprov.h>
#include <wrl/client.h>
#include <string>
#include <new>
#include "ShellArguments.h"
using Microsoft::WRL::ComPtr;

// Stable class IDs; the package manifest must use these exact values.
const CLSID CLSID_CreateLink = {0xb6e31a5e,0x4bdb,0x49cf,{0x9a,0x7c,0x40,0xa9,0x7f,0x50,0x76,0xa1}};
const CLSID CLSID_PasteLink = {0x68cd217f,0xc634,0x4f32,{0xb4,0xaa,0x9e,0x08,0x3b,0x6f,0xe7,0x12}};
static HMODULE g_module;
static long g_objects = 0;
static long g_locks = 0;

static HRESULT AppPath(std::wstring& result) {
    wchar_t path[32768];
    DWORD length = GetModuleFileNameW(g_module, path, ARRAYSIZE(path));
    if (!length || length >= ARRAYSIZE(path)) return HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER);
    result.assign(path, length);
    auto slash = result.find_last_of(L"\\/");
    if (slash == std::wstring::npos) return E_UNEXPECTED;
    result.resize(slash + 1);
    result += L"LinkStudio.exe";
    return S_OK;
}
class ExplorerCommand final : public IExplorerCommand, public IObjectWithSite {
    long references = 1;
    bool paste;
    ComPtr<IUnknown> site;
    HRESULT FolderPath(IShellItemArray* items, std::wstring& result) {
        ComPtr<IShellItem> item;
        DWORD count = 0;
        if (items && SUCCEEDED(items->GetCount(&count)) && count == 1) {
            HRESULT hr = items->GetItemAt(0, &item);
            if (FAILED(hr)) return hr;
        } else {
            // Folder-background invocations have no selection; ask the active folder view.
            ComPtr<IServiceProvider> services;
            HRESULT hr = site ? site.As(&services) : E_NOINTERFACE;
            if (FAILED(hr)) return hr;
            ComPtr<IFolderView> view;
            hr = services->QueryService(SID_SFolderView, IID_PPV_ARGS(&view));
            if (FAILED(hr)) return hr;
            ComPtr<IPersistFolder2> folder;
            hr = view->GetFolder(IID_PPV_ARGS(&folder));
            if (FAILED(hr)) return hr;
            PIDLIST_ABSOLUTE pidl = nullptr;
            hr = folder->GetCurFolder(&pidl);
            if (FAILED(hr)) return hr;
            hr = SHCreateItemFromIDList(pidl, IID_PPV_ARGS(&item));
            CoTaskMemFree(pidl);
            if (FAILED(hr)) return hr;
        }
        SFGAOF attributes = 0;
        HRESULT hr = item->GetAttributes(SFGAO_FILESYSTEM | SFGAO_FOLDER, &attributes);
        if (FAILED(hr)) return hr;
        if ((attributes & (SFGAO_FILESYSTEM | SFGAO_FOLDER)) != (SFGAO_FILESYSTEM | SFGAO_FOLDER)) return E_INVALIDARG;
        PWSTR path = nullptr;
        hr = item->GetDisplayName(SIGDN_FILESYSPATH, &path);
        if (SUCCEEDED(hr)) { result = path; CoTaskMemFree(path); }
        return hr;
    }
public:
    explicit ExplorerCommand(bool isPaste) : paste(isPaste) { InterlockedIncrement(&g_objects); }
    ~ExplorerCommand() { InterlockedDecrement(&g_objects); }
    IFACEMETHODIMP QueryInterface(REFIID id, void** object) override {
        if (!object) return E_POINTER;
        *object = nullptr;
        if (id == IID_IUnknown || id == __uuidof(IExplorerCommand)) *object = static_cast<IExplorerCommand*>(this);
        else if (id == __uuidof(IObjectWithSite)) *object = static_cast<IObjectWithSite*>(this);
        else return E_NOINTERFACE;
        AddRef(); return S_OK;
    }
    IFACEMETHODIMP_(ULONG) AddRef() override { return InterlockedIncrement(&references); }
    IFACEMETHODIMP_(ULONG) Release() override { long remaining = InterlockedDecrement(&references); if (!remaining) delete this; return remaining; }
    IFACEMETHODIMP SetSite(IUnknown* value) override { site = value; return S_OK; }
    IFACEMETHODIMP GetSite(REFIID id, void** object) override {
        if (!object) return E_POINTER;
        *object = nullptr;
        return site ? site->QueryInterface(id, object) : E_FAIL;
    }
    IFACEMETHODIMP GetTitle(IShellItemArray*, LPWSTR* title) override { return SHStrDupW(paste ? L"Paste symbolic link" : L"Create symbolic link here", title); }
    IFACEMETHODIMP GetIcon(IShellItemArray*, LPWSTR* icon) override {
        try { std::wstring path; HRESULT hr = AppPath(path); return FAILED(hr) ? hr : SHStrDupW((path + L",0").c_str(), icon); }
        catch (...) { return E_OUTOFMEMORY; }
    }
    IFACEMETHODIMP GetToolTip(IShellItemArray*, LPWSTR* tooltip) override {
        return SHStrDupW(paste ? L"Open Symbolic Link Creator with the copied item and this destination" : L"Open Symbolic Link Creator to create a symbolic link in this folder", tooltip);
    }
    IFACEMETHODIMP GetCanonicalName(GUID* name) override { if (!name) return E_POINTER; *name = paste ? CLSID_PasteLink : CLSID_CreateLink; return S_OK; }
    IFACEMETHODIMP GetState(IShellItemArray* items, BOOL, EXPCMDSTATE* state) override {
        if (!state) return E_POINTER;
        *state = ECS_ENABLED;
        if (items) {
            DWORD count = 0;
            if (FAILED(items->GetCount(&count))) { *state = ECS_DISABLED; return S_OK; }
            if (count == 0) return S_OK; // Background; the site supplies the folder on Invoke.
            if (count != 1) { *state = ECS_DISABLED; return S_OK; }
            SFGAOF attributes = 0;
            if (FAILED(items->GetAttributes(SIATTRIBFLAGS_AND, SFGAO_FOLDER | SFGAO_FILESYSTEM, &attributes)) ||
                (attributes & (SFGAO_FOLDER | SFGAO_FILESYSTEM)) != (SFGAO_FOLDER | SFGAO_FILESYSTEM)) *state = ECS_DISABLED;
        }
        return S_OK;
    }
    IFACEMETHODIMP Invoke(IShellItemArray* items, IBindCtx*) override {
        try {
            std::wstring folder, executable;
            HRESULT hr = FolderPath(items, folder);
            if (FAILED(hr)) return hr;
            hr = AppPath(executable);
            if (FAILED(hr)) return hr;
            std::wstring arguments = L"--destination " + QuoteArgument(folder);
            if (paste) arguments += L" --clipboard";
            // The packaged app is asInvoker and cannot be elevated, so launch it with the default verb.
            // A "runas" launch of a packaged exe fails, and NO_UI would hide that failure from the user.
            SHELLEXECUTEINFOW launch = { sizeof(launch) };
            launch.fMask = 0;
            launch.lpFile = executable.c_str();
            launch.lpParameters = arguments.c_str();
            launch.nShow = SW_SHOWNORMAL;
            if (!ShellExecuteExW(&launch)) return HRESULT_FROM_WIN32(GetLastError());
            return S_OK;
        } catch (...) { return E_OUTOFMEMORY; }
    }
    IFACEMETHODIMP GetFlags(EXPCMDFLAGS* flags) override { if (!flags) return E_POINTER; *flags = ECF_DEFAULT; return S_OK; }
    IFACEMETHODIMP EnumSubCommands(IEnumExplorerCommand** commands) override { if (!commands) return E_POINTER; *commands = nullptr; return E_NOTIMPL; }
};
class CommandFactory final : public IClassFactory {
    long references = 1;
    bool paste;
public:
    explicit CommandFactory(bool isPaste) : paste(isPaste) { InterlockedIncrement(&g_objects); }
    ~CommandFactory() { InterlockedDecrement(&g_objects); }
    IFACEMETHODIMP QueryInterface(REFIID id, void** object) override {
        if (!object) return E_POINTER;
        *object = nullptr;
        if (id != IID_IUnknown && id != IID_IClassFactory) return E_NOINTERFACE;
        *object = static_cast<IClassFactory*>(this); AddRef(); return S_OK;
    }
    IFACEMETHODIMP_(ULONG) AddRef() override { return InterlockedIncrement(&references); }
    IFACEMETHODIMP_(ULONG) Release() override { long remaining = InterlockedDecrement(&references); if (!remaining) delete this; return remaining; }
    IFACEMETHODIMP CreateInstance(IUnknown* outer, REFIID id, void** object) override {
        if (!object) return E_POINTER;
        *object = nullptr;
        if (outer) return CLASS_E_NOAGGREGATION;
        auto command = new (std::nothrow) ExplorerCommand(paste);
        if (!command) return E_OUTOFMEMORY;
        HRESULT hr = command->QueryInterface(id, object); command->Release(); return hr;
    }
    IFACEMETHODIMP LockServer(BOOL lock) override { if (lock) InterlockedIncrement(&g_locks); else InterlockedDecrement(&g_locks); return S_OK; }
};
extern "C" HRESULT __stdcall DllGetClassObject(REFCLSID id, REFIID iid, void** object) {
    if (!object) return E_POINTER;
    *object = nullptr;
    if (id != CLSID_CreateLink && id != CLSID_PasteLink) return CLASS_E_CLASSNOTAVAILABLE;
    auto factory = new (std::nothrow) CommandFactory(id == CLSID_PasteLink);
    if (!factory) return E_OUTOFMEMORY;
    HRESULT hr = factory->QueryInterface(iid, object); factory->Release(); return hr;
}
extern "C" HRESULT __stdcall DllCanUnloadNow() { return (g_objects == 0 && g_locks == 0) ? S_OK : S_FALSE; }
BOOL WINAPI DllMain(HINSTANCE instance, DWORD reason, LPVOID) {
    if (reason == DLL_PROCESS_ATTACH) { g_module = instance; }
    return TRUE;
}
