# Nghiên cứu GPU / Wi‑Fi driver cho onyx — 16/12/2026 (chỉ trên PC)

Không gửi lệnh nào tới điện thoại, không cài/chạy driver, không sửa backup.
Toàn bộ là đọc source, đọc DT/DTBO, đọc tĩnh ELF/symbol và đọc gói driver đã tải.

## 0. Kết luận ngắn

1. **Đã tìm thấy source Linux vendor khớp Adreno 825 (Gen8 6.0)** trên CodeLinaro:
   nhánh `gfx-kernel.lnx.15.0.r13-rel`, commit
   `5695cfca5690b93c2d03eb1a63ad85f8a171b60b` (2026‑07‑31).
   Đây là reference đầy đủ cho GPU/GMU/firmware, **không phải driver Windows**.
2. Module `msm_kgsl.ko` lấy từ BlissRoms onyx xác nhận driver vendor có đúng
   `qcom,adreno-gpu-gen8-6-0`, `gen8_6_0`, firmware `gen80600_gmu.bin`, và
   `adreno-gen8-gmu`. Trước đây tưởng thiếu source KGSL; thực tế **thiếu ở
   MiCode mirror và AOSP mirror cũ**, còn CodeLinaro có bản mới.
3. **Chưa có bằng chứng `qcdx8480` (Adreno Windows 2026.10.1) hỗ trợ
   chip ID `0x44030000` của Adreno 825.** Nó là driver A8x cho dòng X2
   (Glymur/Mahua, chip ID họ `0x4406xxxx`/`0x4407xxxx`). Cùng thế hệ Gen8
   không đủ để force‑bind. Không nên cài thử mù.
4. **Wi‑Fi WCN7750 cần cả một stack Android đặc thù**:
   `wpss_pas` (tuna‑wpss‑pas) + `icnss2` + `qca_cld3_wcn7750` (IPCIE/HIF_TYPE_WCN7750)
   + `wlan_firmware_service` + firmware `wcn7750/*`. Các gói Windows 8380
   đã có (WCN6750/WCN785x/6490) **không phải driver WCN7750**. Không tìm thấy
   gói Windows WCN7750 công khai. Đây vẫn là blocker lớn, không phải chỉ thêm INF.

---

## 1. GPU — bằng chứng phần cứng từ DT

Nguồn: `/tmp/vb.dts` (đã copy sang evidence) và
`MiCode/kernel_devicetree` nhánh `onyx-v-oss`, commit
`2e51db4a1ea216ef69122485bf53161743da55b7`.

Node `qcom,kgsl-3d0@3d00000`:

| Mục | Giá trị |
| --- | --- |
| compatible | `qcom,adreno-gpu-gen8-6-0`, `qcom,kgsl-3d0` |
| `qcom,gpu-model` / chipid | `Adreno825` / `0x44030000` |
| `qcom,ubwc-mode` | 5 |
| reg `kgsl_3d0_reg_memory` | `0x03d00000`, 0x40000 |
| reg `rscc` | `0x03d50000`, 0x10000 |
| reg `cx_dbgc` | `0x03d61000`, 0x3000 |
| reg `cx_misc` | `0x03d9e000`, 0x2000 |
| irq | SPI 300 (`kgsl_3d0_irq`), SPI 80 (`cx_host_irq`) |
| clocks | `gcc_gpu_memnoc_gfx`, `gpu_cc_ahb`, `apb_pclk` |

Node `qcom,gmu@3d37000`:

- compatible `qcom,gen8-gmu`; reg `gmu` `0x03d37000`+0x68000,
  `gmu_ao_blk_dec0` `0x03d40000`+0x10000.
- interrupts SPI 304 (`hfi`), SPI 305 (`gmu`).
- clocks: `gmu_clk`, `cxo_clk`, `axi_clk`, `memnoc_clk`, `ahb_clk`, `hub_clk`.
- power‑domains: `cx`, `gmu_cx`, `gx` (gpucc CX/GMU_CX + gxclkctl GX).
- iommu: `iommus = <&kgsl_smmu 5 0>`; `qcom,ipc-core = <0x400000 0x140000>`;
  `qcom,qmp = <&aoss_qmp>`; `qcom,gmu-freq-table`.
- `zap-shader { memory-region = ... }`.

Node `kgsl-smmu@3da0000` (`msm-arm-smmu-tuna.dtsi`):

- `qcom,qsmmu-v500`, `qcom,adreno-smmu`, reg `0x03da0000`+0x40000,
  `qcom,use-3-lvl-tables`, `dma-coherent`.
- `power-domains = <&gpucc GPU_CC_CX_SMMU_GDSC>`;
  clock `gpu_cc_hlos1_vote_gpu_smmu`; global IRQ SPI 673; nhiều CB IRQ.
- context bank: `gfx3d_user` (iommu id 0), `gfx3d_lpac` (1), `gfx3d_secure` (2);
  GMU dùng SID 5.
- `gpu_qtb@3de8000` +0x1000, stream‑id range 0..0x3ff, IOVA width 49.
- Nguồn đầy đủ hơn ở DT gốc: `msm-arm-smmu-tuna.dtsi` dòng 9–71 và 352–360.

Node GPUCC (`tuna.dtsi` dòng 1918–1942):

- `gpucc: clock-controller@3d90000`, reg `0x03d90000`+0x9800,
  compatible `qcom,tuna-gpucc`; nguồn CX/MX; clock vào `bi_tcxo`, GPLL0 CPH
  và GPLL0_DIV CPH.
- `gxclkctl: clock-controller@3d68024`, reg `0x03d68024`+0x8,
  `power-domains = <&gpucc GPU_CC_CX_GDSC>`, nguồn `vdd_gx`.
- `gxclkctldebugcc: syscon@3d64000`, reg `0x03d64000`+0x6000.
- `gpu_speed_bin` nằm ở qfprom `0x221c8000`, `gpu_speed_bin@138`, size 2 byte,
  bit offset 0, 9 bit.

Lưu ý quyền/khởi tạo: GPU cần GPUCC + CX/GX rail, GPU SMMU/QTB, GMU firmware,
zap shader, HFI/OOB, power votes; chỉ thêm node ACPI hay copy file vào Windows
không làm GPU chạy.

## 2. GPU — source vendor đã tìm thấy

### 2.1 MiCode không có vendor graphics

Đã lập inventory toàn bộ **78.168 đường dẫn** của nhánh `onyx-v-oss`
(`58e48d87fdc02f1e2978547f75ea524962217cc5`). Không có `drivers/gpu/msm`, `msm_kgsl`, tên file `gen8`
của Qualcomm (chỉ có `drivers/gpu/drm/msm` upstream và i915 Intel), không có
`qcacld`/`icnss`. Vì vậy MiCode chỉ là kernel GKI + clock/ICC/Tuna và không
đủ để bring up GPU/Wi‑Fi.

### 2.2 Module prebuilt từ BlissRoms onyx (chỉ đọc tĩnh)

`BlissRoms-Devices/android_device_xiaomi_onyx-kernel`, nhánh `lineage-23.2`,
commit `ba9b4b0b4cddf04b76698d908a5af80c5b716d68` (ghi là cập nhật từ
`OS3.0.7.0.WOLMIXM`; chưa đối chiếu hash với ROM chính thức).

Các file đã tải nguyên vẹn từ Git, không thực thi:

- `modules/vendor_dlkm/msm_kgsl.ko` — ELF ARM64 relocatable, **not stripped**,
  3.214.272 byte, vermagic `6.6.57-android15-8-4k`, build DDK.
- `modules/vendor_boot/gpucc-tuna.ko`, `governor_msm_adreno_tz.ko`,
  `gpu_dump_skip_cdev.ko`.

Bằng chứng trong `msm_kgsl.ko`:

- module alias `of:N*T*Cqcom,kgsl-3d0`.
- chuỗi/tên symbol: `qcom,adreno-gpu-gen8-6-0`, `adreno_gpu_core_gen8_6_0`,
  `gen8_6_0_gpu_registers`, `gen8_6_0_gmu_registers`, `adreno-gen8-gmu`,
  `adreno_gen8_hwsched_gpudev`.
- firmware string: **`gen80600_gmu.bin`**, `gen80000_aqe.fw`, `gen80000_sqe.fw`,
  `gen80000_zap.mbn` (cùng các chip cũ).
- đường dẫn source nhúng: `vendor/qcom/opensource/graphics-kernel/adreno_gen8.c`,
  `adreno_gen8_gmu.c`, `adreno_gen8_hfi.c`, `adreno_gen8_hwsched*.c`,
  `adreno_gen8_rpmh.c`, `kgsl_iommu.c`, `kgsl_pwrctrl.c`…
- Kết luận: driver trên chính onyx là KGSL Gen8‑6‑0 hwsched + GMU, không phải
  drm/msm upstream.

### 2.3 Source khớp trên CodeLinaro

Repo: `https://git.codelinaro.org/clo/la/platform/vendor/qcom/opensource/graphics-kernel`
nhánh `gfx-kernel.lnx.15.0.r13-rel`. Đã clone partial + checkout đầy đủ 214 file.

- `adreno-gpulist.h` dòng 3305–3341:
  `adreno_gpu_core_gen8_6_0`:
  - compatible `qcom,adreno-gpu-gen8-6-0`;
  - feature: APRIV, IOCOHERENT, CONTENT_PROTECTION, LPAC, AQE, GMU_WARMBOOT,
    L3_VOTE, IFPC, PREEMPTION, BCL, ACD, GMU_AB;
  - `gpudev = adreno_gen8_hwsched_gpudev`;
  - `gmufw_name = "gen80600_gmu.bin"`, `aqefw_name = "gen80000_aqe.fw"`,
    `sqefw_name = "gen80000_sqe.fw"`, `zap_name = "gen80000_zap.mbn"`;
  - UBWC config Gen8 (mode 5), AQE/SQE, snapshot riêng `adreno_gen8_6_0_snapshot.h`.
- `adreno.h:1343`: `ADRENO_TARGET(gen8_6_0, ADRENO_REV_GEN8_6_0)`.
- `adreno_gen8_gmu.c`: dùng AOSS QMP, CX/GX GDSC, GMU IOMMU, load firmware,
  HFI; `adreno_gen8.c`, `adreno_gen8_hwsched.c`, `gen8_reg.h`.
- So với module onyx: cùng tên core, cùng tên firmware, cùng source family.
  Branch r13 mới hơn module OS3.0.7 vài tháng nên **không khẳng định
  byte‑for‑byte cùng commit**, nhưng là reference register/flow đáng tin cậy.

AOSP mirror `android.googlesource.com/kernel/msm-modules/graphics` chỉ có
snapshot Wear OS 15 (commit `8cd3d33e...`) với Gen8 0.0/3.0, **không có
gen8_6_0**; CodeLinaro mới có bản đầy đủ.

### 2.4 Đối chiếu driver Windows `qcdx8480` (2026.10.1)

Gói đã bóc chỉ đọc: GPU package `2026.10.1`, qcdx8480:
- INF `32.0.181.0`, ngày 2026‑10‑06, ký CAT hợp lệ.
- **Chỉ có hardware ID ACPI `QCOM\DEV_0F36` và `QCOM\DEV_0FF5`** (nhiều REV);
  không có danh sách chip ID GPU trong INF.
- SYS `qcdxkm8480.sys` (ARM64, 8.4 MB) chứa module A8x:
  `Adreno8X`, `A8xHwl...`, `Glymur`, `D700`, nhiều thông báo lỗi chipId/config.
  A6x = Poipu, A7x = Hamoa, A8x = Glymur/Mahua trong driver này.
- Quét trực tiếp 4‑byte little‑endian trong SYS **không thấy `0x44030000`**
  (không thấy cả các ID `0x4407...` dạng thô; có thể driver mã hóa/ghép ID).
- Nguồn phân tích công khai (chỉ tham khảo, chưa tự kiểm chứng toàn bộ):
  `Snapintosh/q1n1/tools/adreno_x2.py` ghi X2‑85/X2‑90 họ `0x4407...`
  (runtime `0x44070031`/`0x44070041`), file `qcdxkmbase8480*.bin` là cấu hình
  GPU; có đường `ma_...` cho Mahua. Vài patch LKML 2026 nhắc X2‑85 “Mahua”
  chip ID `0x4406...`, vẫn khác họ `0x4403...` của Adreno 825.
- Đã bóc thử `qcdxkmbase8480*.bin` và `qcdxkmsuc8480.mbn` ra thư mục evidence
  (chỉ đọc, không chạy installer/SYS). Các `.bin` có header `base_..._8480`,
  engine `Adreno8X`, `GmemSizePerSlice`, `GmemSize`… nhưng không có chuỗi
  chip ID rõ ràng; không kết luận thêm từ chúng.

**Kết luận GPU:** Có source khớp để nghiên cứu/khởi tạo; **chưa chứng minh**
qcdx8480 chấp nhận Adreno 825. Cần bằng chứng cụ thể trước khi thử ACPI:
ví dụ driver có nhánh chip ID `0x44030000`/Gen8‑6‑0 hay không, hoặc Qualcomm
có gói WDDM khác cho Adreno 825. Không force INF, không copy firmware Android
vào Windows thay driver.

---

## 3. Wi‑Fi WCN7750 — bằng chứng từ DT/DTBO

### 3.1 `vb.dts` — WPSS remoteproc

- `remoteproc-wpss@97000000`: reg `0x97000000`+0x10000,
  compatible `qcom,tuna-wpss-pas`, `firmware-name = "wcn7750/wpss.mdt"`.
- `memory-region = <&wpss_mem>` → `wpss_region@97000000`, `no-map`,
  `0x97000000`+0x1900000 (25 MB).
- `wlan_msa_mem` → `wlan_msa_region@a6400000`, `no-map`, `0xa6400000`+0xc00000.
- clock đầu vào RPMH XO; cx/mx supply mức TURBO 100000 uA; `qcom,qmp = aoss_qmp`;
  interrupts SMP2P (fatal, handover, ready, stop‑ack, shutdown‑ack), watchdog SPI 200.
- `glink-edge`: remote PID 13, mailbox IPCC_CLIENT_WPSS, channel `IPCRTR`.
- Nguồn khảo sát: `tuna.dtsi` dòng 1608–1670, `tuna-reserved-memory.dtsi`
  181–209, `tuna.dtsi` 1537–1560 SMP2P.
- `qcom,qrtr-mhi-cnss` có `qcom,dev-id = <0x1103>` và `<0x1107>`.
  **0x1107 chỉ là QRTR‑MHI generic, không chứng minh WLAN là WCN785x.**
- Firmware WCN7750 cần: `wcn7750/wpss.mdt` (và các segment đi kèm), do WPSS
  PAS nạp; WLAN host driver cần firmware con `wcn7750/athwlan.bin`,
  `athsetup.bin`, `epping.bin`, `otp.bin`, `utf.bin`, `bdwlan.bin`… và
  `wlan/qca_cld/wcn7750/WCNSS_qcom_cfg.ini`, `wlan_mac.bin`.

### 3.2 DTBO — node `qcom,wcn7750` (Bliss `images/dtbo.img`, OS3.0.7)

Overlay `fragment@48` có `qcom,wcn7750` với:

- compatible `qcom,wcn7750`, `wcn-hw-version = "wcn7750"`,
  `qcom,rproc-handle = <&wpss_pas>`, `qcom,wlan`, `qcom,fw-prefix`,
  `pin-ctrl-support`, `dma-coherent`.
- interrupts **SPI 0x300..0x31f** (32 IRQ); `reg-names = "msi_addr", "smmu_iova_ipa"`,
  reg `<0x17110040 0>`, `<0xc0000000 0x10000>`.
- `iommus = <&apps_smmu 0x1400 0x01>`; `qcom,iommu-group` cho direct‑link;
  direct link riêng `qcom,icnss-direct-link` iommus SID `0x100f`.
- cấu hình cung cấp: `vdd-1.2-io`, `vdd-1.8-io`, `vdd-1.3-rfa`, `vdd-1.8-xo`,
  `vdd-cx-mx` kèm dải voltage; `qcom,qmp = aoss_qmp`;
  interconnect `pcie_to_memnoc`, `memnoc_to_ddr`;
  các GPIO `wlan-en-gpio`, `sw-ctrl-gpio`, `dev-sol-gpio`, `host-sol-gpio`,
  pinctrl `sw_ctrl`, `mpm_wake_set_gpios`.
- `qcom,wlan-msa-fixed-region` trỏ tới `wlan_msa_mem`.
- `icnss_sw_ctrl`, các SMP2P WLAN in/out, `icnss_cdev1/2` (thermal cooling).

Đây là bằng chứng WCN7750 là thiết bị iWCN tích hợp qua WPSS + PCIe‑style data
path, không phải card PCIe rời cắm chuẩn. Muốn có Wi‑Fi trên Windows phải cung
cấp tương đương các nguồn/clock/GPIO/MSI/SMMU/rproc + firmware loader trong
ACPI/UEFI hoặc driver riêng.

### 3.3 Module vendor đã lấy

Từ cùng Bliss repo:

| Module | Kích thước | Vai trò / bằng chứng |
| --- | ---: | --- |
| `qca_cld3_wcn7750.ko` | 19.9 MB | WLAN host driver; depends `cfg80211, cnss_prealloc, qcom_iommu_util, sched-walt, qcom_va_minidump, cnss_nl, hwid, cnss_utils, icnss2, rproc_qcom_common, qmi_helpers`. |
| `icnss2.ko` | 481 KB | platform driver; alias `qcom,icnss`, `qcom,wcn7750`, `qcom,wcn6450`, `qcom,wcn6750`, `qcom,icnss-direct-link`; depends `wlan_firmware_service`, `rproc_qcom_common`, `qcom_aoss`, `qmi_helpers`… |
| `wlan_firmware_service.ko` | 99 KB | WMI/QMI service cấp firmware cho WLAN. |
| `qcom_q6v5_pas.ko` | 122 KB | alias có `qcom,tuna-wpss-pas`, `qcom,tuna-adsp-pas`, `qcom,tuna-modem-pas`… |
| `qmi_helpers.ko`, `qrtr-mhi.ko`, `cnss_utils.ko`, `cnss_nl.ko`, `cnss_prealloc.ko` | nhỏ | phụ trợ IPC/QMI. |

`qca_cld3_wcn7750.ko`:

- source path nhúng `vendor/qcom/opensource/wlan/qcacld-3.0/cmn/hif/src/ipcie/if_ipci.c`,
  `.../hal/wifi3.0/wcn7750/hal_wcn7750.c`;
- chuỗi `%s: HIF_TYPE_WCN7750`, `TARGET_TYPE_WCN7750`, `pld_ipci_wcn7750`,
  `host_ce_config_wlan_wcn7750`, `target_ce_config_wlan_wcn7750`,
  `wcn7750/athwlan.bin`, `wcn7750/athsetup.bin`,
  `wlan/qca_cld/wcn7750/WCNSS_qcom_cfg.ini`;
- dùng IPCIE + MHI wake (`mhi_force_wake_*`), `pld_ipci_*`; không phải driver
  MSL (SNOC) của WCN6750.
- vermagic `6.6.57-android15-8-4k`; license Dual BSD/GPL của Qualcomm Atheros.

`icnss2.ko` (trích strings/symbols):

- boot WPSS rproc (`Failed to boot wpss rproc`), nhận SMP2P SSR, ánh xạ MSI,
  IOMMU SMMU IOVA IPA (`0xc0000000`+0x10000), quản lý rail/GPIO theo DT.
- `mhi_*`, `icnss_get_mhi_state`, `icnss_is_pci_ep_awake`:
  WCN7750 dùng chung mô hình MHI nhưng firmware/WMI/CE riêng của WCN7750.

### 3.4 Đối chiếu gói Windows

- `qcwlanhmt8380` (200.0.57.0): `PCI\VEN_17CB&DEV_1107`, mô tả WCN785x/NCM865,
  firmware `wlanfw20.mbn` và `bdwlan_wcn785x_...`; không có WCN7750.
- `qcwlanmsl8380`: WCN6750 (`WPSS\VEN_QCOM&DEV_0C28`), khác bus/driver.
- `qcwlanhsp8380`: họ 6490, `PCI\VEN_17CB&DEV_1103`.
- `qcwlanmsl_ext_wpss8380`: extension WPSS/PIL/PDSR cho SC8380, địa chỉ
  reserved memory riêng (ví dụ 0x8FA00000), không dùng cho tuna.
- Repo `WOA-Project/Qualcomm-Reference-Drivers` master `ad6e472…` (97451 path)
  **không có path nào chứa `7750`**.
- Gói Windows GPU 2026.10.1 không có driver WLAN WCN7750.
- Linux mainline mới có ath12k WCN7750 (v7.3) nhưng là driver Linux, không cài
  được vào Windows và không giải quyết WPSS/ACPI Windows.

**Kết luận Wi‑Fi:** Không có gói Windows WCN7750 khả dụng đã xác nhận.
Cài `qcwlanhmt8380` rồi đổi ID thiết bị là không hợp lệ; WCN7750 khác
firmware API/CE/WMI. Cần driver Windows tương thích WCN7750 (của Qualcomm/OEM)
+ bring‑up nền tảng; hoặc chấp nhận USB Wi‑Fi/tether cho mạng tạm.

---

## 4. Việc nên làm tiếp (PC‑only, không đụng điện thoại)

1. Đọc `adreno-gpulist.h`, `adreno_gen8.c`, `adreno_gen8_gmu.c`,
   `adreno_gen8_hwsched.c`, `gen8_reg.h` tại
   `...\opencode\clo-graphics-15.0-r13` để lập bản đồ tài nguyên bắt buộc.
2. So `qcdx8480` với nguồn trên: tìm bảng chip ID/ACPI config mà KMD chấp nhận;
   tìm gói Windows mới hơn hoặc driver cho Adreno 825 từ OEM. Chỉ đề xuất thử
   ACPI khi có giả thuyết rõ + rollback; hiện chưa đủ bằng chứng.
3. Không đầu tư cài `qcwlan*8380` cho WCN7750. Nếu muốn Wi‑Fi thật, cần tìm
   driver Windows WCN7750 chính hãng trước; song song ghi lại yêu cầu WPSS/ICNSS
   để đối chiếu nếu có driver.
4. Trước khi quay lại thử trên máy: kiểm tra trạng thái điện thoại/slot/layout,
   dùng backup `backup-current-20261216-023138` và quy trình cũ, không đè AOSP.

## 5. Vị trí artefact nghiên cứu (PC)

- `C:\Users\Administrator\AppData\Local\Temp\opencode\onyx-gpu-wifi-research`
  - `dt/` : `onyx-sm8735.dtsi`, `tuna/tuna.dtsi`, `tuna/msm-arm-smmu-tuna.dtsi`…
  - `vb.dts`, `dtbo/ov0.dts`
  - `kgsl.strings.txt`, `wlan.strings.txt`, `icnss2.strings.txt`,
    `win-qcdx8480.strings.txt`, `win-qcdx8380.strings.txt`
  - `bliss-modules/` (các `.ko` đã tải, không chạy)
  - `win-gpu-8480-configs/` (các `.bin/.mbn` bóc từ installer, không chạy)
  - `kernel-tree.txt`, `bliss-tree.txt`, `clo-graphics-r13-tree.txt`
- Clone:
  - `...\opencode\micode-devicetree-reference` (onyx DT)
  - `...\opencode\clo-graphics-15.0-r13` (source graphics đầy đủ)
  - `...\opencode\bliss-onyx-kernel-reference` (metadata + module onyx)
  - `...\opencode\woa-qualcomm-reference-drivers` (inventory, shallow partial)

## 6. Nguồn ngoài chính

- CodeLinaro graphics r13:
  https://git.codelinaro.org/clo/la/platform/vendor/qcom/opensource/graphics-kernel/-/tree/gfx-kernel.lnx.15.0.r13-rel
- AOSP graphics (mirror cũ): https://android.googlesource.com/kernel/msm-modules/graphics
- BlissRoms onyx kernel mirror:
  https://github.com/BlissRoms-Devices/android_device_xiaomi_onyx-kernel
- MiCode devicetree: https://github.com/MiCode/kernel_devicetree/tree/onyx-v-oss
- WOA reference drivers: https://github.com/WOA-Project/Qualcomm-Reference-Drivers
- Phân tích qcdx8480 công khai (tham khảo): https://github.com/Snapintosh/q1n1/blob/main/tools/adreno_x2.py
- A8x/Gen8 source snapshot: https://android.googlesource.com/kernel/msm-modules/graphics/+/refs/tags/android-wear-15.0.0_r0.12
- Nghiên cứu bring-up Gen8 công khai (X2, chỉ tham khảo): https://github.com/Snapintosh/q1n1

## 7. Đánh giá khả thi “viết driver GPU rồi tích hợp vào Windows”

Trạng thái công cụ trên PC lúc 16/12/2026 03:12: không có Windows Kits/WDK,
Visual Studio/msbuild, clang-cl hay cmake. Muốn build kể cả driver thử nghiệm
cũng phải cài toolchain (WDK + MSVC ARM64) và bật test signing (hoặc dùng
driver đã ký).

Các lớp của một giải pháp tăng tốc GPU Windows:

1. **ACPI/UEFI platform**: mô tả GPUCC/GMU/SMMU, IRQ, power/clocks, firmware
   memory, secure zap. Chưa có.
2. **WDDM KMD** (`qcdxkm*.sys`): quản lý Dxgkrnl, VidMm/VidSch, GPU VA, fence,
   interrupt, firmware GMU, power. Viết mới từ đầu là dự án nhiều người/năm,
   không thể làm trong vài ngày; còn cần ký driver.
3. **UMD Direct3D/Vulkan/OpenGL**: trình biên dịch shader, command stream cho
   Adreno. Mesa Turnip là UMD Vulkan Linux/Android, không cắm trực tiếp vào
   WDDM. Không có UMD Windows mở cho Adreno.

Vì vậy con đường thực tế để **có tăng tốc** là tái sử dụng KMD/UMD Qualcomm
đã ký, không phải viết mới WDDM. `qcdx8480` nhiều khả năng hardcode layout X2:
ví dụ GPU base 0x03d00000 trùng với onyx nhưng GMU X2 ở 0x03d6c000/GMU GX
0x03d6a000, còn onyx GMU ở 0x03d37000/0x03d40000; GPUCC X2/Glymur cũng khác
register. Do đó chưa có cơ sở ghép qcdx8480 vào onyx.

Một driver kernel **bring-up nghiên cứu** (không phải WDDM, không làm DWM/
DirectX tăng tốc) có thể khả thi về lâu dài: cài WDK, viết driver KMDF tối
thiểu bind qua ACPI, map GPUCC/GMU/SMMU, đọc chip ID, cấp clock/power, nạp
GMU firmware và thử HFI. Cần test signing và tuyệt đối có rollback UEFI/ESP.
Đây là hướng học thuật, không cam kết có tăng tốc đồ họa trong 7 ngày.

## 8. Quyết định sau khi kiểm tra thêm gói Qualcomm (03:14 16/12/2026)

Đã kiểm tra thêm danh sách phần cứng của bản Qualcomm Adreno Driver
v2026.10.1: gói được niêm yết cho **Adreno X2 Series** (X2‑85/X2‑90 laptop),
không có Adreno 825/điện thoại. `qcdx8380` là X1, `qcdx8480` là X2; không có
gói thứ ba cho Adreno 825 trong installer. Vì vậy không có WDDM KMD/UMD đã ký
nào của Qualcomm để tái sử dụng cho onyx ở thời điểm này.

Mình chọn **không viết mới WDDM và không force‑bind qcdx8480**: không có cơ sở
kỹ thuật, rủi ro treo/BSOD khi boot, trong khi mục tiêu là giữ baseline
Windows 8‑core/OTG ổn định. Hướng còn lại chỉ là driver bring‑up nghiên cứu
(không tăng tốc DWM/DirectX), cần cài WDK/MSVC ARM64 và test signing; chưa
triển khai vì không đem lại tính năng người dùng mong muốn. Muốn có tăng tốc
thật cần Qualcomm/OEM cung cấp WDDM cho Adreno 825/SM8735 hoặc dự án mở quy
mô lớn với tài liệu ký/secure firmware.
