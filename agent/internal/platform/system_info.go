package platform

import (
	"context"
	"fmt"
	"path/filepath"
	"runtime"
	"strings"
	"time"

	"github.com/shirou/gopsutil/v4/cpu"
	"github.com/shirou/gopsutil/v4/disk"
	"github.com/shirou/gopsutil/v4/host"
	"github.com/shirou/gopsutil/v4/mem"
	"github.com/shirou/gopsutil/v4/sensors"
)

func (n *Native) SystemInfo(ctx context.Context) (SystemInfo, error) {
	if err := ctx.Err(); err != nil {
		return SystemInfo{}, err
	}
	info := SystemInfo{
		CapturedAt:   time.Now().UTC(),
		Status:       "ok",
		OS:           operatingSystemName(runtime.GOOS),
		Architecture: runtime.GOARCH,
	}
	fail := func(source string, err error) {
		if err != nil {
			info.Failures = append(info.Failures, MetricSourceFailure{Source: source, Message: err.Error()})
		}
	}

	hostInfo, err := host.InfoWithContext(ctx)
	if err != nil {
		fail("system", err)
	} else {
		if hostInfo.PlatformVersion != "" {
			info.OSVersion = hostInfo.PlatformVersion
		}
		if hostInfo.KernelArch != "" {
			info.Architecture = hostInfo.KernelArch
		}
		info.UptimeSeconds = hostInfo.Uptime
	}

	processors, err := cpu.InfoWithContext(ctx)
	if err != nil {
		fail("cpu", err)
	} else {
		for _, processor := range processors {
			if processor.ModelName != "" {
				info.CPUModel = strings.TrimSpace(processor.ModelName)
				break
			}
		}
	}
	if info.CPUPhysicalCores, err = cpu.CountsWithContext(ctx, false); err != nil {
		fail("cpu_cores", err)
		info.CPUPhysicalCores = 0
	}
	if info.CPULogicalCores, err = cpu.CountsWithContext(ctx, true); err != nil {
		fail("cpu_cores", err)
		info.CPULogicalCores = 0
	}

	memory, err := mem.VirtualMemoryWithContext(ctx)
	if err != nil {
		fail("memory", err)
	} else {
		info.MemoryTotalBytes = memory.Total
	}

	info.Volumes, err = collectStorageVolumes(ctx)
	if err != nil {
		fail("storage", err)
	} else if len(info.Volumes) == 0 {
		fail("storage", fmt.Errorf("nenhum volume local acessível foi encontrado"))
	}

	if readings, sensorErr := sensors.SensorsTemperatures(); sensorErr == nil {
		info.Temperature = availableTemperature(readings)
	}
	info.Battery, err = readBatteryInfo(ctx)
	if err != nil {
		fail("battery", err)
	}

	if err := ctx.Err(); err != nil {
		return SystemInfo{}, err
	}
	if len(info.Failures) > 0 {
		info.Status = "partial"
		if info.CPUModel == "" && info.MemoryTotalBytes == 0 && len(info.Volumes) == 0 && info.UptimeSeconds == 0 {
			info.Status = "error"
		}
	}
	return info, nil
}

func collectStorageVolumes(ctx context.Context) ([]StorageVolume, error) {
	if runtime.GOOS == "darwin" {
		return usageForMountpoints(ctx, []string{"/"})
	}
	partitions, err := disk.PartitionsWithContext(ctx, false)
	if err != nil {
		return nil, err
	}
	mountpoints := make([]string, 0, len(partitions))
	seen := make(map[string]struct{}, len(partitions))
	for _, partition := range partitions {
		mountpoint := strings.TrimSpace(partition.Mountpoint)
		if mountpoint == "" {
			continue
		}
		if runtime.GOOS == "windows" && filepath.VolumeName(mountpoint) == "" {
			continue
		}
		key := strings.ToLower(filepath.Clean(mountpoint))
		if _, exists := seen[key]; exists {
			continue
		}
		seen[key] = struct{}{}
		mountpoints = append(mountpoints, mountpoint)
	}
	return usageForMountpoints(ctx, mountpoints)
}

func usageForMountpoints(ctx context.Context, mountpoints []string) ([]StorageVolume, error) {
	volumes := make([]StorageVolume, 0, len(mountpoints))
	var failures []string
	for _, mountpoint := range mountpoints {
		usage, err := disk.UsageWithContext(ctx, mountpoint)
		if err != nil {
			failures = append(failures, fmt.Sprintf("%s: %v", mountpoint, err))
			continue
		}
		if usage.Total == 0 {
			continue
		}
		volumes = append(volumes, StorageVolume{
			Mountpoint:  mountpoint,
			TotalBytes:  usage.Total,
			FreeBytes:   usage.Free,
			UsedPercent: usage.UsedPercent,
		})
	}
	if len(failures) > 0 {
		return volumes, fmt.Errorf("falha ao consultar volumes: %s", strings.Join(failures, "; "))
	}
	return volumes, nil
}

func availableTemperature(readings []sensors.TemperatureStat) *TemperatureReading {
	var hottest float64
	found := false
	for _, reading := range readings {
		if reading.Temperature <= 0 || reading.Temperature > 130 {
			continue
		}
		if !found || reading.Temperature > hottest {
			hottest = reading.Temperature
			found = true
		}
	}
	if !found {
		return nil
	}
	return &TemperatureReading{Label: "Sensor do sistema", Celsius: hottest}
}

func operatingSystemName(goos string) string {
	switch goos {
	case "windows":
		return "Windows"
	case "darwin":
		return "macOS"
	default:
		return goos
	}
}
