//go:build windows

package autostart

import (
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

const scheduledTaskName = "Relay Agent"

func installBaseDir() (string, error) {
	base := os.Getenv("LOCALAPPDATA")
	if base == "" {
		return "", fmt.Errorf("a variável LOCALAPPDATA não está definida")
	}
	return base, nil
}

func replaceFile(source, destination string) error {
	if err := os.Remove(destination); err != nil && !os.IsNotExist(err) {
		return err
	}
	return os.Rename(source, destination)
}

func installPlatform(executable string, arguments []string) error {
	base := filepath.Dir(executable)
	logPath := filepath.Join(filepath.Dir(base), "logs", "agent.log")
	if err := os.MkdirAll(filepath.Dir(logPath), 0755); err != nil {
		return fmt.Errorf("criar diretório de logs: %w", err)
	}
	launcher := filepath.Join(base, "start-relay.vbs")
	if err := os.WriteFile(launcher, []byte(backgroundScript(executable, arguments, logPath)), 0600); err != nil {
		return fmt.Errorf("gravar iniciador em segundo plano: %w", err)
	}
	command := `wscript.exe //B //NoLogo "` + launcher + `"`
	create := exec.Command("schtasks.exe", "/Create", "/SC", "ONLOGON", "/TN", scheduledTaskName,
		"/TR", command, "/RL", "LIMITED", "/IT", "/DELAY", "0000:10", "/F")
	if output, err := create.CombinedOutput(); err != nil {
		return fmt.Errorf("registrar tarefa de logon do Relay: %s (%w)", strings.TrimSpace(string(output)), err)
	}
	run := exec.Command("schtasks.exe", "/Run", "/TN", scheduledTaskName)
	if output, err := run.CombinedOutput(); err != nil {
		return fmt.Errorf("iniciar tarefa do Relay: %s (%w)", strings.TrimSpace(string(output)), err)
	}
	return nil
}

func uninstallPlatform() error {
	state, err := statusPlatform()
	if err != nil || !state.Installed {
		return err
	}
	// /End is expected to fail if the task is registered but not currently running.
	_ = exec.Command("schtasks.exe", "/End", "/TN", scheduledTaskName).Run()
	delete := exec.Command("schtasks.exe", "/Delete", "/TN", scheduledTaskName, "/F")
	if output, err := delete.CombinedOutput(); err != nil {
		return fmt.Errorf("remover tarefa do Relay: %s (%w)", strings.TrimSpace(string(output)), err)
	}
	return nil
}

func statusPlatform() (State, error) {
	state := State{Manager: "Agendador de Tarefas (logon interativo)"}
	state.Executable = installedExecutablePath()
	query := exec.Command("schtasks.exe", "/Query", "/TN", scheduledTaskName)
	if err := query.Run(); err != nil {
		if _, ok := err.(*exec.ExitError); ok {
			return state, nil
		}
		return State{}, fmt.Errorf("consultar tarefa do Relay: %w", err)
	}
	state.Installed = true
	state.Active = true
	return state, nil
}

func installedExecutablePath() string {
	base, err := installBaseDir()
	if err != nil {
		return ""
	}
	return filepath.Join(base, "Relay", "bin", executableName+".exe")
}

func backgroundScript(executable string, arguments []string, logPath string) string {
	command := `Chr(34) & "` + vbsEscape(executable) + `" & Chr(34)`
	for _, argument := range arguments {
		command += ` & " " & Chr(34) & "` + vbsEscape(argument) + `" & Chr(34)`
	}
	return "Set relayShell = CreateObject(\"WScript.Shell\")\r\n" +
		"Set relayEnvironment = relayShell.Environment(\"PROCESS\")\r\n" +
		"relayEnvironment(\"RELAY_LOG_FILE\") = \"" + vbsEscape(logPath) + "\"\r\n" +
		"relayShell.CurrentDirectory = \"" + vbsEscape(filepath.Dir(executable)) + "\"\r\n" +
		"relayCommand = " + command + "\r\n" +
		"WScript.Quit relayShell.Run(relayCommand, 0, True)\r\n"
}

func vbsEscape(value string) string { return strings.ReplaceAll(value, `"`, `""`) }
