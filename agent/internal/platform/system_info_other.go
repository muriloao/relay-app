//go:build !windows && !darwin

package platform

import "context"

func readBatteryInfo(context.Context) (*BatteryInfo, error) { return nil, nil }
