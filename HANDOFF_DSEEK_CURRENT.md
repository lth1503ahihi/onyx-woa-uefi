# BÀN GIAO DỰ ÁN WINDOWS ARM64 — REDMI TURBO 4 PRO

Ngày: 16/12/2026. Tài liệu này thay thế HANDOFF_DSEEK.md và HANDOFF_OPENCODE.md.

## 1. DỰ ÁN NẰM Ở ĐÂU?

**Thư mục dự án chính trên Windows:**

`C:\Users\Administrator\.gemini\antigravity\scratch\onyx-woa-uefi`

Đây là nơi chứa image UEFI, ESP, Windows, tài liệu và platform-tools.
KHÔNG phải thư mục mặc định `C:\Users\Administrator\Documents\Default Project`.
Hãy chuyển working directory của harness sang thư mục dự án chính.

**Source UEFI thực tế trong WSL:**

- Distro: `Ubuntu-24.04`, user `root`.
- Repository: `/root/mu_aloha_platforms`.
- Truy cập từ Explorer:
  `\\wsl.localhost\Ubuntu-24.04\root\mu_aloha_platforms`
- Target: `Platforms/TunaPkg/Device/xiaomi-onyx/`.
- Silicon: `Silicon/QC/Sm8735/`.
- Một phần USB host init:
  `Platforms/AndromedaPkg/Library/DeviceBootManagerLib/DeviceBootManagerLib.c`.

**Công cụ trên Windows:**

`C:\Users\Administrator\.gemini\antigravity\scratch\onyx-woa-uefi\tools\platform-tools\adb.exe`

`C:\Users\Administrator\.gemini\antigravity\scratch\onyx-woa-uefi\tools\platform-tools\fastboot.exe`

**Thư mục nghiên cứu/script tạm:**

`C:\Users\Administrator\AppData\Local\Temp\opencode`

## 2. TRẠNG THÁI BÀN GIAO — BACKUP ĐÃ HOÀN TẤT

Người dùng định flash AOSP và cho biết có thể mất phân vùng Windows/ESP.
Đã sao lưu bản Windows ĐANG CHẠY, không chỉ giữ bản cài sạch cũ.

**Thư mục backup đầy đủ:**

`C:\Users\Administrator\.gemini\antigravity\scratch\onyx-woa-uefi\out\backup-current-20261216-023138`

| File | Kích thước nén | Kích thước raw đã kiểm tra |
| --- | ---: | ---: |
| esp.img.zst | 11,266,374 byte | 536,870,912 byte |
| win.img.zst | 7,750,794,879 byte | 98,670,981,120 byte |

Ngoài ra có `gpt-head.bin`, `gpt-tail.bin`, `manifest.json` và log.

`manifest.json`: `status = COMPLETE_VERIFIED`, cả hai `verified = true`.
Hai file đã được giải nén kiểm tra toàn bộ, zstd không lỗi và độ dài raw
khớp chính xác kích thước phân vùng nguồn.

SHA256 file nén:

- ESP: `d882ed6b6fcc4a05c676336085b6c8e1d6777f8abba9ab9b38a40f62af1623fd`
- WIN: `921185df54c67473c01c04637f0b2348f5897fb7b1b3f6a55ec4c6384762d038`

Backup chỉ ĐỌC phân vùng điện thoại. Không ghi Windows/ESP/Android.
Trạng thái điện thoại được xác nhận cuối: **ADB recovery**, serial `e623e3d4`.
Sau khi backup xong đã báo người dùng có thể tiến hành flash AOSP.
**Không biết người dùng đã flash sau đó hay chưa: phải hỏi/kiểm tra lại.**
Không có tác vụ backup đang chạy cần chờ.

### Khi phục hồi

- File `.img.zst` là RAW nén, KHÔNG phải Android sparse image.
- Cần giải nén hoặc chuyển đổi bằng công cụ thích hợp trước khi flash.
- Windows raw khoảng 98.67 GB; kiểm tra dung lượng đĩa PC trước khi giải nén.
  Có thể cần phương án streaming/sparse phù hợp, không mặc định PC đủ chỗ.
- Đo lại GPT, tên, vị trí và dung lượng phân vùng sau khi flash AOSP.
- Nếu win/esp đã mất, thống nhất kế hoạch chia lại với người dùng trước.
- KHÔNG khôi phục GPT cũ một cách mù quáng lên layout Android mới.
- Giữ nguyên backup gốc và manifest. Backup chứa dữ liệu riêng tư, không publish.
- `out/win.simg` là bản clean CŨ, không phải bản vừa backup.

## 3. MỤC TIÊU VÀ PHẦN ĐÃ CHẠY

Thiết bị: Redmi Turbo 4 Pro, xiaomi-onyx, SM8735/Tuna.
Mục tiêu Windows ARM64 ổn định, GPU/Wi-Fi/audio/touch/display đầy đủ.
Hiện ưu tiên GPU native Adreno 825.

Đã xác nhận trước khi backup:

- Windows vào desktop.
- Task Manager hiện 8 logical processors, idle mát; chưa stress test dài.
- Chuột OTG có nguồn ngoài hoạt động.
- UFS chạy ổn ở Gear 4; Gear 5 gây ngừng hoàn thành I/O.
- GPU hiện BasicDisplay/software; CHƯA có native Adreno acceleration.
- Tài khoản local Admin, mật khẩu trống; AutoLogon tắt.
- Đã sửa lỗi đăng nhập STATUS_NO_SUCH_DOMAIN bằng khởi tạo WORKGROUP
  qua NetJoinDomain; không phải sửa SAM/SID.
- Touch, audio, Wi-Fi nội bộ, VBUS native, xoay màn hình và safe area bo góc
  chưa hoàn thành.

### Baseline UEFI và ESP

- UEFI hoạt động:
  `out\xiaomi-onyx-woa-host-gear4-test.img`
- SHA256:
  `e8fcafca267849cd6992e4f4fa10574dd07460309345ed90e098656fc0417c82`
- ESP trước backup:
  `out\esp_8core_bcd_test.img`
- BCD mặc định không giới hạn 8 core, có fallback 4 core, menu 5 giây.
- 8 core đạt được bằng bỏ BCD numproc=4; không cần sửa MADT/PPTT mới.
- MADT có 8 GICC enabled, MPIDR 0x0..0x700 bước 0x100;
  GICR 0x17180000..0x17340000 bước 0x40000.
- Bản rollback 4 core: `out\esp_4core_sysbcd.img`.

Registry UFS trong Windows đã backup:

`ControlSet001\Enum\ACPI\QCOM24A5\0\Device Parameters`

- HighSpeedGearMode=4
- D3IdleTimeoutInMS=0x7fffffff
- HPBFeatureToggle=0
- WriteBoosterFeatureToggle=0

## 4. NGHIÊN CỨU GPU VÀ KERNEL SOURCE

GPU: Adreno 825, Gen8, chip ID `0x44030000`,
compatible `qcom,adreno-gpu-gen8-6-0`, GPU MMIO `0x03D00000`.

### Nguồn do người dùng cung cấp

1. https://github.com/lth1503ahihi/konoha-kernel-gki
   - main: d6b71af752d00499a238ceff5bab30592cc8d0a8, kernel 6.6.143.
   - Có gpucc/gcc/dispcc/pinctrl/interconnect của Tuna.
   - Đã đọc gpucc-tuna.c: PLL, clock GMU/SMMU, nguồn, reset.
   - Không thấy KGSL/adreno_gen8/ICNSS/WCN7750 trong tên đường dẫn.
   - Partial clone PC:
     `C:\Users\Administrator\AppData\Local\Temp\opencode\konoha-gki-reference`

2. https://github.com/MiCode/Xiaomi_Kernel_OpenSource/tree/onyx-v-oss
   - Commit: 58e48d87fdc02f1e2978547f75ea524962217cc5.
   - Partial clone:
     `C:\Users\Administrator\AppData\Local\Temp\opencode\micode-onyx-v-reference`
   - Đã liệt kê tree 78,168 file, chưa nghiên cứu xong.
   - build.config.msm.onyx kế thừa build.config.msm.sun.
   - onyx.bzl dùng sun.bzl và xiaomi_sm8750_common.bzl.
   - Không suy ra SoC của máy từ config dùng chung.

3. **Bước nghiên cứu tiếp theo rất đáng làm:**
   https://github.com/MiCode/kernel_devicetree/tree/onyx-v-oss
   - Đã xác nhận branch tồn tại, commit
     2e51db4a1ea216ef69122485bf53161743da55b7.
   - CHƯA clone/đọc.
   - Tìm DTS GPU/GMU/SMMU, nguồn, clock, reserved memory và vendor modules.

Còn thiếu nguồn Qualcomm vendor graphics modules chứa KGSL/Gen8/GMU.
Không thể build driver Linux rồi cài trực tiếp vào Windows.
Tôn trọng GPL và attribution nếu tái sử dụng code.

### Driver Windows chính thức đã tải, CHƯA cài

Qualcomm GPU package 2026.10.1:

`C:\Users\Administrator\AppData\Local\Temp\opencode\gpu_2026_10_1`

- Tải và bóc installer như DATA; không chạy installer/SYS.
- Có extracted\qcdx8380 và extracted\qcdx8480: INF/SYS/CAT.
- qcdx8480.inf: 32.0.181.0, ngày 2026-10-06.
- X2 ACPI IDs QCOM0F36 / QCOM0FF5.
- CAT signature Microsoft Windows Hardware Compatibility Publisher đã xác minh.
- **Chưa chứng minh tương thích Adreno 825/chip ID 0x44030000.**
- Không force INF ID hoặc cài nguyên BSP laptop để thử mù.

Nguồn tham khảo:

- https://github.com/WOA-Project/windows_silicon_qcom_kailua (8 Gen 2)
- https://github.com/WOA-Project/windows_silicon_qcom_lanai (8 Gen 3)
- https://github.com/Project-Aloha/mu_aloha_platforms
- https://github.com/kevinshroff/oneplus-open-windows
  (đã được nhắc như nguồn GPU; cần tự kiểm chứng code và mức hoàn thiện,
  không coi lời quảng bá là bằng chứng GPU đã hoạt động.)

## 5. WI-FI VÀ CÁC HẠNG MỤC CÒN THIẾU

- DT chỉ ra WCN7750/WPSS:
  remoteproc-wpss@97000000, qcom,tuna-wpss-pas,
  firmware wcn7750/wpss.mdt, remote PID 13.
- DEV_1107 generic MHI không chứng minh WLAN PCIe WCN785x.
- Driver WLAN 8380 đã kiểm tra: MSL WCN6750, HMT WCN785x, HSP 6490.
  Không package nào được xác nhận phù hợp WCN7750; chưa cài.
- Cần WPSS/PIL/GLINK/power/ACPI platform bring-up, không chỉ INF.
- DT trích từ Android trước đó nằm `/tmp/vb.dts` trong WSL, cần kiểm tra còn file.

## 6. QUY TẮC THAO TÁC

- Không tự flash Android boot/system/firmware, sda1..sda33 hoặc sdb..sdf.
  Người dùng tự thực hiện AOSP; đó không phải giấy phép agent ghi các vùng này.
- Chỉ RAM-boot UEFI, ghi esp/win khi có bước cụ thể đã thống nhất.
- NGAY TRƯỚC mọi fastboot boot:
  `fastboot -s e623e3d4 set_active a`
  sau đó `fastboot -s e623e3d4 boot <img>`.
- Sau AOSP phải xác minh slot/partition/layout; không áp nhãn sda35/sda36 cũ mù.
- Chưa được phép push/publish GitHub. Chỉ công bố khi ổn định và đủ chức năng.
- Không SAM reset/account experiments, không thay Utilman, không xóa user work.
- Không thêm VcsDxe/ICBDxe vào FV: từng gây overflow và màn trắng.
- Không hứa hoàn thành đủ phần cứng trong 7 ngày khi chưa có bằng chứng.
- Người dùng thích tiếng Việt ngắn gọn, kết quả thực; tránh nhiều lần boot đoán.

## 7. SCRIPT VÀ TÀI LIỆU CẦN BIẾT

Trong thư mục temp opencode:

- backup_current_onyx.py: script đã tạo backup hoàn chỉnh ở mục 2.
  Không chạy lại khi không cần.
- auto_ums.ps1: tự reboot recovery và xuất win READ-WRITE; đừng chạy mù.
- onyx_ums_standalone.sh: hỗ trợ ro/rw, xuất riêng Windows qua UMS.
- auto_host_gear4_boot.ps1: PHẢI dùng -KeepEsp để giữ ESP;
  không có flag thì script phục hồi ESP 4 core.
- boot_8core_test.ps1: flash ESP 8 core rồi RAM-boot UEFI.
- inspect_konoha_reference.py: liệt kê tree/tìm tên file ở partial clone.

Trong thư mục dự án:

- docs\DAY3_DAY7_PLAN.md
- docs\WIFI_DRIVER_RESEARCH.md
- docs\KERNEL_SOURCE_REVIEW.md
- docs\onyx_hardware_profile.md

## 8. ĐỀ XUẤT TIẾP TỤC

1. Hỏi/kiểm tra AOSP đã được flash chưa; không tự reboot khi người dùng đang làm.
2. Giữ nguyên backup hiện tại, nghiên cứu GPU/source trên PC trước.
3. Đọc MiCode kernel_devicetree onyx-v-oss và tìm vendor KGSL Gen8.
4. Đối chiếu tài nguyên/phụ thuộc driver X2 với SM8735, không chỉ cùng Gen8.
5. Khi người dùng muốn quay lại Windows, lập kế hoạch layout + restore backup
   để giữ nguyên thành quả đăng nhập/Gear4/8core, không cài sạch mặc định.
6. Chỉ thử GPU/ACPI khi có giả thuyết tương thích cụ thể và rollback rõ ràng.
