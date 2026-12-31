/*
Copyright © 2026 Brian Kenkel <brian@ktb.dev>
*/
package cmd

import (
	"context"
	"os"
	"os/exec"
	"syscall"

	"charm.land/fang/v2"
	"github.com/spf13/cobra"
)

// version and commit are set at build time with -ldflags (see the build mise
// task). When empty, fang falls back to the module's build info, so binaries
// from "go install" still report a version.
var (
	version string
	commit  string
)

func compose(args []string) error {
	docker, err := exec.LookPath("docker")
	if err != nil {
		return err
	}
	return syscall.Exec(docker, append([]string{"docker", "compose"}, args...), os.Environ())
}

// rootCmd represents the base command when called without any subcommands
var rootCmd = &cobra.Command{
	Use:                "pose",
	DisableFlagParsing: true,
	Short:              "A small CLI tool",
	Long:               `A small CLI tool`,
	RunE: func(cmd *cobra.Command, args []string) error {
		return compose(args)
	},
}

// Execute adds all child commands to the root command and sets flags appropriately.
// This is called by main.main(). It only needs to happen once to the rootCmd.
func Execute() {
	err := fang.Execute(
		context.Background(),
		rootCmd,
		fang.WithVersion(version),
		fang.WithCommit(commit),
	)
	if err != nil {
		os.Exit(1)
	}
}
