package main

import (
	"context"
	"flag"
	"fmt"
	"log/slog"
	"os"
	"os/signal"
	"path/filepath"
	"syscall"

	"github.com/muriloao/relay-app/internal/agent"
	"github.com/muriloao/relay-app/internal/autostart"
	"github.com/muriloao/relay-app/internal/config"
	"github.com/muriloao/relay-app/internal/pairing"
)

func main() {
	if err := configureLogFromEnvironment(); err != nil {
		fmt.Fprintln(os.Stderr, "relay:", err)
		os.Exit(1)
	}
	if err := run(os.Args[1:]); err != nil {
		fmt.Fprintln(os.Stderr, "relay:", err)
		os.Exit(1)
	}
}

func run(args []string) error {
	if len(args) == 0 {
		return usage()
	}
	switch args[0] {
	case "serve":
		fs := flag.NewFlagSet("serve", flag.ContinueOnError)
		configPath := fs.String("config", "", "caminho para arquivo JSON de configuração")
		if err := fs.Parse(args[1:]); err != nil {
			return err
		}
		cfg, err := config.Load(*configPath)
		if err != nil {
			return err
		}
		ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
		defer stop()
		return agent.New(cfg, slog.Default()).Run(ctx)
	case "install":
		fs := flag.NewFlagSet("install", flag.ContinueOnError)
		configPath := fs.String("config", "", "caminho para arquivo JSON de configuração")
		if err := fs.Parse(args[1:]); err != nil {
			return err
		}
		serveArgs := []string{"serve"}
		if *configPath != "" {
			absolutePath, err := filepath.Abs(*configPath)
			if err != nil {
				return fmt.Errorf("resolver caminho da configuração: %w", err)
			}
			serveArgs = append(serveArgs, "-config", absolutePath)
		}
		if _, err := config.Load(*configPath); err != nil {
			return fmt.Errorf("validar configuração do agente: %w", err)
		}
		if err := autostart.Install(serveArgs); err != nil {
			return err
		}
		fmt.Println("Autostart instalado; o agente foi iniciado na sessão atual.")
		return nil
	case "uninstall":
		if len(args) > 1 {
			return usage()
		}
		if err := autostart.Uninstall(); err != nil {
			return err
		}
		fmt.Println("Autostart removido. Executável, configuração e logs foram mantidos.")
		return nil
	case "pair", "status":
		fs := flag.NewFlagSet(args[0], flag.ContinueOnError)
		address := fs.String("address", "127.0.0.1:8765", "endereço local do daemon")
		if err := fs.Parse(args[1:]); err != nil {
			return err
		}
		if args[0] == "status" {
			state, err := autostart.Status()
			if err != nil {
				return err
			}
			if state.Installed {
				fmt.Printf("Autostart: instalado (%s)\nExecutável: %s\n", state.Manager, state.Executable)
				if !state.Active {
					fmt.Println("Estado do autostart: registrado, mas não carregado")
				}
			} else {
				fmt.Printf("Autostart: não instalado (%s)\n", state.Manager)
			}
			fmt.Println("Daemon:")
			return pairing.Status(*address)
		}
		return pairing.ShowQR(*address)
	default:
		return usage()
	}
}

func usage() error {
	return fmt.Errorf("uso: relay <serve|install|uninstall|status|pair> [opções]")
}

func configureLogFromEnvironment() error {
	path := os.Getenv("RELAY_LOG_FILE")
	if path == "" {
		return nil
	}
	if err := os.MkdirAll(filepath.Dir(path), 0755); err != nil {
		return fmt.Errorf("criar diretório de logs: %w", err)
	}
	file, err := os.OpenFile(path, os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0600)
	if err != nil {
		return fmt.Errorf("abrir arquivo de logs: %w", err)
	}
	os.Stderr = file
	slog.SetDefault(slog.New(slog.NewTextHandler(file, nil)))
	return nil
}
