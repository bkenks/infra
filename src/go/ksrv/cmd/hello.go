/*
Copyright © 2026 Brian Kenkel <brian@ktb.dev>
*/
package cmd

import (
	"errors"
	"strings"

	"charm.land/huh/v2"
	l "charm.land/log/v2"
	"github.com/bkenks/infra/src/go/ksrv/internal/config"
	"github.com/spf13/cobra"
)

// helloCmd is an example command: it reads the config file, prompts with huh
// unless a flag already answers the question, and reports with log. Replace
// or delete it.
var helloCmd = &cobra.Command{
	Use:   "hello",
	Short: "Greet someone (example command)",
	Long: `Greet someone by name.

The greeting comes from the "greeting" key of the config file. Without
--name, ksrv asks for the name interactively.`,
	Args: cobra.NoArgs,
	RunE: func(cmd *cobra.Command, args []string) error {
		err := runHello(cmd)
		if errors.Is(err, huh.ErrUserAborted) {
			return nil
		}
		return err
	},
}

func init() {
	rootCmd.AddCommand(helloCmd)
	helloCmd.Flags().String("name", "", "who to greet, without prompting")
}

func runHello(cmd *cobra.Command) error {
	cfg, err := config.Load()
	if err != nil {
		return err
	}

	name, err := cmd.Flags().GetString("name")
	if err != nil {
		return err
	}

	if !cmd.Flags().Changed("name") {
		form := huh.NewForm(
			huh.NewGroup(
				huh.NewInput().
					Title("Who should we greet?").
					Placeholder("name").
					Validate(huh.ValidateNotEmpty()).
					Value(&name),
			),
		)
		if err := form.Run(); err != nil {
			return err
		}
	}

	l.Info(cfg.Greeting, "name", strings.TrimSpace(name))
	return nil
}
