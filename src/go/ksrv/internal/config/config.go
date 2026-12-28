// Package config loads the optional ksrv config file.
package config

import (
	"fmt"
	"os"
	"path/filepath"

	"github.com/spf13/viper"
)

// names are the config file names looked for, in order of precedence.
var names = []string{
	".ksrv.yml", ".ksrv.yaml",
	"ksrv.yml", "ksrv.yaml",
}

// Config holds the settings read from the config file. Add a field with a
// mapstructure tag for each key, and its default in setDefaults.
type Config struct {
	// Greeting is the message printed by the example hello command.
	Greeting string `mapstructure:"greeting"`
}

func setDefaults(v *viper.Viper) {
	v.SetDefault("greeting", "hello")
}

// Load reads the config file from the current directory or, failing that,
// the repository root. No config file is not an error: the defaults apply.
func Load() (Config, error) {
	v := viper.New()
	setDefaults(v)

	dirs := []string{"."}
	if root := repoRoot(); root != "" {
		dirs = append(dirs, root)
	}
	if path := find(dirs...); path != "" {
		v.SetConfigFile(path)
		v.SetConfigType("yaml")
		if err := v.ReadInConfig(); err != nil {
			return Config{}, fmt.Errorf("read config %s: %w", path, err)
		}
	}

	var c Config
	if err := v.Unmarshal(&c); err != nil {
		return Config{}, fmt.Errorf("parse config %s: %w", v.ConfigFileUsed(), err)
	}
	return c, nil
}

// find returns the first config file found in dirs, or "" if none.
// Directories are searched in order, and only the first file found is used.
func find(dirs ...string) string {
	for _, dir := range dirs {
		for _, name := range names {
			p := filepath.Join(dir, name)
			if info, err := os.Stat(p); err == nil && !info.IsDir() {
				return p
			}
		}
	}
	return ""
}

// repoRoot returns the nearest parent directory holding a .git entry, or ""
// when the current directory is not inside a Git repository.
func repoRoot() string {
	dir, err := os.Getwd()
	if err != nil {
		return ""
	}
	for {
		if _, err := os.Stat(filepath.Join(dir, ".git")); err == nil {
			return dir
		}
		parent := filepath.Dir(dir)
		if parent == dir {
			return ""
		}
		dir = parent
	}
}
