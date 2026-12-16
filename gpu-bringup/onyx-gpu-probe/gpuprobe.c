/*
 * gpuprobe.exe - user-mode helper for onyx-gpu-probe.sys (research only).
 * Build: ARM64. Usage:
 *   gpuprobe info
 *   gpuprobe rd <hex-address> [count]
 *   gpuprobe wr <hex-address> <hex-value>
 */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define ONYX_IOCTL_READ  CTL_CODE(FILE_DEVICE_UNKNOWN, 0x801, METHOD_BUFFERED, FILE_ANY_ACCESS)
#define ONYX_IOCTL_WRITE CTL_CODE(FILE_DEVICE_UNKNOWN, 0x802, METHOD_BUFFERED, FILE_ANY_ACCESS)
#define ONYX_IOCTL_INFO  CTL_CODE(FILE_DEVICE_UNKNOWN, 0x803, METHOD_BUFFERED, FILE_ANY_ACCESS)
#define ONYX_MAX_REGS_PER_IO 1024

typedef struct _ONYX_READ_REQUEST { unsigned long long Address; unsigned long Count; } ONYX_READ_REQUEST;
typedef struct _ONYX_WRITE_REQUEST { unsigned long long Address; unsigned long Value; } ONYX_WRITE_REQUEST;
typedef struct _ONYX_INFO { unsigned long Version; unsigned long long WindowStart; unsigned long long WindowEnd; unsigned long MaxRegsPerIo; } ONYX_INFO;

static int parse_hex(const char *s, unsigned long long *v)
{
    char *end = NULL;
    *v = _strtoui64(s, &end, 0);
    return end != s && *end == '\0';
}

int main(int argc, char **argv)
{
    HANDLE h;
    DWORD bytes = 0;
    int rc = 1;

    if (argc < 2) {
        fprintf(stderr, "usage: gpuprobe info | rd <hexaddr> [count] | wr <hexaddr> <hexvalue>\n");
        return 2;
    }
    h = CreateFileA("\\\\.\\OnyxGpuProbe", GENERIC_READ | GENERIC_WRITE, 0, NULL, OPEN_EXISTING, 0, NULL);
    if (h == INVALID_HANDLE_VALUE) {
        fprintf(stderr, "CreateFile failed: %lu\n", GetLastError());
        return 1;
    }

    if (_stricmp(argv[1], "info") == 0) {
        ONYX_INFO info;
        if (!DeviceIoControl(h, ONYX_IOCTL_INFO, NULL, 0, &info, sizeof(info), &bytes, NULL)) {
            fprintf(stderr, "IOCTL_INFO failed: %lu\n", GetLastError());
        } else {
            printf("driver_version=%lu window=0x%llx-0x%llx max_regs_per_io=%lu\n",
                   info.Version, info.WindowStart, info.WindowEnd, info.MaxRegsPerIo);
            rc = 0;
        }
    } else if (_stricmp(argv[1], "rd") == 0 && argc >= 3) {
        unsigned long long addr, count = 1;
        unsigned long regs[1024];
        ONYX_READ_REQUEST req;
        unsigned long i;
        if (!parse_hex(argv[2], &addr) || (argc >= 4 && (!parse_hex(argv[3], &count) || count == 0 || count > ONYX_MAX_REGS_PER_IO))) {
            fprintf(stderr, "bad address or count\n");
        } else {
            memset(regs, 0, sizeof(regs));
            req.Address = addr; req.Count = (unsigned long)count;
            memcpy(regs, &req, sizeof(req));
            if (!DeviceIoControl(h, ONYX_IOCTL_READ, regs, sizeof(req), regs, (DWORD)(count * sizeof(unsigned long)), &bytes, NULL)) {
                fprintf(stderr, "IOCTL_READ 0x%llx x%llu failed: %lu\n", addr, count, GetLastError());
            } else {
                for (i = 0; i < count; i++)
                    printf("0x%08llx = 0x%08lx\n", addr + (4ULL * i), regs[i]);
                rc = 0;
            }
        }
    } else if (_stricmp(argv[1], "wr") == 0 && argc >= 4) {
        unsigned long long addr, value;
        ONYX_WRITE_REQUEST req;
        if (!parse_hex(argv[2], &addr) || !parse_hex(argv[3], &value) || value > 0xFFFFFFFFULL) {
            fprintf(stderr, "bad address or value\n");
        } else {
            req.Address = addr; req.Value = (unsigned long)value;
            if (!DeviceIoControl(h, ONYX_IOCTL_WRITE, &req, sizeof(req), NULL, 0, &bytes, NULL)) {
                fprintf(stderr, "IOCTL_WRITE 0x%llx=0x%08llx failed: %lu\n", addr, value, GetLastError());
            } else {
                printf("wrote 0x%08llx = 0x%08llx\n", addr, value);
                rc = 0;
            }
        }
    } else {
        fprintf(stderr, "bad arguments\n");
    }

    CloseHandle(h);
    return rc;
}
