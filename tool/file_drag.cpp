#include <windows.h>
#include <shlobj.h>
#include <shobjidl.h>
#include <wrl/client.h>

extern "C" __declspec(dllexport) void DragAttachment(const wchar_t* path) {
  if (FAILED(OleInitialize(nullptr))) return;
  {
    Microsoft::WRL::ComPtr<IShellItem> item;
    Microsoft::WRL::ComPtr<IDataObject> data;
    if (SUCCEEDED(SHCreateItemFromParsingName(path, nullptr, IID_PPV_ARGS(&item))) &&
        SUCCEEDED(item->BindToHandler(nullptr, BHID_DataObject, IID_PPV_ARGS(&data)))) {
      DWORD effect = 0;
      SHDoDragDrop(nullptr, data.Get(), nullptr, DROPEFFECT_COPY, &effect);
    }
  }
  OleUninitialize();
}
