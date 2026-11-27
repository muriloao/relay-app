//go:build windows

package platform

import (
	"context"
	"fmt"
	"syscall"
	"unsafe"
)

var getSystemPowerStatus = syscall.NewLazyDLL("kernel32.dll").NewProc("GetSystemPowerStatus")

type windowsPowerStatus struct {
	ACLineStatus        byte
	BatteryFlag         byte
	BatteryLifePercent  byte
	SystemStatusFlag    byte
	BatteryLifeTime     uint32
	BatteryFullLifeTime uint32
}

func readBatteryInfo(ctx context.Context) (*BatteryInfo, error) {
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	var status windowsPowerStatus
	ok, _, callErr := getSystemPowerStatus.Call(uintptr(unsafe.Pointer(&status)))
	if ok == 0 {
		return nil, fmt.Errorf("consultar estado da bateria: %w", callErr)
	}
	const (
		batteryUnknown  = byte(0xFF)
		batteryAbsent   = byte(0x80)
		batteryCharging = byte(0x08)
	)
	if status.BatteryFlag&batteryAbsent != 0 || status.BatteryLifePercent == batteryUnknown {
		return nil, nil
	}
	powerSource := "Bateria"
	if status.ACLineStatus == 1 {
		powerSource = "Energia externa"
	}
	return &BatteryInfo{
		Percent:     int(status.BatteryLifePercent),
		Charging:    status.BatteryFlag&batteryCharging != 0,
		PowerSource: powerSource,
	}, nil
}
