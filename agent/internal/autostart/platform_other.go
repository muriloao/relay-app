//go:build !windows && !darwin

package autostart

import "fmt"

func installBaseDir() (string, error) {
	return "", fmt.Errorf("autostart disponível apenas no Windows e macOS")
}
func replaceFile(string, string) error {
	return fmt.Errorf("autostart disponível apenas no Windows e macOS")
}
func installPlatform(string, []string) error {
	return fmt.Errorf("autostart disponível apenas no Windows e macOS")
}
func uninstallPlatform() error { return fmt.Errorf("autostart disponível apenas no Windows e macOS") }
func statusPlatform() (State, error) {
	return State{}, fmt.Errorf("autostart disponível apenas no Windows e macOS")
}
