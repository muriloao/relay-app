package autostart

import (
	"fmt"
	"io"
	"os"
	"path/filepath"
	"runtime"
)

const executableName = "relay"

type State struct {
	Installed  bool
	Active     bool
	Manager    string
	Executable string
}

func Install(arguments []string) error {
	executable, err := installExecutable()
	if err != nil {
		return err
	}
	return installPlatform(executable, arguments)
}

func Uninstall() error { return uninstallPlatform() }

func Status() (State, error) { return statusPlatform() }

func installExecutable() (string, error) {
	source, err := os.Executable()
	if err != nil {
		return "", fmt.Errorf("localizar executável do agente: %w", err)
	}
	if resolved, resolveErr := filepath.EvalSymlinks(source); resolveErr == nil {
		source = resolved
	}
	base, err := installBaseDir()
	if err != nil {
		return "", err
	}
	name := executableName
	if runtime.GOOS == "windows" {
		name += ".exe"
	}
	destination := filepath.Join(base, "Relay", "bin", name)
	if sourceInfo, sourceErr := os.Stat(source); sourceErr == nil {
		if destinationInfo, destinationErr := os.Stat(destination); destinationErr == nil && os.SameFile(sourceInfo, destinationInfo) {
			return destination, nil
		}
	}
	if err := os.MkdirAll(filepath.Dir(destination), 0755); err != nil {
		return "", fmt.Errorf("criar diretório de instalação: %w", err)
	}
	input, err := os.Open(source)
	if err != nil {
		return "", fmt.Errorf("abrir executável atual: %w", err)
	}
	defer input.Close()
	temporary := destination + ".installing"
	output, err := os.OpenFile(temporary, os.O_CREATE|os.O_TRUNC|os.O_WRONLY, 0755)
	if err != nil {
		return "", fmt.Errorf("criar cópia de instalação: %w", err)
	}
	if _, err = io.Copy(output, input); err == nil {
		err = output.Sync()
	}
	closeErr := output.Close()
	if err != nil {
		_ = os.Remove(temporary)
		return "", fmt.Errorf("copiar executável para a instalação: %w", err)
	}
	if closeErr != nil {
		_ = os.Remove(temporary)
		return "", fmt.Errorf("finalizar cópia do executável: %w", closeErr)
	}
	if err := os.Chmod(temporary, 0755); err != nil {
		_ = os.Remove(temporary)
		return "", fmt.Errorf("ajustar permissões do executável: %w", err)
	}
	if err := replaceFile(temporary, destination); err != nil {
		_ = os.Remove(temporary)
		return "", fmt.Errorf("instalar executável em %s: %w", destination, err)
	}
	return destination, nil
}
