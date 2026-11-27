//go:build darwin

package platform

import (
	"context"
	"fmt"
	"os/exec"
	"strconv"
	"strings"
)

func readBatteryInfo(ctx context.Context) (*BatteryInfo, error) {
	output, err := exec.CommandContext(ctx, "/usr/bin/pmset", "-g", "batt").CombinedOutput()
	if err != nil {
		return nil, fmt.Errorf("consultar estado da bateria: %s", strings.TrimSpace(string(output)))
	}
	text := string(output)
	percent, ok := percentageFromText(text)
	if !ok {
		return nil, nil
	}
	lower := strings.ToLower(text)
	powerSource := "Bateria"
	if strings.Contains(lower, "ac power") {
		powerSource = "Energia externa"
	}
	charging := strings.Contains(lower, "charging") && !strings.Contains(lower, "discharging")
	return &BatteryInfo{Percent: percent, Charging: charging, PowerSource: powerSource}, nil
}

func percentageFromText(value string) (int, bool) {
	marker := strings.IndexByte(value, '%')
	if marker < 0 {
		return 0, false
	}
	start := marker - 1
	for start >= 0 && value[start] >= '0' && value[start] <= '9' {
		start--
	}
	if start == marker-1 {
		return 0, false
	}
	percent, err := strconv.Atoi(value[start+1 : marker])
	if err != nil || percent < 0 || percent > 100 {
		return 0, false
	}
	return percent, true
}
