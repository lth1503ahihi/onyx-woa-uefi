# onyx-gpu-probe — driver kernel bring-up (nghiên cứu, KHÔNG phải WDDM)

Đây là bước đầu tiên của hướng “viết driver”: một WDM kernel driver ARM64 tối thiểu
để đọc/ghi **có kiểm soát** vùng MMIO GPU của onyx, làm nền cho việc khởi tạo
GPUCC → GMU → SMMU/HFI sau này. Nó **không thay Basic Display, không tăng tốc
DirectX/DWM**. Chỉ dùng trên hệ thống có rollback UEFI/ESP.

## Đã build/sign trên PC

- Toolchain: MSVC 14.44 Build Tools ARM64 + WDK 10.0.26100.
- `ARM64\Release\onyx-gpu-probe.sys` (ARM64, native driver, **test-signed**)
- `ARM64\Release\gpuprobe.exe` (ARM64 user-mode helper)
- `deploy\` chứa bản copy + `OnyxGpuProbeTestRoot.cer` (chỉ public cert) +
  `install-device.ps1`.

Rebuild trên PC:
```powershell
powershell -ExecutionPolicy Bypass -File .\build.ps1
powershell -ExecutionPolicy Bypass -File .\sign-test.ps1
```
`sign-test.ps1` tạo root test `CN=OnyxGpuProbeTestRoot` (LocalMachine\My/Root/
TrustedPublisher) và ký leaf `CN=OnyxGpuProbeTest`. Private key chỉ nằm trên PC;
copy `deploy\` (gồm public cert) sang điện thoại.

## Cài trên Windows-on-onyx (khi máy sẵn sàng test)

Mở PowerShell **Administrator** tại thư mục `deploy`:
```powershell
.\install-device.ps1 -EnableTestSigning   # bật BCD test signing
# reboot Windows-on-onyx
.\install-device.ps1                      # import cert, copy driver, sc create/start
```
Nếu không muốn đổi BCD, không chạy script. Gỡ: `.\install-device.ps1 -Uninstall`
(không tự reboot; test signing có thể tắt bằng `bcdedit /set testsigning off`).

## Dùng helper

```powershell
C:\OnyxGpuProbe\gpuprobe.exe info
C:\OnyxGpuProbe\gpuprobe.exe rd 0x03d90000 16   # GPUCC, read-only 16 dword
C:\OnyxGpuProbe\gpuprobe.exe rd 0x03d9e000 8    # CX_MISC
C:\OnyxGpuProbe\gpuprobe.exe wr 0x03d90004 0    # CẢNH BÁO: ghi MMIO có thể treo máy
```
Whitelist: chỉ `0x03d00000..0x03de8fff` (GPU/GMU/GPUCC/kgsl-SMMU/QTB trên onyx),
4-byte aligned, tối đa 1024 reg mỗi lệnh. Không có thao tác nào ngoài vùng GPU.

## Trạng thái / bước kế

- [x] Toolchain + driver probe ARM64 biên dịch thành công (PE AA64, Native,
      `/INTEGRITYCHECK`), ký test thành công.
- [ ] Load thử trên điện thoại (chưa làm vì PC không thấy ADB/fastboot lúc 03:32).
- [ ] Đọc thử GPUCC/CX_MISC, xác nhận chip ID `0x44030000` và trạng thái clock/GDSC.
- [ ] Viết tiếp các bước bring-up GMU/GPUCC từ
      `...\opencode\clo-graphics-15.0-r13`; đây là phần lớn và nhiều rủi ro.

Nguồn tham khảo: CodeLinaro graphics `gfx-kernel.lnx.15.0.r13-rel` (GPLv2 vendor),
DT onyx; driver này là code gốc MIT, không copy code Qualcomm.
