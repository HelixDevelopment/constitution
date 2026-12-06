// tests/challenges/harness/main.go — evaluate a Challenges-module bank against THIS repository.
//
// Purpose
//
//	Drive the real `digital.vasic.challenges` framework (the §11.4.27 Challenges test type) with the
//	constitution hub as the SUBJECT. The bank at tests/challenges/banks/constitution-hub.bank.json
//	declares the challenges; this harness reads each challenge's target value from the repository at
//	run time and evaluates the declared assertions through the framework's real
//	pkg/assertion.DefaultEngine. Nothing here is mocked and no value is hard-coded: every `VALUE` line
//	printed is measured from the tree (tests/challenges/test_challenges.sh cross-checks a subset of
//	them with its own independent instrument, §11.4.289).
//
//	It is compiled against the pinned submodule through a throwaway module created by
//	tests/challenges/test_challenges.sh:
//	  module challengetest ; replace digital.vasic.challenges => <repo>/submodules/challenges
//	with the submodule's own go.sum copied in, so the build is offline and deterministic
//	(GOPROXY=off). It lives under tests/ and is deliberately NOT named *_test.go: it is a driver,
//	not a test binary, and the full-suite census treats it accordingly.
//
// The go.mod beside this file pins the framework by a relative `replace` to the pinned
// submodules/challenges checkout (and go.sum carries the same module hashes), so `go build` here is
// offline and reproducible: `GOPROXY=off go build -o <scratch>/harness .` (§11.4.246 hermetic).
//
// Usage
//
//	go run . --root <repo-root> --bank <bank.json>
//	go run . --validate-only <bank.json>          # real bank.ValidateFile, no repo access
//	go run . --root <repo-root> --bank <bank.json> --corrupt-target <name>
//	                                             # replace one measured value with a wrong one
//	go run . --help
//
// Outputs (machine-readable, one record per line; the shell test parses these)
//
//	BANK validate_errors=<n>
//	BANK loaded_count=<n> sources=<n>
//	BANK id=<challenge id>                    one per loaded definition
//	VALUE <target> len=<n> sha256=<hex>     one per string target
//	VALUE <target> <n>                      one per integer target
//	ASSERT pass|fail <type> <target> <message>
//	SUMMARY challenges=<n> assertions=<n> passed=<n> failed=<n>
//
// Exit
//
//	0 every assertion passed and the bank validated with zero errors
//	1 an assertion failed, the bank failed validation, or the bank/root is unusable
//	2 usage error
//
// Dependencies
//
//	digital.vasic.challenges pkg/bank + pkg/assertion (the pinned submodules/challenges checkout).
//
// Cross-references
//
//	§11.4.27(B) (Challenges test type) · §11.4.289 (no stubs as evidence) · §1.1 (paired mutation) ·
//	§11.4.201(7)(b) (control needle) · §11.4.50 (determinism).
package main

import (
	"crypto/sha256"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"

	"digital.vasic.challenges/pkg/assertion"
	"digital.vasic.challenges/pkg/bank"
)

// targetNames are every target the bank may reference. Each is derived from the repository at run
// time by measure(); a bank assertion naming a target outside this set is a hard error, so a typo in
// the bank can never be mistaken for a passing challenge.
var targetNames = []string{
	"constitution_md",
	"readme_md",
	"governance_triad_count",
	"framework_pkg_count",
}

func main() {
	root, bankPath, validateOnly, corrupt := parseArgs(os.Args[1:])

	if validateOnly != "" {
		errs := bank.ValidateFile(validateOnly)
		fmt.Printf("BANK validate_errors=%d\n", len(errs))
		for _, e := range errs {
			fmt.Printf("BANK error %s\n", e.Error())
		}
		if len(errs) != 0 {
			os.Exit(1)
		}
		return
	}

	b := bank.New()
	if err := b.LoadFile(bankPath); err != nil {
		fail("load", "cannot load bank %q: %v", bankPath, err)
	}
	fmt.Printf("BANK validate_errors=%d\n", len(bank.ValidateFile(bankPath)))
	fmt.Printf("BANK loaded_count=%d sources=%d\n", b.Count(), len(b.Sources()))

	defs := b.All()
	sort.Slice(defs, func(i, j int) bool { return defs[i].ID < defs[j].ID })
	for _, d := range defs {
		fmt.Printf("BANK id=%s\n", d.ID)
	}

	values, err := measure(root)
	if err != nil {
		fail("measure", "%v", err)
	}
	if corrupt != "" {
		if _, ok := values[corrupt]; !ok {
			fail("corrupt", "unknown target %q (know: %s)", corrupt, strings.Join(targetNames, ","))
		}
		// Replace the measured value with a value that cannot satisfy the bank's assertion, so the
		// engine MUST report a failure. A mutation that still passes proves the oracle is a rubber
		// stamp (§1.1).
		values[corrupt] = ""
	}
	for _, name := range targetNames {
		v, ok := values[name]
		if !ok {
			continue
		}
		fmt.Printf("VALUE %s %s\n", name, digest(v))
	}

	engine := assertion.NewEngine()
	nAssertions, nPassed, nFailed := 0, 0, 0
	for _, d := range defs {
		for _, a := range d.Assertions {
			nAssertions++
			value, ok := values[a.Target]
			if !ok {
				nFailed++
				fmt.Printf("ASSERT fail %s %s target %q is not measured by this harness\n", a.Type, a.Target, a.Target)
				continue
			}
			res := engine.Evaluate(assertion.Definition{
				Type:   a.Type,
				Target: a.Target,
				Value:  a.Value,
				Values: a.Values,
			}, value)
			if res.Passed {
				nPassed++
			} else {
				nFailed++
			}
			fmt.Printf("ASSERT %s %s %s %s\n", verdict(res.Passed), a.Type, a.Target, oneLine(res.Message))
		}
	}

	fmt.Printf("SUMMARY challenges=%d assertions=%d passed=%d failed=%d\n", len(defs), nAssertions, nPassed, nFailed)
	if nFailed != 0 || nAssertions == 0 {
		os.Exit(1)
	}
}

func verdict(passed bool) string {
	if passed {
		return "pass"
	}
	return "fail"
}

func oneLine(s string) string {
	return strings.Join(strings.Fields(s), " ")
}

// digest renders a measured value on ONE short line. A string target is megabytes (Constitution.md),
// so its content is summarised as length + sha256; the shell test recomputes both with its own
// instrument (wc -c / sha256sum) and compares, which is what makes the measurement checkable rather
// than trusted.
func digest(v any) string {
	if s, ok := v.(string); ok {
		return fmt.Sprintf("len=%d sha256=%x", len(s), sha256.Sum256([]byte(s)))
	}
	return fmt.Sprintf("%v", v)
}

// measure reads every target from the repository. Each case states the fact it measures; a missing
// file is an error, never a silently-zero value.
func measure(root string) (map[string]any, error) {
	read := func(name string) (string, error) {
		b, err := os.ReadFile(filepath.Join(root, name))
		if err != nil {
			return "", fmt.Errorf("read %s: %w", name, err)
		}
		return string(b), nil
	}

	constitution, err := read("Constitution.md")
	if err != nil {
		return nil, err
	}
	readme, err := read("README.md")
	if err != nil {
		return nil, err
	}

	triad := 0
	for _, name := range []string{"Constitution.md", "CLAUDE.md", "AGENTS.md"} {
		if st, err := os.Stat(filepath.Join(root, name)); err == nil && !st.IsDir() {
			triad++
		}
	}

	pkgs, err := os.ReadDir(filepath.Join(root, "submodules", "challenges", "pkg"))
	if err != nil {
		return nil, fmt.Errorf("read the pinned framework pkg tree: %w", err)
	}
	pkgCount := 0
	for _, e := range pkgs {
		if e.IsDir() {
			pkgCount++
		}
	}

	return map[string]any{
		"constitution_md":        constitution,
		"readme_md":              readme,
		"governance_triad_count": triad,
		"framework_pkg_count":    pkgCount,
	}, nil
}

func parseArgs(args []string) (root, bankPath, validateOnly, corrupt string) {
	for i := 0; i < len(args); i++ {
		switch args[i] {
		case "--help", "-h":
			fmt.Println("usage: go run . --root <repo-root> --bank <bank.json> [--corrupt-target <name>]")
			fmt.Println("       go run . --validate-only <bank.json>")
			os.Exit(0)
		case "--root":
			i++
			if i < len(args) {
				root = args[i]
			}
		case "--bank":
			i++
			if i < len(args) {
				bankPath = args[i]
			}
		case "--validate-only":
			i++
			if i < len(args) {
				validateOnly = args[i]
			}
		case "--corrupt-target":
			i++
			if i < len(args) {
				corrupt = args[i]
			}
		default:
			fail("usage", "unknown argument %q", args[i])
		}
	}
	if validateOnly == "" {
		if root == "" || bankPath == "" {
			fail("usage", "--root and --bank are required")
		}
	}
	return root, bankPath, validateOnly, corrupt
}

func fail(what, format string, a ...any) {
	fmt.Printf("HARNESS-ERROR %s: %s\n", what, fmt.Sprintf(format, a...))
	os.Exit(2)
}
