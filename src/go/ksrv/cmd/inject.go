/*
Copyright © 2026 Brian Kenkel <brian@ktb.dev>
*/
package cmd

import (
	"fmt"
	"os"
	"os/exec"
	"syscall"

	"github.com/spf13/cobra"
	"github.com/subosito/gotenv"
)

const opCredsEnv = "/mnt/credentials/onepassword.env"

// injectCmd represents the inject command
var injectCmd = &cobra.Command{
	Use:   "inject -- command [args...]",
	Short: "Inject secrets into the environment of a command",
	// Long:  ``,
	RunE: func(cmd *cobra.Command, args []string) error {
		runInject(args)
		return nil
	},
}

func init() {
	secretsCmd.AddCommand(injectCmd)

	// Stop parsing flags at the first argument, so the command's own flags
	// reach it even without "--".
	injectCmd.Flags().SetInterspersed(false)
}

func runInject(args []string) error {
	// set -a; . "$OP_CREDS_ENV"; set +a
	if err := gotenv.OverLoad(opCredsEnv); err != nil {
		return fmt.Errorf("load 1Password credentials: %w", err)
	}

	// exec fnox exec -- "$@"
	fnox, err := exec.LookPath("fnox")
	if err != nil {
		return err
	}
	argv := append([]string{"fnox", "exec", "--"}, args...)
	if err := syscall.Exec(fnox, argv, os.Environ()); err != nil {
		return fmt.Errorf("exec %s: %w", fnox, err)
	}
	return nil // unreachable: a successful exec never returns
}
