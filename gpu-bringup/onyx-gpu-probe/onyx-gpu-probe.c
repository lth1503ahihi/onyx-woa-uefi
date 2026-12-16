/*
 * onyx-gpu-probe - minimal research-only Windows kernel register probe.
 *
 * Purpose: allow a privileged user-mode helper to read/write a small,
 * whitelisted MMIO window covering the Adreno 825 GPU blocks on Redmi
 * Turbo 4 Pro (onyx / SM8735) while developing a bring-up driver.
 *
 * This is NOT a display driver and provides NO graphics acceleration.
 * It is an experimental diagnostic vehicle. Writes can hang the GPU or
 * the whole machine; only run on a device with a verified rollback.
 *
 * Contact: project onyx-woa-uefi. License: MIT (original code only).
 */
#include <ntddk.h>
#include <wdmsec.h>

#define ONYX_DEVICE_NAME  L"\\Device\\OnyxGpuProbe"
#define ONYX_SYMLINK_NAME L"\\DosDevices\\OnyxGpuProbe"

/* GPU MMIO window from onyx DT: GPU, GMU, GPUCC, kgsl-smmu, QTB. */
#define ONYX_GPU_WINDOW_START 0x0000000003D00000ULL
#define ONYX_GPU_WINDOW_END   0x0000000003DE9000ULL
/* Narrow GCC slice for the GPU-related branches/BCR (GPU_CFG_AHB at 0x171004). */
#define ONYX_GCC_WINDOW_START 0x0000000000171000ULL
#define ONYX_GCC_WINDOW_END   0x0000000000171200ULL

#define ONYX_IOCTL_READ  CTL_CODE(FILE_DEVICE_UNKNOWN, 0x801, METHOD_BUFFERED, FILE_ANY_ACCESS)
#define ONYX_IOCTL_WRITE CTL_CODE(FILE_DEVICE_UNKNOWN, 0x802, METHOD_BUFFERED, FILE_ANY_ACCESS)
#define ONYX_IOCTL_INFO  CTL_CODE(FILE_DEVICE_UNKNOWN, 0x803, METHOD_BUFFERED, FILE_ANY_ACCESS)

#define ONYX_MAX_REGS_PER_IO 1024

typedef struct _ONYX_READ_REQUEST {
    ULONG64 Address;
    ULONG   Count;      /* number of 32-bit registers */
} ONYX_READ_REQUEST, *PONYX_READ_REQUEST;

typedef struct _ONYX_WRITE_REQUEST {
    ULONG64 Address;
    ULONG   Value;
} ONYX_WRITE_REQUEST, *PONYX_WRITE_REQUEST;

typedef struct _ONYX_INFO {
    ULONG   Version;
    ULONG64 WindowStart;
    ULONG64 WindowEnd;
    ULONG   MaxRegsPerIo;
} ONYX_INFO, *PONYX_INFO;

static PHYSICAL_ADDRESS OnyxPhysicalAddress(_In_ ULONG64 Address);
static BOOLEAN OnyxIsWhitelisted(_In_ ULONG64 Address, _In_ ULONG Length);

/*
 * KDNET mailbox protocol ("onyx-agent"):
 * Host WinDbg writes Seq>Ack and the request fields (ed/eq or .readmem).
 * The boot-start worker thread executes it and sets Ack=Seq; responses are
 * emitted with DbgPrint (captured by kd.exe) and also stored in Values[].
 * Op: 1 = read Count dwords at Address, 2 = write Value to Address.
 */
#define ONYX_OP_READ  1
#define ONYX_OP_WRITE 2
#define ONYX_OP_REBOOT 3
NTKERNELAPI VOID HalReturnToFirmware(ULONG Action);
typedef struct _ONYX_MAILBOX {
    volatile ULONG   Seq;
    volatile ULONG   Ack;
    volatile ULONG   Op;
    volatile ULONG   Status;
    volatile ULONG   Count;
    volatile ULONG   Value;
    volatile ULONG64 Address;
    ULONG            Values[ONYX_MAX_REGS_PER_IO];
} ONYX_MAILBOX;

ONYX_MAILBOX g_OnyxMailbox;
static volatile LONG g_OnyxStop;
static PKTHREAD g_OnyxWorkerThread;

/* Read/write helpers shared by the IRP path and the KDNET mailbox worker. */
static NTSTATUS OnyxMmioReadRegisters(_In_ ULONG64 Address, _In_ ULONG Count, _Out_writes_(Count) PULONG Values)
{
    ULONG bytes;
    PVOID mapped;
    ULONG i;
    if (Count == 0 || Count > ONYX_MAX_REGS_PER_IO)
        return STATUS_INVALID_PARAMETER;
    bytes = Count * sizeof(ULONG);
    if (!OnyxIsWhitelisted(Address, bytes))
        return STATUS_ACCESS_DENIED;
    mapped = MmMapIoSpaceEx(OnyxPhysicalAddress(Address), bytes, PAGE_READWRITE | PAGE_NOCACHE);
    if (mapped == NULL)
        return STATUS_INSUFFICIENT_RESOURCES;
    for (i = 0; i < Count; i++)
        Values[i] = READ_REGISTER_ULONG((PULONG)((PUCHAR)mapped + (i * sizeof(ULONG))));
    MmUnmapIoSpace(mapped, bytes);
    return STATUS_SUCCESS;
}

static NTSTATUS OnyxMmioWriteRegister(_In_ ULONG64 Address, _In_ ULONG Value)
{
    PVOID mapped;
    if (!OnyxIsWhitelisted(Address, sizeof(ULONG)))
        return STATUS_ACCESS_DENIED;
    mapped = MmMapIoSpaceEx(OnyxPhysicalAddress(Address), sizeof(ULONG), PAGE_READWRITE | PAGE_NOCACHE);
    if (mapped == NULL)
        return STATUS_INSUFFICIENT_RESOURCES;
    WRITE_REGISTER_ULONG((PULONG)mapped, Value);
    MmUnmapIoSpace(mapped, sizeof(ULONG));
    return STATUS_SUCCESS;
}

static VOID OnyxProcessMailbox(VOID)
{
    ULONG seq = g_OnyxMailbox.Seq;
    ULONG op, status, count, i, value;
    ULONG64 address;
    if (seq == g_OnyxMailbox.Ack)
        return;
    op = g_OnyxMailbox.Op;
    count = g_OnyxMailbox.Count;
    value = g_OnyxMailbox.Value;
    address = g_OnyxMailbox.Address;
    if (op == ONYX_OP_READ) {
        if (count > ONYX_MAX_REGS_PER_IO) {
            status = STATUS_INVALID_PARAMETER;
        } else {
            status = OnyxMmioReadRegisters(address, count, g_OnyxMailbox.Values);
        }
    } else if (op == ONYX_OP_WRITE) {
        status = OnyxMmioWriteRegister(address, value);
    } else if (op == ONYX_OP_REBOOT) {
        g_OnyxMailbox.Status = STATUS_SUCCESS;
        g_OnyxMailbox.Ack = seq;
        KeMemoryBarrier();
        DbgPrint("OnyxGpuProbe: mailbox REBOOT requested\n");
        HalReturnToFirmware(3); /* HalRebootRoutine */
        return;
    } else {
        status = STATUS_INVALID_DEVICE_REQUEST;
    }
    g_OnyxMailbox.Status = status;
    KeMemoryBarrier();
    g_OnyxMailbox.Ack = seq;
    DbgPrint("OnyxGpuProbe: MB seq=%u op=%u addr=%08llx count=%u value=%08x status=%08x\n",
             seq, op, address, count, value, status);
    if (NT_SUCCESS(status) && op == ONYX_OP_READ) {
        for (i = 0; i < count; i++)
            DbgPrint("OnyxGpuProbe: MB[%u] = %08x\n", i, g_OnyxMailbox.Values[i]);
    }
}

static VOID OnyxWorkerThread(_In_ PVOID Context)
{
    LARGE_INTEGER interval;
    UNREFERENCED_PARAMETER(Context);
    interval.QuadPart = -10000; /* 1 ms polling is plenty for a debug mailbox */
    while (!g_OnyxStop) {
        OnyxProcessMailbox();
        KeDelayExecutionThread(KernelMode, FALSE, &interval);
    }
    PsTerminateSystemThread(STATUS_SUCCESS);
}

static PHYSICAL_ADDRESS OnyxPhysicalAddress(_In_ ULONG64 Address)
{
    PHYSICAL_ADDRESS pa;
    pa.QuadPart = Address;
    return pa;
}

static BOOLEAN OnyxIsWhitelisted(_In_ ULONG64 Address, _In_ ULONG Length)
{
    if (Length == 0 || (Length & 3) != 0)
        return FALSE;
    if ((Address & 3) != 0)
        return FALSE;
    if (Address >= ONYX_GPU_WINDOW_START && Address <= ONYX_GPU_WINDOW_END &&
        Length <= ONYX_GPU_WINDOW_END - Address)
        return TRUE;
    if (Address >= ONYX_GCC_WINDOW_START && Address <= ONYX_GCC_WINDOW_END &&
        Length <= ONYX_GCC_WINDOW_END - Address)
        return TRUE;
    return FALSE;
}

static NTSTATUS OnyxDispatchCreateClose(_In_ PDEVICE_OBJECT DeviceObject, _In_ PIRP Irp)
{
    UNREFERENCED_PARAMETER(DeviceObject);
    Irp->IoStatus.Status = STATUS_SUCCESS;
    Irp->IoStatus.Information = 0;
    IoCompleteRequest(Irp, IO_NO_INCREMENT);
    return STATUS_SUCCESS;
}

static NTSTATUS OnyxDispatchDeviceControl(_In_ PDEVICE_OBJECT DeviceObject, _In_ PIRP Irp)
{
    PIO_STACK_LOCATION stack = IoGetCurrentIrpStackLocation(Irp);
    ULONG code = stack->Parameters.DeviceIoControl.IoControlCode;
    ULONG inLen = stack->Parameters.DeviceIoControl.InputBufferLength;
    ULONG outLen = stack->Parameters.DeviceIoControl.OutputBufferLength;
    PVOID buffer = Irp->AssociatedIrp.SystemBuffer;
    NTSTATUS status = STATUS_INVALID_DEVICE_REQUEST;
    ULONG_PTR info = 0;

    UNREFERENCED_PARAMETER(DeviceObject);

    if (buffer == NULL) {
        status = STATUS_INVALID_PARAMETER;
        goto done;
    }

    if (code == ONYX_IOCTL_INFO) {
        if (outLen < sizeof(ONYX_INFO)) {
            status = STATUS_BUFFER_TOO_SMALL;
            goto done;
        }
        {
            PONYX_INFO out = (PONYX_INFO)buffer;
            out->Version = 2;
            out->WindowStart = ONYX_GPU_WINDOW_START;
            out->WindowEnd = ONYX_GPU_WINDOW_END;
            out->MaxRegsPerIo = ONYX_MAX_REGS_PER_IO;
            info = sizeof(ONYX_INFO);
            status = STATUS_SUCCESS;
        }
    } else if (code == ONYX_IOCTL_READ) {
        ONYX_READ_REQUEST req;
        ULONG bytes;
        PVOID mapped;
        ULONG i;

        if (inLen < sizeof(req) || outLen < sizeof(ULONG)) {
            status = STATUS_BUFFER_TOO_SMALL;
            goto done;
        }
        RtlCopyMemory(&req, buffer, sizeof(req));
        if (req.Count == 0 || req.Count > ONYX_MAX_REGS_PER_IO) {
            status = STATUS_INVALID_PARAMETER;
            goto done;
        }
        bytes = req.Count * sizeof(ULONG);
        if (!OnyxIsWhitelisted(req.Address, bytes)) {
            status = STATUS_ACCESS_DENIED;
            goto done;
        }
        if (outLen < bytes) {
            status = STATUS_BUFFER_TOO_SMALL;
            goto done;
        }
        mapped = MmMapIoSpaceEx(OnyxPhysicalAddress(req.Address), bytes,
                                PAGE_READWRITE | PAGE_NOCACHE);
        if (mapped == NULL) {
            status = STATUS_INSUFFICIENT_RESOURCES;
            goto done;
        }
        for (i = 0; i < req.Count; i++) {
            ((PULONG)buffer)[i] = READ_REGISTER_ULONG((PULONG)((PUCHAR)mapped + (i * sizeof(ULONG))));
        }
        MmUnmapIoSpace(mapped, bytes);
        info = bytes;
        status = STATUS_SUCCESS;
    } else if (code == ONYX_IOCTL_WRITE) {
        ONYX_WRITE_REQUEST req;
        PVOID mapped;
        ULONG value;

        if (inLen < sizeof(req)) {
            status = STATUS_INVALID_PARAMETER;
            goto done;
        }
        RtlCopyMemory(&req, buffer, sizeof(req));
        if (!OnyxIsWhitelisted(req.Address, sizeof(ULONG))) {
            status = STATUS_ACCESS_DENIED;
            goto done;
        }
        mapped = MmMapIoSpaceEx(OnyxPhysicalAddress(req.Address), sizeof(ULONG),
                                PAGE_READWRITE | PAGE_NOCACHE);
        if (mapped == NULL) {
            status = STATUS_INSUFFICIENT_RESOURCES;
            goto done;
        }
        value = req.Value;
        WRITE_REGISTER_ULONG((PULONG)mapped, value);
        MmUnmapIoSpace(mapped, sizeof(ULONG));
        status = STATUS_SUCCESS;
    }

done:
    Irp->IoStatus.Status = status;
    Irp->IoStatus.Information = info;
    IoCompleteRequest(Irp, IO_NO_INCREMENT);
    return status;
}

static VOID OnyxDriverUnload(_In_ PDRIVER_OBJECT DriverObject)
{
    UNICODE_STRING symlink;
    PDEVICE_OBJECT device;

    g_OnyxStop = 1;
    KeMemoryBarrier();
    if (g_OnyxWorkerThread != NULL) {
        KeWaitForSingleObject(g_OnyxWorkerThread, Executive, KernelMode, FALSE, NULL);
        ObDereferenceObject(g_OnyxWorkerThread);
        g_OnyxWorkerThread = NULL;
    }

    RtlInitUnicodeString(&symlink, ONYX_SYMLINK_NAME);
    IoDeleteSymbolicLink(&symlink);

    device = DriverObject->DeviceObject;
    if (device != NULL)
        IoDeleteDevice(device);
}

NTSTATUS DriverEntry(_In_ PDRIVER_OBJECT DriverObject, _In_ PUNICODE_STRING RegistryPath)
{
    UNICODE_STRING deviceName;
    UNICODE_STRING symlinkName;
    PDEVICE_OBJECT device = NULL;
    NTSTATUS status;

    UNREFERENCED_PARAMETER(RegistryPath);

    DbgPrint("OnyxGpuProbe: loading research probe driver\n");

    RtlInitUnicodeString(&deviceName, ONYX_DEVICE_NAME);
    {
        /* Research-only device: allow a non-elevated interactive user to run gpuprobe.exe. */
        UNICODE_STRING sddl;
        RtlInitUnicodeString(&sddl, L"D:P(A;;GA;;;SY)(A;;GA;;;BA)(A;;GA;;;WD)");
        status = IoCreateDeviceSecure(DriverObject, 0, &deviceName, FILE_DEVICE_UNKNOWN,
                                      FILE_DEVICE_SECURE_OPEN, FALSE, &sddl, NULL, &device);
    }
    if (!NT_SUCCESS(status)) {
        DbgPrint("OnyxGpuProbe: IoCreateDeviceSecure failed 0x%08X\n", status);
        return status;
    }

    RtlInitUnicodeString(&symlinkName, ONYX_SYMLINK_NAME);
    status = IoCreateSymbolicLink(&symlinkName, &deviceName);
    if (!NT_SUCCESS(status)) {
        DbgPrint("OnyxGpuProbe: IoCreateSymbolicLink failed 0x%08X\n", status);
        IoDeleteDevice(device);
        return status;
    }

    DriverObject->MajorFunction[IRP_MJ_CREATE] = OnyxDispatchCreateClose;
    DriverObject->MajorFunction[IRP_MJ_CLOSE] = OnyxDispatchCreateClose;
    DriverObject->MajorFunction[IRP_MJ_DEVICE_CONTROL] = OnyxDispatchDeviceControl;
    DriverObject->DriverUnload = OnyxDriverUnload;

    /* Keep the IRP buffering flags conservative for METHOD_BUFFERED. */
    device->Flags |= DO_BUFFERED_IO;
    device->Flags &= ~DO_DEVICE_INITIALIZING;

    {
        HANDLE threadHandle = NULL;
        status = PsCreateSystemThread(&threadHandle, THREAD_ALL_ACCESS, NULL, NULL, NULL,
                                      OnyxWorkerThread, NULL);
        if (!NT_SUCCESS(status)) {
            DbgPrint("OnyxGpuProbe: PsCreateSystemThread failed 0x%08X\n", status);
            IoDeleteSymbolicLink(&symlinkName);
            IoDeleteDevice(device);
            return status;
        }
        status = ObReferenceObjectByHandle(threadHandle, THREAD_ALL_ACCESS, *PsThreadType,
                                           KernelMode, (PVOID *)&g_OnyxWorkerThread, NULL);
        ZwClose(threadHandle);
        if (!NT_SUCCESS(status)) {
            DbgPrint("OnyxGpuProbe: ObReferenceObjectByHandle(thread) failed 0x%08X\n", status);
            IoDeleteSymbolicLink(&symlinkName);
            IoDeleteDevice(device);
            return status;
        }
    }

    DbgPrint("OnyxGpuProbe: v4 ready; window %llx-%llx mailbox=%p (NO graphics acceleration)\n",
             ONYX_GPU_WINDOW_START, ONYX_GPU_WINDOW_END, &g_OnyxMailbox);
    return STATUS_SUCCESS;
}
