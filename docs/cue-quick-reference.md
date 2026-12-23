# CUE quick reference

The language, how files become values, the CLI, and how to lay a
configuration out across directories. Every behaviour here was run on
cue v0.18.0 unless marked _(docs)_, which means it comes from
cuelang.org or `cue help` and was not run.

## Contents

- [The model](#the-model)
- [Values](#values)
- [Fields](#fields)
- [Closedness](#closedness)
- [References and scope](#references-and-scope)
- [Comprehensions](#comprehensions)
- [Builtins and standard library](#builtins-and-standard-library)
- [Modules, packages, instances](#modules-packages-instances)
- [CLI inputs](#cli-inputs)
- [CLI commands](#cli-commands)
- [Data files, tags, embedding](#data-files-tags-embedding)
- [Workflow commands (`cue cmd`)](#workflow-commands-cue-cmd)
- [Common errors](#common-errors)
- [Layout across directories](#layout-across-directories)
  - [Reading another leaf](#reading-another-leaf)
  - [What the merge can see](#what-the-merge-can-see)
  - [Other layouts](#other-layouts)
- [Sources](#sources)

## The model

- **Types are values.** `int`, `>=1`, `"a" | "b"` and `5` are all
  values in one hierarchy, from `_` (anything) down to `_|_` (error).
  Schema, constraint and data are written the same way.
- **`&` unifies:** both sides must hold. `int & 5` is `5`;
  `{a: 1} & {b: 2}` is `{a: 1, b: 2}`; `1 & 2` is an error.
- **Order never matters.** A field can be declared many times, in any
  order, in any file of the package; all declarations are unified.
- **Nothing overrides.** Two different concrete values for one field
  conflict. A default (`*`) is the only value that yields.
- **Concrete vs incomplete.** `a: int` is valid but incomplete. Data
  formats need concrete values, so `export` fails on it and `eval`
  prints it.

## Values

| Kind        | Examples                                              |
| ----------- | ----------------------------------------------------- |
| Basic types | `null` `bool` `int` `float` `number` `string` `bytes` |
| Sized ints  | `uint` `int8` `uint8` … `int64` (bounds on `int`)     |
| Bounds      | `>=1 & <10`, `!=""`, `=~"^[a-z]+$"`, `!~"^x"`         |
| Enum        | `"tcp" \| "udp"`                                      |
| Default     | `*"tcp" \| "udp"`, `int \| *8080`                     |
| Struct      | `{a: 1, b: "x"}` (open: more fields can be added)     |
| List        | `[1, 2]` (closed), `[...int]`, `[1, 2, ...]`          |

- **Lists do not merge.** `[1] & [2]` conflicts; `[1, 2] & [1, 2, 3]`
  is a length error. Join with `list.Concat([a, b])`; `+` on lists is
  rejected.
- **Strings:** `"\(expr)"` interpolates numbers, bools and strings.
  `"""` starts a multi-line string, `#"..."#` is raw (interpolate with
  `\#(x)`), `'...'` is bytes.

## Fields

| Syntax                  | Kind       | In output | Notes                                         |
| ----------------------- | ---------- | --------- | --------------------------------------------- |
| `a: v`                  | regular    | yes       |                                               |
| `a?: v`                 | optional   | if set    | constrains the field only when present        |
| `a!: v`                 | required   | must be   | `field is required but not present` otherwise |
| `#A: v`                 | definition | no        | a schema; closed, see below                   |
| `_a: v`                 | hidden     | no        | private to its package                        |
| `[string]: v`           | pattern    | n/a       | applies `v` to every matching field           |
| `(k): v`, `"x-\(k)": v` | dynamic    | yes       | label computed from an expression             |
| `"a-b": v`              | string     | yes       | read as `s."a-b"`, not by bare name           |
| `a: b: c: 1`            | shorthand  | yes       | same as `a: {b: {c: 1}}`                      |

## Closedness

- **Regular structs are open; definitions are closed**, recursively. A
  field the definition does not declare is `field not allowed`.
- **`...` inside a struct opens it.** `#A: {a: int, ...}` accepts extra
  fields. `close({...})` closes a regular struct.
- **Embedding does not open a definition (v0.18).** `{#A, b: 1}` and
  `#A & {b: 1}` both fail. Use the postfix form to extend:
  `#B: {#A..., b: int}`. `#B` itself is still closed.

## References and scope

- **A bare name resolves to the nearest enclosing field of that name.**
  Top-level fields are visible in every file of the same package.
- **`let x = expr`** names a value without creating a field. It is
  scoped to its block (or file at top level), and an unused one is an
  error.
- **`let S = self`** names the enclosing struct, for reaching an outer
  field that an inner one shadows.
- **Aliases are postfix:** `a~X: {...}` names the field's value;
  `[_]~(K,_): {name: K}` gives the key of each matched field. The old
  `X=a:` form is rejected at language version v0.18.0.
- **A field named like an import shadows it.** `json: json.Marshal(x)`
  leaves the import unused, which is an error.
- **Presence test:** `x != _|_` is true when `x` exists. It is safe on
  optional fields.
- **Reference cycles are allowed when they resolve.**
  `x: y + 1, y: 5` works; `a: b, b: a` is incomplete.

## Comprehensions

```cue
nums: [1, 2, 3, 4]
big:  [for x in nums if x > 1 {x * 2}]             // [4, 6, 8]
byN:  {for i, x in nums if x < 3 {"n\(x)": i}}     // {n1: 0, n2: 1}
sq:   [for x in nums let y = x * x if y > 4 {y}]   // [9, 16]
opt:  {if enabled {on: 1}}                         // field only when true
```

`for k, v in struct` iterates regular fields only. `else` and `try`
need `@experiment(try)` at the top of the file.

## Builtins and standard library

- **Builtins (no import):** `len`, `close`, `and([...])`, `or([...])`,
  `div` `mod` `quo` `rem`, `error("msg")`, `matchN(n, [schemas])`,
  `matchIf(cond, then, else)`.
- **Validators:** a function that returns a bool can be used as a
  constraint with its first argument left out:
  `strings.MinRunes(3)`, `list.UniqueItems()`, `struct.MaxFields(1)`,
  `net.IPv4`, `net.IPCIDR`, `time.Duration`.
- **Standard packages** (imported by short path, no module needed):
  `strings` `strconv` `regexp` `list` `struct` `math` `math/bits` `net`
  `path` `time` `uuid` `html` `text/template` `text/tabwriter`
  `crypto/md5` `crypto/sha256`
  `encoding/json` `encoding/yaml` `encoding/toml` `encoding/base64`
  `encoding/hex` `encoding/csv`.
- **Marshalling** returns a string: `yaml.Marshal(v)`,
  `yaml.MarshalStream([a, b])`, `json.Marshal(v)`, `toml.Marshal(v)`.

## Modules, packages, instances

```
module    the tree under the directory that holds cue.mod/
package   every file in the module with the same `package` line
instance  one directory's files of a package + those in its parents
value     an instance evaluated; what eval/export/vet/cmd work on
```

- **Module.** Created with `cue mod init <module path>`. Needed to
  import anything that is not a standard package.
  `cue.mod/module.cue` holds `module`, `language: version` and `deps`.
- **Package.** A directory can hold more than one (`./dir:name` picks).
  A file with no `package` line belongs to none: it cannot be imported,
  is skipped when its directory is loaded, and does not share top-level
  names with other files.
- **Instance.** Parent directories are included automatically and
  siblings and children never are. The docs assign roles: module root
  holds schema, middle directories hold policy, leaves hold data.
- **Import path:** `<module path>/<dir from module root>[:<package>]`.
  The `:<package>` part is the package name, needed when it differs
  from the last path element. A wrong one fails with
  `no files in package directory with package name "..."` and stops
  every command over the tree. An import yields that directory's
  instance, parents included.
- **Import rules:** unused imports, import cycles and relative or
  wildcard paths (`import "./..."`) are errors. Rename with `x "path"`.
- **Dependencies** are listed under `deps` and fetched from an OCI
  registry, the Central Registry (`registry.cue.works`) unless
  `CUE_REGISTRY` says otherwise, into `CUE_CACHE_DIR`. `cue mod tidy`
  adds and removes them. Versions are chosen by minimal version
  selection, with no lock file _(docs)_. `cue mod get path@v1.2.3`
  changes one _(docs)_. `cue.mod/local-module.cue` can point a
  dependency at a local directory with `replaceWith` _(docs)_.

## CLI inputs

Two rules: a path must start with `.` or `..` to mean a directory, and
three dots (`...`) is a wildcard for "this directory and everything
under it". Run `cue` from the module root or below it.

| Input                    | Loads                                                          |
| ------------------------ | -------------------------------------------------------------- |
| (none), `.`, `./`        | the package in the current directory                           |
| `./dir`                  | that directory's instance                                      |
| `..`                     | the parent directory (two dots, not a wildcard)                |
| `./..`                   | rejected: `non-canonical import path ... should be ".."`       |
| `./...`, `./dir/...`     | every directory with `.cue` files at or below it               |
| `dir/...`, `dir/sub`     | fails: read as an external or standard-library package path    |
| `./dir:name`             | the named package in that directory                            |
| `example.com/m/dir:name` | a package by import path                                       |
| `a.cue b.cue`            | exactly those files, unified; parent directories are not added |
| `data.yaml`              | a data file, unified at the root with the CUE                  |
| `-`, `json: -`           | stdin, as CUE or with a type qualifier                         |

- **The wildcard includes the starting directory.**
- **Directories without their own `.cue` files are skipped.** Named
  directly, one fails with `matched no packages`.
- **A path can't leave the module** (`dir outside of root`).

## CLI commands

| Command              | Does                                                                        |
| -------------------- | --------------------------------------------------------------------------- |
| `cue eval`           | evaluate and print as CUE; incomplete values are fine                       |
| `cue export`         | emit data (`json` default, `yaml`, `toml`, `text`, `cue`); must be concrete |
| `cue vet`            | validate; silent on success                                                 |
| `cue def`            | print the schema view, references and defaults kept                         |
| `cue fmt`            | rewrite files in standard format (`--check`, `--diff`)                      |
| `cue import`         | convert JSON, YAML, TOML and others to CUE                                  |
| `cue trim`           | delete fields a constraint already implies                                  |
| `cue cmd <name>`     | run a workflow command from a `_tool.cue` file                              |
| `cue mod …`          | `init`, `tidy`, `edit`, `resolve`; `get`, `publish`, `upgrade` _(docs)_     |
| `cue fix`            | rewrite files to newer syntax _(docs)_                                      |
| `cue get go`         | generate CUE from Go types _(docs)_                                         |
| `cue exp gengotypes` | generate Go types from CUE _(docs)_                                         |

Loading is the same for every command. What differs is what happens
when the input expands to more than one instance (`./...`):

| Command      | With several instances                                |
| ------------ | ----------------------------------------------------- |
| `cue vet`    | checks each one separately                            |
| `cue export` | prints one document per instance                      |
| `cue eval`   | prints one result per instance, separated by `// ---` |
| `cue cmd`    | unifies them into one value and runs the command once |

- **The merged value only exists inside `cue cmd`.** Under `vet`,
  `export` and `eval` each directory sees its own files, its parents'
  and whatever it imports.
- **The merge is the least settled part of the CLI.** The open "cmd v2"
  issue ([cue-lang/cue#1325][cmdv2]) says which interpretation
  `cue cmd ./...` takes is unclear.
- **`cue vet` and incompleteness:** by default it reports
  `some instances are incomplete`. `-c` shows which fields;
  `-c=false` allows them.
- **One output per `export` call.** There is no output-directory flag.
  Writing many files takes `cue cmd` with `tool/file`.

| Flag           | Effect                                                                 |
| -------------- | ---------------------------------------------------------------------- |
| `-e <expr>`    | evaluate this expression instead of the root; repeatable               |
| `--out <fmt>`  | output format                                                          |
| `-o <file>`    | write to a file, format from extension or `yaml:name`; `-f` overwrites |
| `-t key=value` | set a `@tag` field, or enable an `@if` file with `-t name`             |
| `-T`           | fill `@tag(x,var=...)` from the system                                 |
| `-d '#Def'`    | check data files against this definition                               |
| `-l <path>`    | place each data value under this path (`-l 'kind' -l name`)            |
| `--list`       | combine a multi-document file into a list                              |
| `-p <name>`    | package name for `import` output                                       |
| `-a`           | (`eval`) also show hidden and optional fields                          |
| `-C <dir>`     | run as if started in that directory                                    |

`-e` takes any expression and can call standard packages without an
import (`yaml.Marshal(...)`, `toml.Marshal(...)`, `json.Indent(...)`).

## Data files, tags, embedding

- **Validate data:** `cue vet -c schema.cue data.yaml -d '#Schema'`.
  Without `-d`, data is unified with the root of the CUE.
- **Multi-document YAML** unifies into one value and conflicts unless
  `--list` or `-l` is given.
- **Tags:** `env: *"dev" | "prod" @tag(env,short=prod)` is set with
  `-t env=prod` or `-t prod`. `type=int` converts the value.
  `var=username|os|cwd|now|hostname` is filled by `-T`.
- **Conditional files:** `@if(prod)` or `@if(!prod)` above the package
  line includes the file only with (or without) `-t prod`. `@ignore()`
  excludes it always.
- **Embedding files:** `@extern(embed)` above the package line, then
  `a: _ @embed(file=x.json)` or `b: _ @embed(glob=data/*.json)`. A glob
  yields one field per file. Add `type=text` to read a file as a
  string. CUE files, `**`, and paths outside the module are not
  supported.

## Workflow commands (`cue cmd`)

```cue
package app // same package as the config it reads

import (
	"encoding/yaml"
	"tool/file"
)

command: render: {
	mkdir: file.MkdirAll & {path: "out"}
	write: file.Create & {
		$after:   mkdir
		filename: "out/app.yaml"
		contents: yaml.Marshal(svc) // svc comes from the package
	}
}
```

- **Tool files** end in `_tool.cue` and are read by `cue cmd` only;
  `command` is "not found" under `eval`, `export` and `vet`. They join
  a package by its name, from the package's directory or a parent.
- **Tasks** are the fields under `command: <name>:`. A task that reads
  another task's output runs after it; `$after` orders tasks that share
  no data.
- **Task packages:** `tool/file` (`Read` `Create` `Append` `Glob`
  `MkdirAll` `RemoveAll`), `tool/exec` (`Run`, set `stdout: string` to
  capture), `tool/cli` (`Print` `Ask`), `tool/os` (`Getenv`),
  `tool/http` (`Get` `Post` `Do`; requests not run).
- **Running:** `cue cmd render ./app/prod`. `cue help cmd`, run in the
  package's directory, lists the commands. Relative paths are relative
  to where `cue` runs.
- **A tool file cannot choose its own inputs.** Which directories load
  is decided by the command-line arguments, so the argument belongs in
  the task runner.
- **Under the merge, a top-level hidden field is not visible to the
  tool file** (`reference not found`). Hidden fields nested inside a
  struct are fine.

## Common errors

| Message                             | Usual cause                                                             |
| ----------------------------------- | ----------------------------------------------------------------------- |
| `conflicting values 2 and 1`        | two declarations disagree; nothing overrides                            |
| `field not allowed`                 | extra field on a definition; open it with `...`                         |
| `incomplete value string`           | a regular field is not concrete at export                               |
| `field is required but not present` | an `a!:` field was never set                                            |
| `reference "x" not found`           | name is in another package, a package-less file, or a file-scoped `let` |
| `undefined field: x`                | the path is wrong, or `x` lives in a directory this instance can't see  |
| `imported and not used`             | unused import, or a field shadowing the import's name                   |
| `found packages "a" and "b"`        | two packages in one directory; use `./dir:name`                         |
| `matched no packages`               | directory has no `.cue` files of its own                                |
| `no files … with package name "x"`  | wrong `:name` on an import                                              |
| `cannot use value … as string`      | `--out text` on a non-string                                            |

## Layout across directories

The layout the CUE docs describe is one package name through the
directory tree: shared constraints in parent directories, one keyed
entry per leaf, the tool file at the root of the package, and `cue cmd`
merging the leaves.

```
cue.mod/module.cue        module: "example.com/m"
render_tool.cue           package cfg   command: render: {...}
services/
  base.cue                package cfg   services: [string]: #Service
  web/api/svc.cue         package cfg   services: api: {...}
  data/db/svc.cue         package cfg   services: db: {...}
```

```sh
cue vet -c ./services/...                                   # each leaf on its own
cue export ./services/web/api -e services.api --out yaml    # one leaf
cue export ./services/... -e '[for k, _ in services {k}]'   # one list per directory
cue cmd render ./services/...                               # all leaves, merged
cue cmd render ./services/web/api                           # one leaf
```

- **Key every leaf by name** (`services: api: {...}`). Under the merge
  all leaves unify at the root, so an unkeyed top-level field
  (`port: 8080`) conflicts between leaves.
- **A parent file constrains every leaf below it** with no import, as
  `services: [string]: #Service` in `base.cue` does.
- **A tool file at the package root joins every instance.**
- **`./services/...` includes `services/` itself**, an instance with no
  entries.

### Reading another leaf

```cue
import db "example.com/m/services/data/db:cfg"

services: api: dbPort: db.services.db.port
```

- **An import is required.** A bare `services.db.port` fails with
  `undefined field: db` under `vet`, `export` and the `cue cmd` merge
  alike, because each instance is evaluated on its own.
- **Two leaves that read each other have to become one leaf**, because
  import cycles are not allowed.

### What the merge can see

`cue cmd` evaluates each instance separately, unifies the results, and
runs the tool file against that merged value.

- **In the tool file, `services` is the full set.** `len(services)`
  there counts every leaf.
- **In any other file, an expression sees only its own instance**, and
  the per-instance results are then unified. A struct keyed by
  something unique merges; a count or a list conflicts
  (`conflicting values 1 and 0`, `incompatible list lengths`).
- **A rule across leaves is therefore a keyed struct** that the command
  reads:

  ```cue
  // base.cue: two leaves on the same port conflict when merged
  byPort: {for name, s in services {"\(s.port)": name}}
  ```

  With a clash, `cue cmd` fails with
  `conflicting values "api" and "db"`. It has to be a regular field,
  and a rule the command never reads is not evaluated.

- **`cue vet ./...` passes the same clash**, because each directory
  sees only its own leaf.

### Other layouts

- **One package per directory** (`package api`, fields at the top
  level). `./services/...` still lists every directory, but a tool file
  joins a package only by name, so it has to be a package-less file
  passed explicitly, once per directory:
  `for d in services/*/*/; do cue cmd render "./$d" ./render_tool.cue; done`.
  There is no merged value, so no rules across leaves.
- **One package, loaded as a file list**
  (`cue export $(find services -name '*.cue')`). All files unify into
  one value, so leaves read each other with no import and rules work
  everywhere. Directory arguments (`./...`, `./services/web/api`) stop
  working, so every command has to go through the file list.

## Sources

- `cue help` and its topics: `inputs`, `flags`, `filetypes`,
  `injection`, `embed`, `commands`, `cmd`, `modules`, `registryconfig`,
  `environment`, `experiments`
- [Language specification](https://cuelang.org/docs/reference/spec/)
- [Modules reference](https://cuelang.org/docs/reference/modules/)
- [Modules, Packages, and Instances][mpi], "File Organization"
- [The Logic of CUE](https://cuelang.org/docs/concept/the-logic-of-cue/)
- [Kubernetes tutorial][k8s] (the one-package-down-the-tree layout)

The online specification still shows the prefix alias form (`X=`);
v0.18.0 rejects it.

[cmdv2]: https://github.com/cue-lang/cue/issues/1325
[mpi]: https://cuelang.org/docs/concept/modules-packages-instances/
[k8s]: https://github.com/cue-labs/cue-by-example/tree/main/003_kubernetes_tutorial
