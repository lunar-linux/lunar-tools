package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func writeTempDepends(t *testing.T, content string) string {
	t.Helper()
	dir := t.TempDir()
	modDir := filepath.Join(dir, "testmod")
	os.MkdirAll(modDir, 0755)
	path := filepath.Join(modDir, "DEPENDS")
	os.WriteFile(path, []byte(content), 0644)
	return path
}

func TestDependsCleanFile(t *testing.T) {
	content := `depends python
depends zlib

optional_depends curl "--with-curl" "" "for http(s) transports" y
optional_depends expat "--with-expat" "" "for WebDAV" y
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if result.HasErrors() {
		for _, e := range result.Errors {
			t.Errorf("unexpected error: %s", e)
		}
	}
}

func TestDependsAllFourFunctions(t *testing.T) {
	content := `depends python
optional_depends curl "--with-curl" "" "for http" y
optional_depends_requires curl curl-dev
optional_depends_one_of "TLS implementation" openssl "--with-openssl" "" gnutls "--with-gnutls" ""
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if result.HasErrors() {
		for _, e := range result.Errors {
			t.Errorf("unexpected error: %s", e)
		}
	}
}

func TestDependsContinuationLines(t *testing.T) {
	content := `depends python

optional_depends gnutls \
                 "--with-gnutls" \
                 "--without-gnutls" \
                 "for TLS support" y
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if result.HasErrors() {
		for _, e := range result.Errors {
			t.Errorf("unexpected error: %s", e)
		}
	}
}

func TestDependsIfLogic(t *testing.T) {
	content := `depends python

if [ "` + "`" + `get_module_config DOCS` + "`" + `" = "y" ]; then
  depends xmlto
fi
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if !result.HasErrors() {
		t.Error("expected errors for if/fi logic")
	}

	foundIf := false
	foundFi := false
	for _, e := range result.Errors {
		if strings.Contains(e.Message, "'if'") {
			foundIf = true
		}
		if strings.Contains(e.Message, "'fi'") {
			foundFi = true
		}
	}
	if !foundIf {
		t.Error("expected error for 'if'")
	}
	if !foundFi {
		t.Error("expected error for 'fi'")
	}
}

func TestDependsCaseLogic(t *testing.T) {
	content := `case $FOO in
  bar) depends baz ;;
esac
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if !result.HasErrors() {
		t.Error("expected errors for case/esac")
	}
}

func TestDependsVariableAssignment(t *testing.T) {
	content := `FOO=bar
depends python
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	foundAssign := false
	for _, e := range result.Errors {
		if strings.Contains(e.Message, "variable assignment") {
			foundAssign = true
		}
	}
	if !foundAssign {
		t.Error("expected variable assignment error")
	}
}

func TestDependsCommandSubstitution(t *testing.T) {
	content := `depends $(get_module python)
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if !result.HasErrors() {
		t.Error("expected error for command substitution")
	}
}

func TestDependsCommandSubstitutionQuotedInDepends(t *testing.T) {
	content := `depends "$(get_module python)"
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if !result.HasErrors() {
		t.Error("expected error for command substitution in depends even when quoted")
	}
}

func TestDependsCommandSubstitutionInQuotedArgs(t *testing.T) {
	content := `optional_depends libffi \
                 "-DLLVM_ENABLE_FFI=ON -DFFI_INCLUDE_DIR=$(pkg-config --variable=includedir libffi)" \
                 "-DLLVM_ENABLE_FFI=OFF" \
                 "for high level programming support"
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if result.HasErrors() {
		for _, e := range result.Errors {
			t.Errorf("unexpected error: %s", e)
		}
	}
}

func TestDependsCommentsIgnored(t *testing.T) {
	content := `# This is a comment
depends python
# Another comment
optional_depends curl "" "" "for curl"
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if result.HasErrors() {
		for _, e := range result.Errors {
			t.Errorf("unexpected error: %s", e)
		}
	}
}

func TestDependsBlankLinesIgnored(t *testing.T) {
	content := `depends python

depends zlib


optional_depends curl "" "" "for curl"
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if result.HasErrors() {
		for _, e := range result.Errors {
			t.Errorf("unexpected error: %s", e)
		}
	}
}

func TestDependsMixedValidInvalid(t *testing.T) {
	content := `depends python
if true; then
  depends bad
fi
optional_depends curl "" "" "ok"
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	// Should flag "if true; then", "depends bad" is inside if so it's OK as a logical line,
	// actually "  depends bad" after joining is just "depends bad" which is valid.
	// But "if true; then" and "fi" are invalid.
	errorCount := 0
	for _, e := range result.Errors {
		errorCount++
		_ = e
	}
	if errorCount < 2 {
		t.Errorf("expected at least 2 errors (if and fi), got %d", errorCount)
	}
}

func TestDependsCorrectLineNumbers(t *testing.T) {
	content := `depends python
depends zlib
if foo; then
  depends bar
fi
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	for _, e := range result.Errors {
		if strings.Contains(e.Message, "'if'") && e.Line != 3 {
			t.Errorf("expected 'if' error on line 3, got line %d", e.Line)
		}
		if strings.Contains(e.Message, "'fi'") && e.Line != 5 {
			t.Errorf("expected 'fi' error on line 5, got line %d", e.Line)
		}
	}
}

func TestDependsNonFixable(t *testing.T) {
	content := `if true; then
  depends foo
fi
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	for _, e := range result.Errors {
		if e.Fixable {
			t.Errorf("DEPENDS errors should not be fixable: %s", e)
		}
	}
}

func TestDependsPercentAlias(t *testing.T) {
	// %OSSL is a valid argument to depends
	content := `depends %OSSL
depends zlib
`
	path := writeTempDepends(t, content)
	result := LintDepends(path, LintOptions{})

	if result.HasErrors() {
		for _, e := range result.Errors {
			t.Errorf("unexpected error: %s", e)
		}
	}
}

func TestDependsOptionalDependsArgs(t *testing.T) {
	cases := []struct {
		name    string
		content string
		wantErr string
	}{
		{"four args", `optional_depends curl "" "" "for curl"` + "\n", ""},
		{"default y", `optional_depends curl "--with-curl" "" "for curl" y` + "\n", ""},
		{"default quoted n", `optional_depends gts "--with-gts" "--without-gts" "for 3D surface support" "n"` + "\n", ""},
		{"default empty", `optional_depends curl "" "" "for curl" ""` + "\n", ""},
		{"color variable in description", `optional_depends swig "" "--disable-swig" "for swig,${PROBLEM_COLOR} say yes${DEFAULT_COLOR}"` + "\n", ""},
		{"quoted continuation", "optional_depends devil \"--with-devil --with-devillibdir=/usr/lib/ \\\n                       --with-devilincludedir=/usr/include/IL/\" \"\" \\\n                       \"for more formats\"\n", ""},
		{"stray word (graphviz)", "optional_depends %JAVA_SDK \"--enable-java=yes\" \\\n                 \"--disable-java\" i\\\n                 \"for java bindings support\" \"n\"\n", "6 arguments"},
		{"description as default", `optional_depends foo "" "" "for foo" "yes please"` + "\n", "must be y or n"},
		{"missing quote splits description", `optional_depends foo "" "" for foo support` + "\n", "6 arguments"},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			result := LintDepends(writeTempDepends(t, c.content), LintOptions{})
			if c.wantErr == "" {
				for _, e := range result.Errors {
					t.Errorf("unexpected error: %s", e)
				}
				return
			}
			found := false
			for _, e := range result.Errors {
				if strings.Contains(e.Message, c.wantErr) {
					found = true
				}
			}
			if !found {
				t.Errorf("expected an error containing %q, got %v", c.wantErr, result.Errors)
			}
		})
	}
}

func TestShellWords(t *testing.T) {
	got := shellWords(`optional_depends a "b c" '' "d \"e\"" f\ g`)
	want := []string{"optional_depends", "a", "b c", "", `d "e"`, "f g"}
	if len(got) != len(want) {
		t.Fatalf("got %q, want %q", got, want)
	}
	for i := range want {
		if got[i] != want[i] {
			t.Errorf("word %d: got %q, want %q", i, got[i], want[i])
		}
	}
}
