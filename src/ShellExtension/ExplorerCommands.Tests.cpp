#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <shellapi.h>
#include <shobjidl.h>
#include <shlobj.h>
#include <wrl/client.h>
#include <iostream>
#include <stdexcept>
#include <string>
#include "ShellArguments.h"
using Microsoft::WRL::ComPtr;
static void Check(bool value, const char* message) { if (!value) throw std::runtime_error(message); }
int wmain(int argc, wchar_t** argv) {
    if (argc != 4) return 2;
    HRESULT initialized = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    if (FAILED(initialized)) return 3;
    HMODULE module = LoadLibraryW(argv[1]);
    if (!module) { CoUninitialize(); return 4; }
    int result = 0;
    try {
        auto factoryEntry = reinterpret_cast<HRESULT(__stdcall*)(REFCLSID, REFIID, void**)>(GetProcAddress(module,"DllGetClassObject"));
        auto unload = reinterpret_cast<HRESULT(__stdcall*)()>(GetProcAddress(module,"DllCanUnloadNow"));
        Check(factoryEntry && unload, "COM exports missing");
        Check(unload() == S_OK, "DLL should initially be unloadable");
        const wchar_t* ids[] = { L"{B6E31A5E-4BDB-49CF-9A7C-40A97F5076A1}", L"{68CD217F-C634-4F32-B4AA-9E083B6FE712}" };
        const wchar_t* titles[] = { L"Create symbolic link here", L"Paste symbolic link" };
        for (int i = 0; i < 2; ++i) {
            CLSID id; Check(SUCCEEDED(CLSIDFromString(ids[i], &id)), "Invalid test CLSID");
            ComPtr<IClassFactory> factory;
            Check(SUCCEEDED(factoryEntry(id, IID_PPV_ARGS(&factory))), "Class factory activation failed");
            Check(unload() == S_FALSE, "Live COM objects must prevent unloading");
            ComPtr<IExplorerCommand> command;
            Check(SUCCEEDED(factory->CreateInstance(nullptr,IID_PPV_ARGS(&command))), "Explorer command activation failed");
            PWSTR title = nullptr;
            Check(SUCCEEDED(command->GetTitle(nullptr,&title)), "Command title missing");
            bool correctTitle = std::wstring(title) == titles[i]; CoTaskMemFree(title);
            Check(correctTitle, "Incorrect command title");
            GUID canonical; Check(SUCCEEDED(command->GetCanonicalName(&canonical)) && canonical == id, "Canonical CLSID mismatch");
            PWSTR icon = nullptr; Check(SUCCEEDED(command->GetIcon(nullptr,&icon)), "Icon path missing");
            std::wstring iconPath(icon); CoTaskMemFree(icon);
            Check(iconPath.size() > 2 && iconPath.substr(iconPath.size()-2) == L",0", "Icon index missing");
            iconPath.resize(iconPath.size()-2);
            Check(GetFileAttributesW(iconPath.c_str()) != INVALID_FILE_ATTRIBUTES, "Icon executable missing");
            EXPCMDFLAGS flags; Check(SUCCEEDED(command->GetFlags(&flags)) && flags == ECF_DEFAULT, "Unexpected flags");
            EXPCMDSTATE state;
            Check(SUCCEEDED(command->GetState(nullptr,FALSE,&state)) && state == ECS_ENABLED, "Background command should be enabled");
            for (int selection = 0; selection < 2; ++selection) {
                ComPtr<IShellItem> item; ComPtr<IShellItemArray> items;
                Check(SUCCEEDED(SHCreateItemFromParsingName(argv[selection+2],nullptr,IID_PPV_ARGS(&item))), "Test shell item failed");
                Check(SUCCEEDED(SHCreateShellItemArrayFromShellItem(item.Get(),IID_PPV_ARGS(&items))), "Test selection failed");
                Check(SUCCEEDED(command->GetState(items.Get(),FALSE,&state)), "Selection state failed");
                Check(state == static_cast<EXPCMDSTATE>(selection == 0 ? ECS_ENABLED : ECS_DISABLED), "Folder/file state is incorrect");
                if (selection == 1) Check(FAILED(command->Invoke(items.Get(),nullptr)), "A file must not be accepted as destination");
            }
            Check(FAILED(command->Invoke(nullptr,nullptr)), "Background without a site must fail safely");
            ComPtr<IObjectWithSite> site; Check(SUCCEEDED(command.As(&site)), "IObjectWithSite missing");
            Check(SUCCEEDED(site->SetSite(factory.Get())), "SetSite failed");
            ComPtr<IClassFactory> retrieved; Check(SUCCEEDED(site->GetSite(IID_PPV_ARGS(&retrieved))), "GetSite failed");
            retrieved.Reset(); site->SetSite(nullptr);
            Check(SUCCEEDED(factory->LockServer(TRUE)), "Lock failed");
            Check(SUCCEEDED(factory->LockServer(FALSE)), "Unlock failed");
        }
        Check(unload() == S_OK, "Shell command references leaked");
        for (const std::wstring& path : { std::wstring(L"C:\\"), std::wstring(L"C:\\a & b\\O'Brien"), std::wstring(L"C:\\spaces here\\"), std::wstring(L"quote\"and\\tail\\") }) {
            std::wstring line = L"app.exe --destination " + QuoteArgument(path) + L" --clipboard";
            int count = 0; PWSTR* parsed = CommandLineToArgvW(line.c_str(), &count);
            bool matches = parsed && count == 4 && std::wstring(parsed[2]) == path && std::wstring(parsed[3]) == L"--clipboard";
            LocalFree(parsed); Check(matches, "Destination argument roundtrip failed");
        }
        std::cout << "PASS: both real COM commands, folder/file states, safe invalid invocation, site lifetime, icons, and argument quoting. No UAC prompt or shell registration performed.\n";
    } catch (const std::exception& error) { std::cerr << error.what() << "\n"; result = 1; }
    FreeLibrary(module); CoUninitialize(); return result;
}
