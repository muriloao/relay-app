//go:build darwin

package autostart

import (
	"encoding/xml"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

const launchAgentLabel = "com.relay.agent"

func installBaseDir() (string, error) { return os.UserConfigDir() }

func replaceFile(source, destination string) error {
	return os.Rename(source, destination)
}

func installPlatform(executable string, arguments []string) error {
	plistPath, logPath, err := launchAgentPaths()
	if err != nil {
		return err
	}
	if err := os.MkdirAll(filepath.Dir(plistPath), 0755); err != nil {
		return fmt.Errorf("criar LaunchAgents: %w", err)
	}
	if err := os.MkdirAll(filepath.Dir(logPath), 0755); err != nil {
		return fmt.Errorf("criar diretório de logs: %w", err)
	}
	plist := launchAgentPlist(executable, arguments, logPath)
	temporary := plistPath + ".tmp"
	if err := os.WriteFile(temporary, []byte(plist), 0644); err != nil {
		return fmt.Errorf("gravar configuração do LaunchAgent: %w", err)
	}
	if err := os.Rename(temporary, plistPath); err != nil {
		_ = os.Remove(temporary)
		return fmt.Errorf("instalar LaunchAgent: %w", err)
	}
	domain := launchDomain()
	_ = exec.Command("launchctl", "bootout", domain, plistPath).Run()
	if output, err := exec.Command("launchctl", "enable", domain+"/"+launchAgentLabel).CombinedOutput(); err != nil {
		return commandError("habilitar LaunchAgent", output, err)
	}
	if output, err := exec.Command("launchctl", "bootstrap", domain, plistPath).CombinedOutput(); err != nil {
		return commandError("carregar LaunchAgent", output, err)
	}
	return nil
}

func uninstallPlatform() error {
	plistPath, _, err := launchAgentPaths()
	if err != nil {
		return err
	}
	state, err := statusPlatform()
	if err != nil {
		return err
	}
	if !state.Installed {
		return nil
	}
	if state.Active {
		if output, err := exec.Command("launchctl", "bootout", launchDomain(), plistPath).CombinedOutput(); err != nil {
			return commandError("descarregar LaunchAgent", output, err)
		}
	}
	if err := os.Remove(plistPath); err != nil && !os.IsNotExist(err) {
		return fmt.Errorf("remover configuração do LaunchAgent: %w", err)
	}
	return nil
}

func statusPlatform() (State, error) {
	plistPath, _, err := launchAgentPaths()
	if err != nil {
		return State{}, err
	}
	state := State{Manager: "launchd (LaunchAgent)"}
	if _, err := os.Stat(plistPath); err != nil {
		if os.IsNotExist(err) {
			return state, nil
		}
		return State{}, err
	}
	state.Installed = true
	state.Executable = installedExecutablePath()
	output, err := exec.Command("launchctl", "print", launchDomain()+"/"+launchAgentLabel).CombinedOutput()
	state.Active = err == nil && strings.Contains(string(output), launchAgentLabel)
	return state, nil
}

func launchAgentPaths() (plistPath, logPath string, err error) {
	base, err := os.UserHomeDir()
	if err != nil {
		return "", "", err
	}
	return filepath.Join(base, "Library", "LaunchAgents", launchAgentLabel+".plist"),
		filepath.Join(base, "Library", "Logs", "Relay", "agent.log"), nil
}

func installedExecutablePath() string {
	base, err := installBaseDir()
	if err != nil {
		return ""
	}
	return filepath.Join(base, "Relay", "bin", executableName)
}

func launchDomain() string { return fmt.Sprintf("gui/%d", os.Getuid()) }

func launchAgentPlist(executable string, arguments []string, logPath string) string {
	programArguments := append([]string{executable}, arguments...)
	var args strings.Builder
	for _, argument := range programArguments {
		fmt.Fprintf(&args, "\t\t<string>%s</string>\n", xmlEscape(argument))
	}
	return `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key><string>` + launchAgentLabel + `</string>
	<key>ProgramArguments</key>
	<array>
` + args.String() + `	</array>
	<key>RunAtLoad</key><true/>
	<key>KeepAlive</key><true/>
	<key>ProcessType</key><string>Background</string>
	<key>ThrottleInterval</key><integer>10</integer>
	<key>StandardOutPath</key><string>` + xmlEscape(logPath) + `</string>
	<key>StandardErrorPath</key><string>` + xmlEscape(logPath) + `</string>
</dict>
</plist>
`
}

func xmlEscape(value string) string {
	var output strings.Builder
	_ = xml.EscapeText(&output, []byte(value))
	return output.String()
}

func commandError(operation string, output []byte, err error) error {
	if message := strings.TrimSpace(string(output)); message != "" {
		return fmt.Errorf("%s: %s", operation, message)
	}
	return fmt.Errorf("%s: %w", operation, err)
}
